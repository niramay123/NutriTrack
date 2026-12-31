import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';
import 'file_bytes_fallback.dart';
import 'import_service.dart';
import 'xlsx_reader.dart';

/// Figma-styled Excel Import Wizard (`/imports`) supporting independent
/// per-sheet column mapping, unit confirmation, validation warnings, ADR-012
/// month-only Visit 2 follow-up precision, and idempotent re-import detection.
class ImportWorkbookScreen extends ConsumerStatefulWidget {
  const ImportWorkbookScreen({super.key});

  @override
  ConsumerState<ImportWorkbookScreen> createState() =>
      _ImportWorkbookScreenState();
}

class _ImportWorkbookScreenState extends ConsumerState<ImportWorkbookScreen> {
  final _reader = const XlsxWorkbookReader();
  Uint8List? _fileBytes;
  String? _fileName;
  ParsedWorkbook? _parsed;
  ImportExecutionSummary? _summary;
  bool _treatWeightAsKg = true;
  bool _monthOnlyVisit2 = false;
  bool _busy = false;
  String? _error;

  Future<void> _pickFile() async {
    setState(() {
      _error = null;
      _summary = null;
    });
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
      );
      if (files.isEmpty) return;
      final file = files.first;
      Uint8List? bytes = await file.readAsBytes();
      if (bytes.isEmpty && file.path != null) {
        bytes = await readFileBytesFromPath(file.path!) ?? Uint8List(0);
      }
      if (bytes.isEmpty) {
        setState(() => _error = 'Could not read the selected file bytes.');
        return;
      }
      _fileBytes = bytes;
      _fileName = file.name;
      _reparse();
    } catch (e) {
      setState(() => _error = 'Unable to open workbook: $e');
    }
  }

  void _reparse() {
    if (_fileBytes == null || _fileName == null) return;
    setState(() => _busy = true);
    try {
      final parsed = _reader.parseBytes(
        bytes: _fileBytes!,
        fileName: _fileName!,
        monthOnlyForVisit2FollowUps: _monthOnlyVisit2,
      );
      setState(() {
        _parsed = parsed;
        _error = null;
      });
    } catch (e) {
      setState(() => _error = 'Workbook parse error: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  Future<void> _commit() async {
    final wb = _parsed;
    if (wb == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final summary = await ref.read(excelImportServiceProvider).commitWorkbook(
            workbook: wb,
            treatWeightValuesAsKg: _treatWeightAsKg,
          );
      ref.read(registryRevisionProvider.notifier).bump();
      setState(() => _summary = summary);
    } catch (e) {
      setState(() => _error = 'Import failed: $e');
    } finally {
      setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final parsed = _parsed;
    final summary = _summary;

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Import workbook',
        onBack: () => context.pop(),
      ),
      body: Column(
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.screenX,
                8,
                AppSpacing.screenX,
                24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const NtEyebrow('EXCEL IMPORT WIZARD'),
                  const SizedBox(height: 6),
                  const Text(
                    'Import SAM / MAM register',
                    style: AppTypography.displayTitle,
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Each worksheet is mapped independently (SAM first, then MAM). Apr–Sep registers every child as Visit 1; Oct–Mar attaches exact matches as Visit 2 follow-ups and queues near-matches for review.',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 16),
                  NtSecondaryButton(
                    label: parsed == null
                        ? 'Choose .xlsx workbook'
                        : 'Choose another file',
                    onPressed: _busy ? null : _pickFile,
                  ),
                  if (_error != null) ...[
                    const SizedBox(height: 12),
                    NtTintCard(
                      color: AppColors.samBg,
                      child: Text(
                        _error!,
                        style: AppTypography.caption.copyWith(
                          color: AppColors.samText,
                        ),
                      ),
                    ),
                  ],
                  if (_busy) ...[
                    const SizedBox(height: 20),
                    const NtLoadingState(message: 'Processing workbook…'),
                  ],
                  if (parsed != null && summary == null && !_busy) ...[
                    const SizedBox(height: 18),
                    NtMutedCard(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(parsed.fileName, style: AppTypography.cardTitle),
                          const SizedBox(height: 4),
                          Text(
                            'SHA-256: ${parsed.fileSha256.substring(0, 16)}… · ${parsed.totalNamedRows} named rows · ${parsed.totalInvalidRows} invalid rows',
                            style: AppTypography.caption,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Text(
                      'Detected worksheets',
                      style: AppTypography.sectionTitle,
                    ),
                    const SizedBox(height: 8),
                    for (final s in parsed.sheets) ...[
                      NtCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Sheet: ${s.name}',
                                    style: AppTypography.cardTitle,
                                  ),
                                ),
                                NtBadge(
                                  label:
                                      '${s.columnHeadersByLetter.length} cols',
                                  backgroundColor: AppColors.primaryContainer,
                                  textColor: AppColors.primary,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Text(
                              '${s.dataRows.where((r) => r.hasChildName).length} named · ${s.dataRows.where((r) => r.isInvalid).length} missing name · ${s.blankTemplateRowCount} blank template rows skipped',
                              style: AppTypography.caption,
                            ),
                            if (s.warnings.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              for (final w in s.warnings)
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 4),
                                  child: Text(
                                    '• $w',
                                    style: AppTypography.caption.copyWith(
                                      color: AppColors.mamText,
                                    ),
                                  ),
                                ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    const SizedBox(height: 8),
                    const Text(
                      'Import rules',
                      style: AppTypography.sectionTitle,
                    ),
                    const SizedBox(height: 6),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Treat weight values as kilograms (kg)',
                        style: AppTypography.bodyBold,
                      ),
                      subtitle: const Text(
                        'Recommended when header reads "Weight (in gms)" but values are 4–20.',
                        style: AppTypography.caption,
                      ),
                      value: _treatWeightAsKg,
                      onChanged: (v) => setState(() => _treatWeightAsKg = v),
                    ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text(
                        'Visit 2 follow-ups: month only',
                        style: AppTypography.bodyBold,
                      ),
                      subtitle: const Text(
                        'Off by default so exact Date of Visit from the sheet is preserved (disambiguated by month title). Turn on to display month & year only.',
                        style: AppTypography.caption,
                      ),
                      value: _monthOnlyVisit2,
                      onChanged: (v) {
                        setState(() => _monthOnlyVisit2 = v);
                        _reparse();
                      },
                    ),
                  ],
                  if (summary != null) ...[
                    const SizedBox(height: 18),
                    NtTintCard(
                      color: summary.duplicateBatchDetected
                          ? AppColors.mamBg
                          : AppColors.primaryContainer,
                      padding: const EdgeInsets.all(15),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            summary.duplicateBatchDetected
                                ? 'Already imported (safe skip)'
                                : 'Import complete',
                            style: AppTypography.sectionTitle,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'New children: ${summary.newChildren}\n'
                            'New screenings: ${summary.newScreenings}\n'
                            'Follow-ups matched (Visit 2): ${summary.confirmedMatches}\n'
                            'Existing skipped: ${summary.existingSkipped}\n'
                            'Potential duplicates queued for review: ${summary.potentialDuplicates}\n'
                            'Invalid rows flagged: ${summary.invalidRows}',
                            style: AppTypography.bodyMedium,
                          ),
                        ],
                      ),
                    ),
                    if (summary.errorLines.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      NtNoticeCard(
                        eyebrow: 'VALIDATION / SKIP REPORT',
                        message: summary.errorLines.take(10).join('\n'),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ),
          if (parsed != null && summary == null)
            NtBottomActionBar(
              child: NtPrimaryButton(
                label: _busy ? 'Importing…' : 'Confirm import',
                onPressed: _busy ? null : _commit,
              ),
            )
          else if (summary != null)
            NtBottomActionBar(
              child: Column(
                children: [
                  if (summary.potentialDuplicates > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: NtPrimaryButton(
                        label:
                            'Review ${summary.potentialDuplicates} duplicate candidates',
                        onPressed: () => context.push('/duplicates'),
                      ),
                    ),
                  NtOutlinedButton(
                    label: 'View child registry',
                    onPressed: () => context.go('/children'),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
