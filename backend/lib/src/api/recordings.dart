import 'dart:io';
import 'dart:typed_data';

import 'package:http_parser/http_parser.dart';
import 'package:mime/mime.dart';
import 'package:shelf/shelf.dart';

import '../core/content.dart';
import '../core/errors.dart';
import '../models/models.dart';

ApiHttpException _notWav() =>
    const ApiHttpException(422, 'The file is not a WAV recording');

/// Duration of a PCM WAV file in milliseconds; rejects anything that is not one.
///
/// Matches Python's `wave` module: a RIFF/WAVE file with a PCM (or extensible
/// PCM) `fmt ` chunk followed by a `data` chunk.
Future<int> wavDurationMs(File file) async {
  final raf = await file.open();
  try {
    final length = await raf.length();
    Future<Uint8List> readAt(int position, int count) async {
      await raf.setPosition(position);
      final bytes = await raf.read(count);
      if (bytes.length != count) throw _notWav();
      return bytes;
    }

    String fourCc(Uint8List b, int offset) =>
        String.fromCharCodes(b.sublist(offset, offset + 4));

    final header = await readAt(0, 12);
    if (fourCc(header, 0) != 'RIFF' || fourCc(header, 8) != 'WAVE') {
      throw _notWav();
    }

    int? rate;
    int? frameSize;
    var position = 12;
    while (position + 8 <= length) {
      final chunk = await readAt(position, 8);
      final id = fourCc(chunk, 0);
      final size = ByteData.sublistView(chunk).getUint32(4, Endian.little);
      final body = position + 8;

      if (id == 'fmt ') {
        if (size < 16) throw _notWav();
        final fmt = ByteData.sublistView(await readAt(body, 16));
        var format = fmt.getUint16(0, Endian.little);
        if (format == 0xFFFE && size >= 40) {
          // WAVE_FORMAT_EXTENSIBLE: the real format is the sub-format GUID.
          final ext = ByteData.sublistView(await readAt(body + 24, 2));
          format = ext.getUint16(0, Endian.little);
        }
        if (format != 1) throw _notWav();
        final channels = fmt.getUint16(2, Endian.little);
        rate = fmt.getUint32(4, Endian.little);
        final bits = fmt.getUint16(14, Endian.little);
        frameSize = ((bits + 7) ~/ 8) * channels;
      } else if (id == 'data') {
        if (rate == null || frameSize == null || rate <= 0 || frameSize <= 0) {
          throw _notWav();
        }
        var frames = size ~/ frameSize;
        // A recorder stopped abruptly can leave a placeholder length in the header.
        final available = length - 44 > 0 ? length - 44 : 0;
        if (available ~/ frameSize < frames) frames = available ~/ frameSize;
        return (frames * 1000 / rate).round();
      }
      // Chunks are word aligned.
      position = body + size + (size.isOdd ? 1 : 0);
    }
    throw _notWav();
  } finally {
    await raf.close();
  }
}

/// A participant code made safe to use as a folder or file name.
String safeName(String value) {
  final replaced = value.replaceAll(RegExp(r'[^A-Za-z0-9._-]+'), '_');
  final stripped = replaced.replaceAll(RegExp(r'^[._]+|[._]+$'), '');
  return stripped.isEmpty ? 'unknown' : stripped;
}

/// Where a recording is stored, relative to the recordings directory:
///
/// `<code>/assessment_<id>_<session>_ages-<group>_<date>/<code>_<session>_<module>.wav`
///
/// One folder per child (participant code), one subfolder per assessment, and
/// the code in every file name so files stay identifiable when copied
/// elsewhere. The assessment id keeps folders distinct even if two codes
/// sanitize alike.
String recordingRelativePath(
  ChildProfileRecord child,
  AssessmentRecord assessment,
  String activityKey,
) {
  final code = safeName(child.participantCode);
  final session = assessment.session ?? session1;
  final started =
      assessment.createdAt.toUtc().toIso8601String().substring(0, 10);
  final folder =
      'assessment_${assessment.id}_${session}_ages-${assessment.ageGroup}_$started';
  return '$code/$folder/${code}_${session}_$activityKey.wav';
}

/// Streams the multipart form field `file` of [request] into [target].
/// Returns the number of bytes written.
Future<int> receiveMultipartFile(
  Request request,
  File target, {
  required int maxBytes,
}) async {
  final contentType = request.headers['content-type'];
  final MediaType mediaType;
  try {
    mediaType = MediaType.parse(contentType ?? '');
  } on FormatException {
    throw _missingFile();
  }
  final boundary = mediaType.parameters['boundary'];
  if (mediaType.mimeType != 'multipart/form-data' || boundary == null) {
    throw _missingFile();
  }

  final parts = MimeMultipartTransformer(boundary).bind(request.read());
  int? written;
  try {
    await for (final part in parts) {
      final disposition = part.headers['content-disposition'] ?? '';
      final isFile =
          RegExp(r'(^|;)\s*name="?file"?\s*(;|$)').hasMatch(disposition);
      if (!isFile || written != null) {
        await part.drain<void>();
        continue;
      }
      final sink = target.openWrite();
      var size = 0;
      try {
        await for (final chunk in part) {
          size += chunk.length;
          if (size > maxBytes) {
            throw const ApiHttpException(413, 'Recording is too large');
          }
          sink.add(chunk);
        }
      } finally {
        await sink.close();
      }
      written = size;
    }
  } on MimeMultipartException {
    throw _missingFile();
  }
  if (written == null) throw _missingFile();
  return written;
}

ApiHttpException _missingFile() => const ApiHttpException(422, [
      {
        'loc': ['body', 'file'],
        'msg': 'Field required',
      },
    ]);
