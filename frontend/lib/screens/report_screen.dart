import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:printing/printing.dart';

import '../models/child_record.dart';
import '../models/json_utils.dart';
import '../models/screening_changes.dart';
import '../services/api_client.dart';
import '../services/child_api_service.dart';
import '../services/report_pdf.dart';
import '../theme/app_colors.dart';
import 'children_screen.dart' show LoadErrorCard;

/// The report belongs to the parent; sample children have none.
bool canSeeReport(ChildRecord child) => child.isOwner && !child.isDemoRecord;

/// Gets what was saved and makes the PDF: all screenings with the changes
/// between them, or with [only] a report of that one screening.
Future<Uint8List> loadReport(ChildRecord child, {int? only}) async {
  final api = ChildApiService();
  final all = await api.getProgress(child.backendId);
  final progress = only == null ? all : all.only(only);
  final responses = {
    for (final record in progress.history)
      record.id: await api.getResponses(record.id),
  };
  final series = only != null
      ? const <ScreeningSeries>[]
      : screeningSeries([
          for (final a in comparableScreenings(progress))
            ScreeningData(a, responses[a.id]!, await api.getRecordings(a.id)),
        ]);
  return buildScreeningReport(
    child,
    progress,
    responses: responses,
    series: series,
    adaptive: only == null ? childrenStore.adaptiveFor(child) : null,
  );
}

/// A report on the screen, with buttons to share and print it.
class ReportScreen extends StatefulWidget {
  const ReportScreen({super.key, required this.child, this.assessment});

  final ChildRecord child;

  /// The one screening to show; null for the full report.
  final AssessmentSummary? assessment;

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  Uint8List? _report;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final report = await loadReport(
        widget.child,
        only: widget.assessment?.id,
      );
      if (mounted) setState(() => _report = report);
    } on ApiException catch (error) {
      if (mounted) setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final date = widget.assessment?.createdAt;
    return Scaffold(
      backgroundColor: AppColors.pageLilac,
      appBar: AppBar(
        title: Text(
          date == null ? 'Full report' : 'Report of ${formatDate(date)}',
        ),
      ),
      body: SafeArea(
        child: _error != null
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: LoadErrorCard(
                    title: 'Could not make the report',
                    message: _error!,
                    onRetry: _load,
                  ),
                ),
              )
            : report == null
            ? const Center(child: CircularProgressIndicator())
            : PdfPreview(
                build: (_) => report,
                pdfFileName:
                    'intelliscreen-${widget.child.participantCode}.pdf',
                canChangePageFormat: false,
                canChangeOrientation: false,
                canDebug: false,
              ),
      ),
    );
  }
}
