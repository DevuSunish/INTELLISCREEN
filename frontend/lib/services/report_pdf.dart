import 'dart:typed_data';

import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../models/child_record.dart';
import '../models/json_utils.dart';

/// The screening report a parent can share, for example with a teacher.
/// It contains saved records only and makes no diagnosis.
Future<Uint8List> buildScreeningReport(
  ChildRecord child,
  ChildProgress progress, {
  required Map<int, List<SavedResponse>> responses,
}) async {
  final font = pw.Font.ttf(
    await rootBundle.load('assets/fonts/OpenDyslexic-Regular.ttf'),
  );
  final bold = pw.Font.ttf(
    await rootBundle.load('assets/fonts/OpenDyslexic-Bold.ttf'),
  );
  final document = pw.Document(
    theme: pw.ThemeData.withFont(base: font, bold: bold),
  );
  const navy = PdfColor.fromInt(0xFF221D72);

  pw.Widget line(String text) => pw.Padding(
    padding: const pw.EdgeInsets.only(top: 5),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 9)),
  );

  List<pw.Widget> assessment(AssessmentSummary record) {
    final saved = responses[record.id] ?? const <SavedResponse>[];
    int marked(ItemMark mark) => saved.where((r) => r.mark == mark).length;
    final timed = saved.where((r) => r.durationMs != null);
    final remarks = saved.where((r) => (r.remarks ?? '').isNotEmpty);
    return [
      pw.SizedBox(height: 14),
      pw.Text(
        'Screening on ${formatDate(record.createdAt)} '
        '(${record.status.apiValue.replaceAll('_', ' ')}'
        '${record.ageGroup == null ? '' : ', ages ${record.ageGroup}'})',
        style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
      ),
      pw.SizedBox(height: 6),
      pw.TableHelper.fromTextArray(
        headers: ['Activity', 'Status'],
        data: [
          for (final activity in ScreeningActivities.all)
            [activity.title, record.statusOf(activity.id).label],
        ],
        cellStyle: const pw.TextStyle(fontSize: 9),
        headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold),
      ),
      if (saved.any((r) => r.mark != null))
        line(
          'Marked items: ${marked(ItemMark.correct)} correct, '
          '${marked(ItemMark.incorrect)} incorrect, '
          '${marked(ItemMark.notAttempted)} not attempted',
        ),
      for (final r in timed)
        line(
          'Time for ${r.itemId}: ${(r.durationMs! / 1000).toStringAsFixed(1)} s',
        ),
      for (final r in remarks) line('Note (${r.itemId}): ${r.remarks}'),
      line(
        record.result?.resultCategory == null
            ? 'Screening result: none available'
            : 'Screening result: ${record.result!.resultCategory}',
      ),
    ];
  }

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      build: (context) => [
        pw.Text(
          'INTELLISCREEN screening report',
          style: pw.TextStyle(
            fontSize: 18,
            fontWeight: pw.FontWeight.bold,
            color: navy,
          ),
        ),
        pw.SizedBox(height: 8),
        pw.Text(
          '${child.hasName ? 'Name: ${child.name}   ' : ''}'
          'Child code: ${child.participantCode}   ${child.ageLabel}   '
          '${child.grade}',
          style: const pw.TextStyle(fontSize: 11),
        ),
        pw.Text(
          'Prepared on ${formatDate(DateTime.now())}',
          style: const pw.TextStyle(fontSize: 9),
        ),
        if (progress.history.isEmpty)
          pw.Padding(
            padding: const pw.EdgeInsets.only(top: 14),
            child: pw.Text('No screenings have been saved yet.'),
          ),
        for (final record in progress.history) ...assessment(record),
        pw.SizedBox(height: 18),
        pw.Text(
          'This is a screening record, not a diagnosis. Please speak to a '
          'qualified professional about any concern.',
          style: const pw.TextStyle(fontSize: 9),
        ),
      ],
    ),
  );
  return document.save();
}
