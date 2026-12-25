import 'dart:typed_data';

import 'package:file_saver/file_saver.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../auth/application/auth_providers.dart';
import '../data/disabled_report_repository.dart';
import '../data/supabase_report_repository.dart';
import '../domain/report_models.dart';
import '../domain/report_repository.dart';
import '../presentation/report_view.dart';

final reportRepositoryProvider = Provider<ReportRepository>((ref) {
  final api = ref.watch(supabaseApiProvider);
  if (api == null) {
    return const DisabledReportRepository();
  }
  return SupabaseReportRepository(api);
});

final overviewReportProvider = FutureProvider.autoDispose
    .family<OverviewReport, ReportQuery>((ref, query) {
      return ref.watch(reportRepositoryProvider).getOverview(query);
    });

final reportViewProvider = FutureProvider.autoDispose
    .family<ReportViewData, ReportViewRequest>((ref, request) {
      return loadReportView(
        ref.watch(reportRepositoryProvider),
        request.report,
        request.query,
      );
    });

final reportFileSaverProvider = Provider<ReportFileSaver>((ref) {
  return DeviceReportFileSaver();
});

class DeviceReportFileSaver implements ReportFileSaver {
  @override
  Future<String?> save({
    required String filename,
    required List<int> bytes,
    required String format,
  }) async {
    final extension = format == 'pdf' ? 'pdf' : 'csv';
    var baseName = filename;
    if (baseName.toLowerCase().endsWith('.$extension')) {
      baseName = baseName.substring(0, baseName.length - extension.length - 1);
    }
    return FileSaver.instance.saveFile(
      name: baseName,
      bytes: bytes is Uint8List ? bytes : Uint8List.fromList(bytes),
      fileExtension: extension,
      mimeType: format == 'pdf' ? MimeType.pdf : MimeType.csv,
    );
  }
}
