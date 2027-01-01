import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/database/awc_master_list.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/state/app_providers.dart';
import 'duplicate_review_service.dart';

/// Filter state for the Match & Follow-up Review Queue.
class _MatchReviewFilter {
  const _MatchReviewFilter({
    this.query = '',
    this.awcName,
    this.sheetName,
    this.monthLabel,
    this.tier,
    this.sameAwcOnly = false,
    this.sameDobOnly = false,
    this.hideWarnings = false,
  });

  final String query;
  final String? awcName;
  final String? sheetName;
  final String? monthLabel;
  final DuplicateConfidenceTier? tier;
  final bool sameAwcOnly;
  final bool sameDobOnly;
  final bool hideWarnings;

  bool get hasActiveFilters =>
      query.trim().isNotEmpty ||
      awcName != null ||
      sheetName != null ||
      monthLabel != null ||
      tier != null ||
      sameAwcOnly ||
      sameDobOnly ||
      hideWarnings;

  bool get hasSheetFilters =>
      awcName != null ||
      sheetName != null ||
      monthLabel != null ||
      tier != null ||
      sameAwcOnly ||
      sameDobOnly ||
      hideWarnings;

  int get activeFilterCount {
    var count = 0;
    if (awcName != null) count++;
    if (sheetName != null) count++;
    if (monthLabel != null) count++;
    if (tier != null) count++;
    if (sameAwcOnly) count++;
    if (sameDobOnly) count++;
    if (hideWarnings) count++;
    return count;
  }

  _MatchReviewFilter copyWith({
    String? query,
    String? awcName,
    bool clearAwc = false,
    String? sheetName,
    bool clearSheet = false,
    String? monthLabel,
    bool clearMonth = false,
    DuplicateConfidenceTier? tier,
    bool clearTier = false,
    bool? sameAwcOnly,
    bool? sameDobOnly,
    bool? hideWarnings,
  }) {
    return _MatchReviewFilter(
      query: query ?? this.query,
      awcName: clearAwc ? null : (awcName ?? this.awcName),
      sheetName: clearSheet ? null : (sheetName ?? this.sheetName),
      monthLabel: clearMonth ? null : (monthLabel ?? this.monthLabel),
      tier: clearTier ? null : (tier ?? this.tier),
      sameAwcOnly: sameAwcOnly ?? this.sameAwcOnly,
      sameDobOnly: sameDobOnly ?? this.sameDobOnly,
      hideWarnings: hideWarnings ?? this.hideWarnings,
    );
  }
}

/// Figma-styled Match & Follow-up Review Queue (`/duplicates`).
/// Requires explicit human choice (`Same child`, `Different`, `Review later`)
/// — never auto-merges. Supports filtering (AWC, sheet, month, confidence,
/// warnings, search) and multi-select batch confirmation so reviewers can mark
/// verified returning children as Visit 2 follow-ups in one tap.
class DuplicateReviewScreen extends ConsumerStatefulWidget {
  const DuplicateReviewScreen({super.key});

  @override
  ConsumerState<DuplicateReviewScreen> createState() =>
      _DuplicateReviewScreenState();
}

class _DuplicateReviewScreenState extends ConsumerState<DuplicateReviewScreen> {
  final Set<String> _selectedIds = {};
  final TextEditingController _searchController = TextEditingController();
  _MatchReviewFilter _filter = const _MatchReviewFilter();
  bool _busy = false;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _normaliseMonthBanner(String raw) {
    final cleaned = raw.trim().replaceAll('.', ' ');
    final m = RegExp(r'([A-Za-z]{3,})\s*(20\d{2})').firstMatch(cleaned);
    if (m == null) return raw.trim();
    final mo = m.group(1)!;
    final cap =
        mo.substring(0, 1).toUpperCase() + mo.substring(1, 3).toLowerCase();
    return '$cap ${m.group(2)!}';
  }

  bool _hasWarning(DuplicateCandidateDetail item) =>
      item.reasons.any((r) => r.contains('(!)'));

  bool _isSameDob(DuplicateCandidateDetail item) =>
      item.reasons.contains('Same date of birth');

  bool _isSameAwc(DuplicateCandidateDetail item) {
    final cells =
        (item.sourcePayload['cells'] as Map<String, dynamic>?) ?? const {};
    final rawIncomingAwc = cells['F']?.toString();
    if (areSameCanonicalAwc(rawIncomingAwc, item.targetAwcName)) return true;
    return item.reasons.contains('Same Anganwadi Centre');
  }

  List<String> _displayReasons(DuplicateCandidateDetail item) {
    if (!_isSameAwc(item)) return item.reasons;
    var hasSame = false;
    final out = <String>[];
    for (final r in item.reasons) {
      if (r == 'Different Anganwadi Centre') {
        if (!hasSame) {
          out.add('Same Anganwadi Centre');
          hasSame = true;
        }
      } else {
        if (r == 'Same Anganwadi Centre') hasSame = true;
        out.add(r);
      }
    }
    if (!hasSame) out.add('Same Anganwadi Centre');
    return out;
  }

  String _formatIncomingAwc(String? rawAwc) {
    final clean = rawAwc?.trim() ?? '';
    if (clean.isEmpty) return 'Unknown';
    final canonical = resolveCanonicalAwc(clean);
    if (canonical != null && canonical.name != clean) {
      return '$clean (→ ${canonical.name})';
    }
    return clean;
  }

  List<DuplicateCandidateDetail> _applyFilter(
    List<DuplicateCandidateDetail> items,
  ) {
    final q = _filter.query.trim().toLowerCase();
    return items.where((item) {
      if (_filter.awcName != null && item.targetAwcName != _filter.awcName) {
        return false;
      }
      if (_filter.sheetName != null &&
          (item.sourceRow?.sheetName.toUpperCase() ?? '') !=
              _filter.sheetName!.toUpperCase()) {
        return false;
      }
      if (_filter.monthLabel != null) {
        final rawBanner = item.sourcePayload['monthBanner']?.toString() ?? '';
        if (_normaliseMonthBanner(rawBanner) != _filter.monthLabel) {
          return false;
        }
      }
      if (_filter.tier != null &&
          item.candidate.confidenceTier != _filter.tier!.code) {
        return false;
      }
      if (_filter.sameAwcOnly && !_isSameAwc(item)) return false;
      if (_filter.sameDobOnly && !_isSameDob(item)) return false;
      if (_filter.hideWarnings && _hasWarning(item)) return false;

      if (q.isNotEmpty) {
        final cells =
            (item.sourcePayload['cells'] as Map<String, dynamic>?) ?? const {};
        final incomingName = (cells['G'] ?? '').toString().toLowerCase();
        final incomingAwc = (cells['F'] ?? '').toString().toLowerCase();
        final existingName = item.targetChild.displayName.toLowerCase();
        final existingId = item.targetChild.permanentChildId.toLowerCase();
        final existingAwc = item.targetAwcName.toLowerCase();
        final matchesText = incomingName.contains(q) ||
            incomingAwc.contains(q) ||
            existingName.contains(q) ||
            existingId.contains(q) ||
            existingAwc.contains(q);
        if (!matchesText) return false;
      }
      return true;
    }).toList();
  }

  void _resetFilters() {
    _searchController.clear();
    setState(() => _filter = const _MatchReviewFilter());
  }

  void _toggleSelection(
    List<DuplicateCandidateDetail> visibleItems,
    DuplicateCandidateDetail item,
  ) {
    final id = item.candidate.id;
    setState(() {
      if (_selectedIds.contains(id)) {
        _selectedIds.remove(id);
        return;
      }
      // Prevent selecting two different target children for the same Excel row.
      final rowId = item.sourceRow?.id;
      if (rowId != null) {
        for (final other in visibleItems) {
          if (other.candidate.id != id && other.sourceRow?.id == rowId) {
            _selectedIds.remove(other.candidate.id);
          }
        }
      }
      _selectedIds.add(id);
    });
  }

  void _selectMatching(
    List<DuplicateCandidateDetail> visibleItems, {
    required bool highOnly,
  }) {
    final next = <String>{};
    final usedImportRows = <String>{};
    for (final item in visibleItems) {
      if (highOnly) {
        final isHigh =
            item.candidate.confidenceTier == DuplicateConfidenceTier.high.code;
        if (!isHigh || _hasWarning(item)) continue;
      }
      final rowId = item.sourceRow?.id;
      if (rowId != null && !usedImportRows.add(rowId)) continue;
      next.add(item.candidate.id);
    }
    setState(() {
      _selectedIds
        ..clear()
        ..addAll(next);
    });
  }

  void _clearSelection() {
    setState(_selectedIds.clear);
  }

  Future<void> _openFilterSheet(List<DuplicateCandidateDetail> allItems) async {
    final awcCounts = <String, int>{};
    final sheetSet = <String>{};
    final monthSet = <String>{};
    for (final item in allItems) {
      awcCounts[item.targetAwcName] = (awcCounts[item.targetAwcName] ?? 0) + 1;
      final sheet = item.sourceRow?.sheetName;
      if (sheet != null && sheet.isNotEmpty) sheetSet.add(sheet);
      final rawBanner = item.sourcePayload['monthBanner']?.toString() ?? '';
      if (rawBanner.trim().isNotEmpty) {
        monthSet.add(_normaliseMonthBanner(rawBanner));
      }
    }
    final sortedAwcs = awcCounts.keys.toList()..sort();
    final sortedSheets = sheetSet.toList()..sort();
    final sortedMonths = monthSet.toList()..sort();

    final updated = await showModalBottomSheet<_MatchReviewFilter>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => _MatchFilterSheet(
        initial: _filter,
        awcNames: sortedAwcs,
        awcCounts: awcCounts,
        sheetNames: sortedSheets,
        monthLabels: sortedMonths,
      ),
    );
    if (updated != null && mounted) {
      setState(() => _filter = updated);
    }
  }

  Future<void> _decideSingle(
    DuplicateCandidateDetail item,
    DuplicateDecisionType decision,
  ) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final result =
          await ref.read(duplicateReviewServiceProvider).resolveCandidate(
                candidateId: item.candidate.id,
                decision: decision,
              );
      _selectedIds.remove(item.candidate.id);
      _selectedIds.removeAll(result.dismissedSiblingIds);
      ref.read(registryRevisionProvider.notifier).bump();
      if (!mounted) return;
      final msg = switch (result.outcome) {
        DuplicateResolutionOutcome.linkedAsFollowUp =>
          result.dismissedSiblingIds.isEmpty
              ? 'Added to ${item.targetChild.permanentChildId} as follow-up.'
              : 'Added to ${item.targetChild.permanentChildId} as follow-up (${result.dismissedSiblingIds.length} other match cleared).',
        DuplicateResolutionOutcome.createdNewChild =>
          'Kept as separate child with its own permanent ID.',
        DuplicateResolutionOutcome.dismissedWaitingOthers =>
          'Marked different from ${item.targetChild.displayName}. ${result.remainingSiblingCount} other match(es) remaining for this row.',
        DuplicateResolutionOutcome.dismissedAlreadyLinked =>
          'Marked different (row already has a saved screening).',
        DuplicateResolutionOutcome.savedForLater => 'Saved for later review.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update record: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _confirmBatchSame(
    List<DuplicateCandidateDetail> visibleItems,
  ) async {
    final activeSelectedIds = [
      for (final item in visibleItems)
        if (_selectedIds.contains(item.candidate.id)) item.candidate.id,
    ];
    if (activeSelectedIds.isEmpty || _busy) return;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(
          'Mark ${activeSelectedIds.length} as same child?',
          style: AppTypography.sectionTitle,
        ),
        content: const Text(
          'Each selected record will be added as a follow-up screening under its matched existing child ID. Original Visit 1 records are kept unchanged, and alternate spellings are saved as searchable aliases.',
          style: AppTypography.body,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: FilledButton.styleFrom(backgroundColor: AppColors.primary),
            child: Text('Confirm (${activeSelectedIds.length})'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() => _busy = true);
    try {
      final result =
          await ref.read(duplicateReviewServiceProvider).resolveBatchAsSame(
                candidateIds: activeSelectedIds,
              );
      setState(() => _selectedIds.removeAll(activeSelectedIds));
      ref.read(registryRevisionProvider.notifier).bump();
      if (!mounted) return;
      final skippedNote = result.skippedCount > 0
          ? ' (${result.skippedCount} skipped — already linked)'
          : '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Linked ${result.linkedCount} record(s) as follow-up$skippedNote.',
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Batch update failed: $e')),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pendingAsync = ref.watch(pendingDuplicatesProvider);
    final allItems = pendingAsync.value ?? const <DuplicateCandidateDetail>[];

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Match & follow-up review',
        onBack: () => context.pop(),
        trailing: allItems.isEmpty
            ? null
            : NtRoundIconButton(
                icon: Icon(
                  Icons.tune_rounded,
                  size: 20,
                  color: _filter.hasSheetFilters
                      ? AppColors.primary
                      : AppColors.textPrimary,
                ),
                backgroundColor: _filter.hasSheetFilters
                    ? AppColors.primaryContainer
                    : AppColors.surfaceIconTile,
                tooltip: 'Filter matches',
                onTap: () => _openFilterSheet(allItems),
              ),
      ),
      body: pendingAsync.when(
        loading: () => const NtLoadingState(message: 'Loading candidates…'),
        error: (_, _) => NtErrorState(
          title: 'Could not load queue',
          message: 'Unable to read pending matches from local storage.',
          onRetry: () => ref.read(registryRevisionProvider.notifier).bump(),
        ),
        data: (items) {
          if (items.isEmpty) {
            return const NtEmptyState(
              title: 'No pending matches',
              message:
                  'Spelling variants and returning Visit 2 records needing confirmation will appear here. Tapping "Same child" adds the record as a follow-up.',
            );
          }

          final visibleItems = _applyFilter(items);
          final visibleIds = visibleItems.map((e) => e.candidate.id).toSet();
          final selectedVisibleCount =
              _selectedIds.where((id) => visibleIds.contains(id)).length;
          final highCount = visibleItems
              .where((i) =>
                  i.candidate.confidenceTier ==
                      DuplicateConfidenceTier.high.code &&
                  !_hasWarning(i))
              .length;
          final allVisibleSelected = visibleItems.isNotEmpty &&
              selectedVisibleCount == visibleItems.length;

          return Column(
            children: [
              Container(
                padding: const EdgeInsets.fromLTRB(
                  AppSpacing.screenX,
                  6,
                  AppSpacing.screenX,
                  8,
                ),
                decoration: const BoxDecoration(
                  color: AppColors.surface,
                  border: Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    NtSearchBar(
                      controller: _searchController,
                      hintText: 'Search child name, ID or Anganwadi centre',
                      onChanged: (v) =>
                          setState(() => _filter = _filter.copyWith(query: v)),
                    ),
                    const SizedBox(height: 8),
                    SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: Row(
                        children: [
                          NtFilterChip(
                            label: _filter.awcName == null
                                ? 'All AWCs'
                                : _filter.awcName!,
                            selected: _filter.awcName != null,
                            onTap: () => _openFilterSheet(items),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'HIGH',
                            selected:
                                _filter.tier == DuplicateConfidenceTier.high,
                            onTap: () => setState(
                              () => _filter = _filter.tier ==
                                      DuplicateConfidenceTier.high
                                  ? _filter.copyWith(clearTier: true)
                                  : _filter.copyWith(
                                      tier: DuplicateConfidenceTier.high,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'MEDIUM',
                            selected:
                                _filter.tier == DuplicateConfidenceTier.medium,
                            onTap: () => setState(
                              () => _filter = _filter.tier ==
                                      DuplicateConfidenceTier.medium
                                  ? _filter.copyWith(clearTier: true)
                                  : _filter.copyWith(
                                      tier: DuplicateConfidenceTier.medium,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'LOW',
                            selected:
                                _filter.tier == DuplicateConfidenceTier.low,
                            onTap: () => setState(
                              () => _filter = _filter.tier ==
                                      DuplicateConfidenceTier.low
                                  ? _filter.copyWith(clearTier: true)
                                  : _filter.copyWith(
                                      tier: DuplicateConfidenceTier.low,
                                    ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'Same AWC',
                            selected: _filter.sameAwcOnly,
                            onTap: () => setState(
                              () => _filter = _filter.copyWith(
                                sameAwcOnly: !_filter.sameAwcOnly,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'Same DOB',
                            selected: _filter.sameDobOnly,
                            onTap: () => setState(
                              () => _filter = _filter.copyWith(
                                sameDobOnly: !_filter.sameDobOnly,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          NtFilterChip(
                            label: 'No warnings',
                            selected: _filter.hideWarnings,
                            onTap: () => setState(
                              () => _filter = _filter.copyWith(
                                hideWarnings: !_filter.hideWarnings,
                              ),
                            ),
                          ),
                          if (_filter.sheetName != null) ...[
                            const SizedBox(width: 8),
                            NtFilterChip(
                              label: 'Sheet: ${_filter.sheetName}',
                              selected: true,
                              onTap: () => setState(
                                () => _filter =
                                    _filter.copyWith(clearSheet: true),
                              ),
                            ),
                          ],
                          if (_filter.monthLabel != null) ...[
                            const SizedBox(width: 8),
                            NtFilterChip(
                              label: _filter.monthLabel!,
                              selected: true,
                              onTap: () => setState(
                                () => _filter =
                                    _filter.copyWith(clearMonth: true),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 4,
                        runSpacing: 4,
                        children: [
                          Text(
                            selectedVisibleCount > 0
                                ? '$selectedVisibleCount selected of ${visibleItems.length}'
                                : _filter.hasActiveFilters
                                    ? '${visibleItems.length} of ${items.length} shown'
                                    : '${items.length} to review',
                            style: AppTypography.bodyBold,
                          ),
                          Wrap(
                            spacing: 2,
                            runSpacing: 2,
                            children: [
                              if (_filter.hasActiveFilters)
                                TextButton(
                                  onPressed: _busy ? null : _resetFilters,
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: const Text(
                                    'Reset',
                                    style: AppTypography.captionBold,
                                  ),
                                ),
                              if (highCount > 0)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : () => _selectMatching(
                                            visibleItems,
                                            highOnly: true,
                                          ),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    'Select HIGH ($highCount)',
                                    style: AppTypography.captionBold,
                                  ),
                                ),
                              if (visibleItems.isNotEmpty)
                                TextButton(
                                  onPressed: _busy
                                      ? null
                                      : (allVisibleSelected
                                          ? _clearSelection
                                          : () => _selectMatching(
                                                visibleItems,
                                                highOnly: false,
                                              )),
                                  style: TextButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                    ),
                                    minimumSize: const Size(0, 30),
                                    tapTargetSize:
                                        MaterialTapTargetSize.shrinkWrap,
                                  ),
                                  child: Text(
                                    allVisibleSelected ? 'Clear' : 'Select all',
                                    style: AppTypography.captionBold,
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: visibleItems.isEmpty
                    ? NtEmptyState(
                        title: 'No matching records',
                        message:
                            'No pending review items match your active filters.',
                        actionLabel: 'Reset filters',
                        onAction: _resetFilters,
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.screenX,
                          12,
                          AppSpacing.screenX,
                          24,
                        ),
                        itemCount: visibleItems.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final item = visibleItems[index];
                          final isSelected =
                              _selectedIds.contains(item.candidate.id);
                          final cells = (item.sourcePayload['cells']
                                  as Map<String, dynamic>?) ??
                              const {};
                          final monthBanner =
                              item.sourcePayload['monthBanner']?.toString() ??
                                  '—';
                          final tier = DuplicateConfidenceTier.values.firstWhere(
                            (t) => t.code == item.candidate.confidenceTier,
                            orElse: () => DuplicateConfidenceTier.low,
                          );

                          return NtCard(
                            padding: const EdgeInsets.all(14),
                            borderColor: isSelected
                                ? AppColors.primary
                                : AppColors.border,
                            color: isSelected
                                ? AppColors.primaryContainer
                                    .withValues(alpha: 0.25)
                                : AppColors.surface,
                            onTap: _busy
                                ? null
                                : () => _toggleSelection(visibleItems, item),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    SizedBox(
                                      width: 24,
                                      height: 24,
                                      child: Checkbox(
                                        value: isSelected,
                                        activeColor: AppColors.primary,
                                        materialTapTargetSize:
                                            MaterialTapTargetSize.shrinkWrap,
                                        onChanged: _busy
                                            ? null
                                            : (_) => _toggleSelection(
                                                  visibleItems,
                                                  item,
                                                ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: NtEyebrow(
                                        '${item.sourceRow?.sheetName ?? "ROW"} · ROW ${item.sourceRow?.rowNumber ?? "?"}',
                                      ),
                                    ),
                                    NtBadge.forConfidence(tier),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                _CompareBox(
                                  label: 'Incoming follow-up ($monthBanner)',
                                  name: (cells['G'] ?? '—').toString(),
                                  meta:
                                      'DOB: ${cells['H'] ?? "Unknown"} · Gender: ${cells['J'] ?? "Unknown"} · AWC: ${_formatIncomingAwc(cells['F']?.toString())}',
                                  backgroundColor: AppColors.surfaceMuted,
                                ),
                                const SizedBox(height: 8),
                                _CompareBox(
                                  label:
                                      'Existing child (${item.targetChild.permanentChildId})',
                                  name: item.targetChild.displayName,
                                  meta:
                                      'DOB: ${formatDisplayDate(item.targetChild.dob)} · Gender: ${item.targetChild.gender} · AWC: ${item.targetAwcName}',
                                  backgroundColor: AppColors.primaryContainer,
                                ),
                                const SizedBox(height: 10),
                                Wrap(
                                  spacing: 6,
                                  runSpacing: 6,
                                  children: [
                                    for (final r in _displayReasons(item))
                                      NtBadge(
                                        label: r,
                                        backgroundColor: r.contains('(!)')
                                            ? AppColors.samBg
                                            : AppColors.surfaceMuted,
                                        textColor: r.contains('(!)')
                                            ? AppColors.samText
                                            : AppColors.textSecondary,
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                Row(
                                  children: [
                                    Expanded(
                                      child: NtPrimaryButton(
                                        label: 'Same child',
                                        onPressed: _busy
                                            ? null
                                            : () => _decideSingle(
                                                  item,
                                                  DuplicateDecisionType
                                                      .sameChild,
                                                ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: NtOutlinedButton(
                                        label: 'Different',
                                        onPressed: _busy
                                            ? null
                                            : () => _decideSingle(
                                                  item,
                                                  DuplicateDecisionType
                                                      .differentChildren,
                                                ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Center(
                                  child: TextButton(
                                    onPressed: _busy
                                        ? null
                                        : () => _decideSingle(
                                              item,
                                              DuplicateDecisionType.reviewLater,
                                            ),
                                    child: const Text(
                                      'Review later',
                                      style: AppTypography.captionBold,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
              if (selectedVisibleCount > 0)
                NtBottomActionBar(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Selected records will be attached as follow-up screenings under their matched existing child IDs.',
                        style: AppTypography.caption,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      NtPrimaryButton(
                        label: _busy
                            ? 'Linking…'
                            : 'Mark $selectedVisibleCount as same (follow-up)',
                        onPressed: _busy
                            ? null
                            : () => _confirmBatchSame(visibleItems),
                      ),
                    ],
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

class _MatchFilterSheet extends StatefulWidget {
  const _MatchFilterSheet({
    required this.initial,
    required this.awcNames,
    required this.awcCounts,
    required this.sheetNames,
    required this.monthLabels,
  });

  final _MatchReviewFilter initial;
  final List<String> awcNames;
  final Map<String, int> awcCounts;
  final List<String> sheetNames;
  final List<String> monthLabels;

  @override
  State<_MatchFilterSheet> createState() => _MatchFilterSheetState();
}

class _MatchFilterSheetState extends State<_MatchFilterSheet> {
  late _MatchReviewFilter _draft;

  @override
  void initState() {
    super.initState();
    _draft = widget.initial;
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.82,
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Filter matches', style: AppTypography.appBarTitle),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text('Anganwadi centre', style: AppTypography.label),
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                initialValue: widget.awcNames.contains(_draft.awcName)
                    ? _draft.awcName
                    : null,
                isExpanded: true,
                decoration: InputDecoration(
                  filled: true,
                  fillColor: AppColors.surfaceMuted,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(AppRadii.input),
                    borderSide: const BorderSide(color: AppColors.border),
                  ),
                ),
                items: [
                  DropdownMenuItem<String?>(
                    value: null,
                    child: Text(
                      'All Anganwadi centres (${widget.awcCounts.values.fold<int>(0, (a, b) => a + b)})',
                    ),
                  ),
                  for (final name in widget.awcNames)
                    DropdownMenuItem<String?>(
                      value: name,
                      child: Text('$name (${widget.awcCounts[name]})'),
                    ),
                ],
                onChanged: (v) => setState(
                  () => _draft = v == null
                      ? _draft.copyWith(clearAwc: true)
                      : _draft.copyWith(awcName: v),
                ),
              ),
              const SizedBox(height: 14),
              const Text('Confidence tier', style: AppTypography.label),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  NtFilterChip(
                    label: 'Any',
                    selected: _draft.tier == null,
                    onTap: () =>
                        setState(() => _draft = _draft.copyWith(clearTier: true)),
                  ),
                  for (final t in DuplicateConfidenceTier.values)
                    NtFilterChip(
                      label: t.code,
                      selected: _draft.tier == t,
                      onTap: () => setState(() => _draft = _draft.copyWith(tier: t)),
                    ),
                ],
              ),
              if (widget.sheetNames.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Worksheet', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NtFilterChip(
                      label: 'All sheets',
                      selected: _draft.sheetName == null,
                      onTap: () => setState(
                        () => _draft = _draft.copyWith(clearSheet: true),
                      ),
                    ),
                    for (final s in widget.sheetNames)
                      NtFilterChip(
                        label: s,
                        selected: _draft.sheetName == s,
                        onTap: () =>
                            setState(() => _draft = _draft.copyWith(sheetName: s)),
                      ),
                  ],
                ),
              ],
              if (widget.monthLabels.isNotEmpty) ...[
                const SizedBox(height: 14),
                const Text('Follow-up month', style: AppTypography.label),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    NtFilterChip(
                      label: 'All months',
                      selected: _draft.monthLabel == null,
                      onTap: () => setState(
                        () => _draft = _draft.copyWith(clearMonth: true),
                      ),
                    ),
                    for (final mo in widget.monthLabels)
                      NtFilterChip(
                        label: mo,
                        selected: _draft.monthLabel == mo,
                        onTap: () => setState(
                          () => _draft = _draft.copyWith(monthLabel: mo),
                        ),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Same Anganwadi centre only',
                  style: AppTypography.bodyBold,
                ),
                value: _draft.sameAwcOnly,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(sameAwcOnly: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Same date of birth only',
                  style: AppTypography.bodyBold,
                ),
                value: _draft.sameDobOnly,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(sameDobOnly: v)),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text(
                  'Hide warning (!) matches',
                  style: AppTypography.bodyBold,
                ),
                value: _draft.hideWarnings,
                onChanged: (v) =>
                    setState(() => _draft = _draft.copyWith(hideWarnings: v)),
              ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: NtOutlinedButton(
                      label: 'Reset',
                      onPressed: () => Navigator.of(context).pop(
                        _MatchReviewFilter(query: widget.initial.query),
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: NtPrimaryButton(
                      label: 'Apply',
                      onPressed: () => Navigator.of(context).pop(_draft),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CompareBox extends StatelessWidget {
  const _CompareBox({
    required this.label,
    required this.name,
    required this.meta,
    required this.backgroundColor,
  });

  final String label;
  final String name;
  final String meta;
  final Color backgroundColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(AppRadii.input),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: AppTypography.caption),
          const SizedBox(height: 2),
          Text(name, style: AppTypography.cardTitle),
          const SizedBox(height: 2),
          Text(meta, style: AppTypography.caption),
        ],
      ),
    );
  }
}
