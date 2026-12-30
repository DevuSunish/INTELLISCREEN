import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// One word heard in a recording. [confidence] is from 0 to 1: how sure the
/// speech-to-text service is, not how well the child read.
typedef HeardWord = ({String word, double confidence});

/// Turns a WAV recording into the words heard in it.
typedef Transcriber = Future<List<HeardWord>> Function(Uint8List wav);

/// [message] is shown in the app.
class SpeechToTextException implements Exception {
  const SpeechToTextException(this.message);
  final String message;

  @override
  String toString() => 'SpeechToTextException: $message';
}

/// Deepgram's pre-recorded speech to text.
Transcriber deepgramTranscriber(
  String apiKey, {
  String endpoint = 'https://api.deepgram.com/v1/listen',
  // Shorter than the app's own limit of 60 seconds.
  Duration timeout = const Duration(seconds: 50),
}) {
  final uri = Uri.parse(endpoint).replace(queryParameters: {
    'model': 'nova-3',
    'language': 'en-IN',
    'filler_words': 'true',
    // Children's voices: not kept by Deepgram and not used to train models.
    'mip_opt_out': 'true',
  });

  Future<List<HeardWord>> send(HttpClient client, Uint8List wav) async {
    final request = await client.postUrl(uri);
    request.headers
      ..set('authorization', 'Token $apiKey')
      ..set('content-type', 'audio/wav');
    request.contentLength = wav.length;
    request.add(wav);
    final response = await request.close();
    final body = await response.transform(utf8.decoder).join();
    switch (response.statusCode) {
      case 200:
        return _wordsOf(jsonDecode(body));
      case 401 || 403:
        throw const SpeechToTextException(
          'Speech to text did not accept the Deepgram key. '
          'Check DEEPGRAM_API_KEY on the server.',
        );
      case 402:
        throw const SpeechToTextException(
          'The free Deepgram credit is used up. The recording is still saved.',
        );
      default:
        throw SpeechToTextException(
          'Speech to text failed (code ${response.statusCode}). '
          'The recording is saved; please try again.',
        );
    }
  }

  return (wav) async {
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10);
    try {
      return await send(client, wav).timeout(timeout);
    } on SpeechToTextException {
      rethrow;
    } on Exception {
      throw const SpeechToTextException(
        'Speech to text could not be reached. '
        'The recording is saved; please try again.',
      );
    } finally {
      client.close(force: true);
    }
  };
}

List<HeardWord> _wordsOf(Object? json) {
  if (json
      case {
        'results': {
          'channels': [
            {'alternatives': [{'words': final List<Object?> words}, ...]},
            ...
          ]
        }
      }) {
    return [
      for (final word in words)
        if (word
            case {
              'word': final String text,
              'confidence': final num confidence
            })
          (word: text, confidence: confidence.toDouble()),
    ];
  }
  throw const FormatException('Unexpected speech-to-text answer');
}
