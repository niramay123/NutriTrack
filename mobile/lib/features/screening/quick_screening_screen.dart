import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:uuid/uuid.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/database/screening_draft_store.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_badges.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_svg_icon.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/models/child_registry_models.dart';
import '../../shared/state/app_providers.dart';

/// Figma frames `08 · Quick screening` (node 2:156) and
/// `16 · More details state` (node 2:328) — backed by Drift/SQLite with
/// auto-loaded prior screening data, persistent local draft recovery, cycle &
/// ADR-012 month-only date precision, and treatment/referral capture.
class QuickScreeningScreen extends ConsumerStatefulWidget {
  const QuickScreeningScreen({
    super.key,
    required this.childId,
    this.initiallyExpandedMoreDetails = false,
    this.editScreeningId,
    this.initialVisitParam,
  });

  final String childId;
  final bool initiallyExpandedMoreDetails;
  final String? editScreeningId;
  final String? initialVisitParam;

  @override
  ConsumerState<QuickScreeningScreen> createState() =>
      _QuickScreeningScreenState();
}

class _QuickScreeningScreenState extends ConsumerState<QuickScreeningScreen> {
  final _uuid = const Uuid();
  late bool _moreDetailsOpen;
  late String _clientMutationId;
  late DateTime _screeningDate;
  bool _monthOnly = false;
  ScreeningCycleType _visitType = ScreeningCycleType.visit2;
  NutritionalClassification? _selectedStatus;
  TriStateFlag _oedema = TriStateFlag.unknown;
  TriStateFlag _immunization = TriStateFlag.unknown;
  TriStateFlag _treatmentGiven = TriStateFlag.unknown;
  TriStateFlag _isReferred = TriStateFlag.unknown;
  bool _restoredDraft = false;
  bool _editPrefilled = false;
  String? _validationError;
  final _reasonCtrl = TextEditingController();

  bool get _isEditMode =>
      widget.editScreeningId != null && widget.editScreeningId!.isNotEmpty;

  final _weightCtrl = TextEditingController();
  final _heightCtrl = TextEditingController();
  final _muacCtrl = TextEditingController();
  final _sdCtrl = TextEditingController();
  final _hcCtrl = TextEditingController();
  final _defectsCtrl = TextEditingController();
  final _deficienciesCtrl = TextEditingController();
  final _diseasesCtrl = TextEditingController();
  final _delaysCtrl = TextEditingController();
  final _otherCtrl = TextEditingController();
  final _treatmentCtrl = TextEditingController();
  final _referralCtrl = TextEditingController();
  final _feedbackCtrl = TextEditingController();
  final _remarksCtrl = TextEditingController();

  @override
  void initState() {
    super.initState();
    _moreDetailsOpen = widget.initiallyExpandedMoreDetails || _isEditMode;
    _clientMutationId = _uuid.v4();
    final now = DateTime.now();
    _screeningDate = DateTime.utc(now.year, now.month, now.day);
    if (widget.initialVisitParam == 'VISIT_1') {
      _visitType = ScreeningCycleType.visit1;
    } else if (widget.initialVisitParam == 'VISIT_2') {
      _visitType = ScreeningCycleType.visit2;
    } else {
      _visitType = (now.month >= 4 && now.month <= 9)
          ? ScreeningCycleType.visit1
          : ScreeningCycleType.visit2;
    }
    if (!_isEditMode) {
      _loadDraft();
    }
  }

  void _prefillFromExisting(ScreeningHistoryItem item) {
    if (_editPrefilled) return;
    _editPrefilled = true;
    _screeningDate = item.screeningDate;
    _monthOnly = item.screeningDatePrecision == 'MONTH';
    _visitType = item.visitType == 'VISIT_1'
        ? ScreeningCycleType.visit1
        : ScreeningCycleType.visit2;
    _selectedStatus = item.classification;
    _weightCtrl.text = item.weightKg?.toString() ?? '';
    _heightCtrl.text = item.heightCm?.toString() ?? '';
    _muacCtrl.text = item.muacCm?.toString() ?? '';
    _sdCtrl.text = item.sdScoreRaw ?? '';
    _hcCtrl.text = item.headCircumferenceCm?.toString() ?? '';
    _oedema = TriStateFlag.fromCode(item.oedemaCode);
    _immunization = TriStateFlag.fromCode(item.immunizationCode);
    _defectsCtrl.text = item.defectsCode ?? '';
    _deficienciesCtrl.text = item.deficienciesCode ?? '';
    _diseasesCtrl.text = item.diseasesCode ?? '';
    _delaysCtrl.text = item.delaysCode ?? '';
    _otherCtrl.text = item.otherObservations ?? '';
    _isReferred = TriStateFlag.fromCode(item.isReferredCode);
    _referralCtrl.text = item.referralSummary ?? '';
    _feedbackCtrl.text = item.feedbackStatus ?? '';
    _remarksCtrl.text = item.remarks ?? '';
  }

  Future<void> _loadDraft() async {
    final active = ref.read(activeScreeningDraftProvider);
    final saved = (active != null && active.childId == widget.childId)
        ? active
        : await ref.read(screeningDraftStoreProvider).load(widget.childId);
    if (!mounted || saved == null) return;
    setState(() {
      _restoredDraft = true;
      _clientMutationId = saved.clientMutationId;
      _screeningDate = DateTime.tryParse(saved.screeningDateIso) ?? _screeningDate;
      _monthOnly = saved.monthOnly;
      _visitType = saved.visitType;
      _selectedStatus = saved.classification;
      _weightCtrl.text = saved.weightKg;
      _heightCtrl.text = saved.heightCm;
      _muacCtrl.text = saved.muacCm;
      _sdCtrl.text = saved.sdScore;
      _hcCtrl.text = saved.headCircumferenceCm;
      _oedema = saved.oedema;
      _immunization = saved.immunization;
      _defectsCtrl.text = saved.defectsCode;
      _deficienciesCtrl.text = saved.deficienciesCode;
      _diseasesCtrl.text = saved.diseasesCode;
      _delaysCtrl.text = saved.delaysCode;
      _otherCtrl.text = saved.otherObservations;
      _treatmentGiven = saved.treatmentGiven;
      _treatmentCtrl.text = saved.treatmentDescription;
      _isReferred = saved.isReferred;
      _referralCtrl.text = saved.referredLocation;
      _feedbackCtrl.text = saved.feedbackStatus;
      _remarksCtrl.text = saved.remarks;
    });
  }

  @override
  void dispose() {
    for (final c in [
      _weightCtrl,
      _heightCtrl,
      _muacCtrl,
      _sdCtrl,
      _hcCtrl,
      _defectsCtrl,
      _deficienciesCtrl,
      _diseasesCtrl,
      _delaysCtrl,
      _otherCtrl,
      _treatmentCtrl,
      _referralCtrl,
      _feedbackCtrl,
      _remarksCtrl,
      _reasonCtrl,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  PersistentScreeningDraft _buildDraft() {
    final anchor = _monthOnly
        ? DateTime.utc(_screeningDate.year, _screeningDate.month, 1)
        : _screeningDate;
    return PersistentScreeningDraft(
      childId: widget.childId,
      clientMutationId: _clientMutationId,
      screeningDateIso: anchor.toIso8601String(),
      monthOnly: _monthOnly,
      monthLabel: _monthOnly ? formatMonthYear(anchor) : null,
      screeningYear: '2026-27',
      visitType: _visitType,
      weightKg: _weightCtrl.text.trim(),
      heightCm: _heightCtrl.text.trim(),
      muacCm: _muacCtrl.text.trim(),
      sdScore: _sdCtrl.text.trim(),
      classification:
          _selectedStatus ?? NutritionalClassification.notAssessed,
      headCircumferenceCm: _hcCtrl.text.trim(),
      oedema: _oedema,
      immunization: _immunization,
      defectsCode: _defectsCtrl.text.trim(),
      deficienciesCode: _deficienciesCtrl.text.trim(),
      diseasesCode: _diseasesCtrl.text.trim(),
      delaysCode: _delaysCtrl.text.trim(),
      otherObservations: _otherCtrl.text.trim(),
      treatmentGiven: _treatmentGiven,
      treatmentDescription: _treatmentCtrl.text.trim(),
      isReferred: _isReferred,
      referredLocation: _referralCtrl.text.trim(),
      feedbackStatus: _feedbackCtrl.text.trim(),
      remarks: _remarksCtrl.text.trim(),
    );
  }

  Future<void> _persistDraft() async {
    if (_isEditMode) return;
    final draft = _buildDraft();
    ref.read(activeScreeningDraftProvider.notifier).setDraft(draft);
    await ref.read(screeningDraftStoreProvider).save(draft);
  }

  String? _sanityHint(String raw, double minVal, double maxVal, String unit) {
    final v = double.tryParse(raw.trim());
    if (v == null) return null;
    if (v < minVal || v > maxVal) {
      return 'Check value ($v $unit looks unusual)';
    }
    return null;
  }

  Future<void> _onReview() async {
    // Validate numeric inputs strictly (non-blocking outlier warnings only).
    for (final (label, ctrl) in [
      ('Weight', _weightCtrl),
      ('Height', _heightCtrl),
      ('MUAC', _muacCtrl),
      ('Head circumference', _hcCtrl),
    ]) {
      final raw = ctrl.text.trim();
      if (raw.isNotEmpty && double.tryParse(raw) == null) {
        setState(() => _validationError = '$label must be a valid number.');
        return;
      }
    }
    if (_selectedStatus == null) {
      setState(
        () => _validationError =
            'Please confirm a nutritional classification (or choose Not assessed).',
      );
      return;
    }

    setState(() => _validationError = null);

    if (_isEditMode) {
      final reason = _reasonCtrl.text.trim();
      if (reason.isEmpty) {
        setState(
          () => _validationError = 'Please enter a reason for this correction.',
        );
        return;
      }
      final anchor = _monthOnly
          ? DateTime.utc(_screeningDate.year, _screeningDate.month, 1)
          : _screeningDate;
      await ref.read(localScreeningRepositoryProvider).correctScreening(
            originalScreeningId: widget.editScreeningId!,
            classification: _selectedStatus!,
            reason: reason,
            screeningDate: anchor,
            screeningDatePrecision: _monthOnly ? 'MONTH' : 'DAY',
            screeningMonthLabel: _monthOnly ? formatMonthYear(anchor) : null,
            clearMonthLabel: !_monthOnly,
            visitType: _visitType,
            weightKg: double.tryParse(_weightCtrl.text.trim()),
            heightCm: double.tryParse(_heightCtrl.text.trim()),
            muacCm: double.tryParse(_muacCtrl.text.trim()),
            headCircumferenceCm: double.tryParse(_hcCtrl.text.trim()),
            sdScoreRaw: _sdCtrl.text.trim().isEmpty
                ? null
                : _sdCtrl.text.trim(),
            bilateralPittingOedema: _oedema,
            immunizationStatus: _immunization,
            defectsAtBirthCode: _defectsCtrl.text.trim().isEmpty
                ? null
                : _defectsCtrl.text.trim(),
            deficienciesCode: _deficienciesCtrl.text.trim().isEmpty
                ? null
                : _deficienciesCtrl.text.trim(),
            diseasesCode: _diseasesCtrl.text.trim().isEmpty
                ? null
                : _diseasesCtrl.text.trim(),
            developmentalDelaysCode: _delaysCtrl.text.trim().isEmpty
                ? null
                : _delaysCtrl.text.trim(),
            otherObservations: _otherCtrl.text.trim().isEmpty
                ? null
                : _otherCtrl.text.trim(),
            isReferred: _isReferred,
            referredLocationRaw: _referralCtrl.text.trim().isEmpty
                ? null
                : _referralCtrl.text.trim(),
            feedbackStatus: _feedbackCtrl.text.trim().isEmpty
                ? null
                : _feedbackCtrl.text.trim(),
            remarks: _remarksCtrl.text.trim().isEmpty
                ? null
                : _remarksCtrl.text.trim(),
          );
      ref.read(registryRevisionProvider.notifier).bump();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Screening updated (audit logged).'),
        ),
      );
      context.pop();
      return;
    }

    await _persistDraft();
    if (!mounted) return;
    context.push('/screening/${widget.childId}/comparison');
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _screeningDate,
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
    );
    if (picked == null) return;
    setState(() {
      _screeningDate = DateTime.utc(picked.year, picked.month, picked.day);
    });
    await _persistDraft();
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(dbChildProfileProvider(widget.childId));

    return Scaffold(
      appBar: NtBackAppBar(
        title: _isEditMode ? 'Edit screening' : 'Quick screening',
        onBack: () async {
          await _persistDraft();
          if (context.mounted) context.pop();
        },
      ),
      body: profileAsync.when(
        loading: () => const NtLoadingState(message: 'Loading child details…'),
        error: (_, _) => const NtErrorState(
          title: 'Could not load child',
          message: 'Unable to read child record from local storage.',
        ),
        data: (profile) {
          if (profile == null) {
            return NtEmptyState(
              title: 'Child not found',
              message: 'Select a registered child before starting screening.',
              actionLabel: 'Back to registry',
              onAction: () => context.go('/children'),
            );
          }
          if (_isEditMode && !_editPrefilled) {
            final match = profile.screenings
                .where((s) => s.id == widget.editScreeningId)
                .firstOrNull;
            if (match != null) _prefillFromExisting(match);
          }
          final ScreeningHistoryItem? prev = profile.latestScreening;
          final currentStatus =
              prev?.classification ?? NutritionalClassification.notAssessed;
          final dateLabel = _monthOnly
              ? formatMonthYear(_screeningDate)
              : formatDisplayDate(_screeningDate);
          final cycleBadge = switch (_visitType) {
            ScreeningCycleType.visit1 => '2026–27 · Visit 1',
            ScreeningCycleType.visit2 => '2026–27 · Visit 2',
            ScreeningCycleType.additional => '2026–27 · Additional',
          };

          return Column(
            children: [
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(
                    AppSpacing.screenX,
                    6,
                    AppSpacing.screenX,
                    24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      NtTintCard(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      NtEyebrow(
                                        'CHILD RECORD · ${profile.currentAwcCode ?? profile.currentAwcName}',
                                      ),
                                      const SizedBox(height: 4),
                                      Text(
                                        profile.displayName,
                                        style: AppTypography.appBarTitle
                                            .copyWith(fontSize: 21),
                                      ),
                                    ],
                                  ),
                                ),
                                NtBadge.forClassification(currentStatus),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '${profile.permanentChildId} · ${profile.gender.code} · DOB ${formatDisplayDate(profile.dob)}',
                              style: AppTypography.caption,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Guardian: ${profile.guardianName ?? "Not recorded"} · ${profile.currentAwcName}',
                              style: AppTypography.caption,
                            ),
                          ],
                        ),
                      ),
                      if (_restoredDraft) ...[
                        const SizedBox(height: 10),
                        const NtNoticeCard(
                          eyebrow: 'DRAFT RESTORED',
                          message:
                              'Recovered your unsaved screening entries from this device.',
                          tinted: true,
                        ),
                      ],
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: InkWell(
                              onTap: _pickDate,
                              child: Row(
                                children: [
                                  Flexible(
                                    child: Text(
                                      dateLabel,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: AppTypography.bodyBold,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(
                                    Icons.calendar_today_outlined,
                                    size: 14,
                                    color: AppColors.primaryAccent,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          InkWell(
                            onTap: () {
                              setState(() {
                                _visitType =
                                    _visitType == ScreeningCycleType.visit1
                                        ? ScreeningCycleType.visit2
                                        : ScreeningCycleType.visit1;
                              });
                              _persistDraft();
                            },
                            child: NtBadge(
                              label: cycleBadge,
                              backgroundColor: AppColors.primaryContainer,
                              textColor: AppColors.primary,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Month-only date (follow-up without day)',
                              style: AppTypography.caption,
                            ),
                          ),
                          Switch(
                            value: _monthOnly,
                            onChanged: (v) {
                              setState(() => _monthOnly = v);
                              _persistDraft();
                            },
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Text(
                        'New measurements',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: NtLabeledField(
                              label: 'Weight (kg)',
                              helper: _sanityHint(
                                      _weightCtrl.text, 2, 40, 'kg') ??
                                  (prev?.weightKg != null
                                      ? 'Previous ${prev!.weightKg} kg'
                                      : 'No previous value'),
                              child: NtTextField(
                                controller: _weightCtrl,
                                hintText: 'e.g. 10.6',
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                onChanged: (_) {
                                  setState(() {});
                                  _persistDraft();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: NtLabeledField(
                              label: 'Height (cm)',
                              helper: _sanityHint(
                                      _heightCtrl.text, 40, 140, 'cm') ??
                                  (prev?.heightCm != null
                                      ? 'Previous ${prev!.heightCm} cm'
                                      : 'No previous value'),
                              child: NtTextField(
                                controller: _heightCtrl,
                                hintText: 'e.g. 91.2',
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                onChanged: (_) {
                                  setState(() {});
                                  _persistDraft();
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: NtLabeledField(
                              label: 'MUAC (cm)',
                              helper: _sanityHint(
                                      _muacCtrl.text, 6, 25, 'cm') ??
                                  (prev?.muacCm != null
                                      ? 'Previous ${prev!.muacCm} cm'
                                      : 'No previous value'),
                              child: NtTextField(
                                controller: _muacCtrl,
                                hintText: 'e.g. 12.1',
                                keyboardType:
                                    const TextInputType.numberWithOptions(
                                  decimal: true,
                                ),
                                onChanged: (_) {
                                  setState(() {});
                                  _persistDraft();
                                },
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: NtLabeledField(
                              label: 'SD score',
                              helper: prev?.sdScoreRaw != null
                                  ? 'Previous ${prev!.sdScoreRaw}'
                                  : 'No previous value',
                              child: NtTextField(
                                controller: _sdCtrl,
                                hintText: 'e.g. -2.5 or <-3',
                                onChanged: (_) => _persistDraft(),
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),
                      const Text(
                        'Nutritional classification',
                        style: AppTypography.sectionTitle,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final status
                              in NutritionalClassification.values) ...[
                            Expanded(
                              child: _ClassificationChip(
                                status: status,
                                selected: _selectedStatus == status,
                                onTap: () {
                                  setState(() {
                                    _selectedStatus = status;
                                    _validationError = null;
                                  });
                                  _persistDraft();
                                },
                              ),
                            ),
                            if (status != NutritionalClassification.notAssessed)
                              const SizedBox(width: 6),
                          ],
                        ],
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Enter or confirm the classification as an authorised user.',
                        style: AppTypography.helper,
                      ),
                      if (_validationError != null) ...[
                        const SizedBox(height: 8),
                        Text(
                          _validationError!,
                          style: AppTypography.captionBold.copyWith(
                            color: AppColors.samText,
                          ),
                        ),
                      ],
                      const SizedBox(height: 14),
                      NtMutedCard(
                        padding: EdgeInsets.zero,
                        child: Column(
                          children: [
                            InkWell(
                              borderRadius:
                                  BorderRadius.circular(AppRadii.card),
                              onTap: () => setState(
                                () => _moreDetailsOpen = !_moreDetailsOpen,
                              ),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 14,
                                ),
                                child: Row(
                                  children: [
                                    const Expanded(
                                      child: Text(
                                        'More Details',
                                        style: AppTypography.bodyBold,
                                      ),
                                    ),
                                    AnimatedRotation(
                                      turns: _moreDetailsOpen ? 0.5 : 0,
                                      duration:
                                          const Duration(milliseconds: 180),
                                      child: const NtSvgIcon(
                                        NtAssets.chevronDown,
                                        size: 18,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            if (_moreDetailsOpen)
                              Padding(
                                padding:
                                    const EdgeInsets.fromLTRB(14, 0, 14, 14),
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Divider(),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Head circum. (cm)',
                                            child: NtTextField(
                                              controller: _hcCtrl,
                                              hintText: 'Optional',
                                              keyboardType: const TextInputType
                                                  .numberWithOptions(
                                                decimal: true,
                                              ),
                                              onChanged: (_) => _persistDraft(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Bilateral oedema',
                                            child: NtDropdownTile(
                                              label: 'Present?',
                                              value: _oedema.code,
                                              onTap: () {
                                                setState(() {
                                                  _oedema = switch (_oedema) {
                                                    TriStateFlag.unknown =>
                                                      TriStateFlag.no,
                                                    TriStateFlag.no =>
                                                      TriStateFlag.yes,
                                                    TriStateFlag.yes =>
                                                      TriStateFlag.unknown,
                                                  };
                                                });
                                                _persistDraft();
                                              },
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Fully immunized as per age',
                                      child: Row(
                                        children: [
                                          for (final opt
                                              in TriStateFlag.values)
                                            Padding(
                                              padding: const EdgeInsets.only(
                                                right: 8,
                                              ),
                                              child: NtFilterChip(
                                                label: opt.code,
                                                selected: _immunization == opt,
                                                onTap: () {
                                                  setState(
                                                    () => _immunization = opt,
                                                  );
                                                  _persistDraft();
                                                },
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Defects code',
                                            child: NtTextField(
                                              controller: _defectsCtrl,
                                              hintText: 'Optional',
                                              onChanged: (_) => _persistDraft(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Deficiencies code',
                                            child: NtTextField(
                                              controller: _deficienciesCtrl,
                                              hintText: 'Optional',
                                              onChanged: (_) => _persistDraft(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Diseases code',
                                            child: NtTextField(
                                              controller: _diseasesCtrl,
                                              hintText: 'Optional',
                                              onChanged: (_) => _persistDraft(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 10),
                                        Expanded(
                                          child: NtLabeledField(
                                            label: 'Dev. delays code',
                                            child: NtTextField(
                                              controller: _delaysCtrl,
                                              hintText: 'Optional',
                                              onChanged: (_) => _persistDraft(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Other observations',
                                      child: NtTextField(
                                        controller: _otherCtrl,
                                        hintText: 'Specify if any',
                                        onChanged: (_) => _persistDraft(),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Treatment given',
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              for (final opt
                                                  in TriStateFlag.values)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    right: 8,
                                                  ),
                                                  child: NtFilterChip(
                                                    label: opt.code,
                                                    selected:
                                                        _treatmentGiven == opt,
                                                    onTap: () {
                                                      setState(() =>
                                                          _treatmentGiven =
                                                              opt);
                                                      _persistDraft();
                                                    },
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          NtTextField(
                                            controller: _treatmentCtrl,
                                            hintText:
                                                'Details (e.g. Nutrition counselling)',
                                            onChanged: (_) => _persistDraft(),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Referred to higher centre',
                                      child: Column(
                                        children: [
                                          Row(
                                            children: [
                                              for (final opt
                                                  in TriStateFlag.values)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                    right: 8,
                                                  ),
                                                  child: NtFilterChip(
                                                    label: opt.code,
                                                    selected:
                                                        _isReferred == opt,
                                                    onTap: () {
                                                      setState(() =>
                                                          _isReferred = opt);
                                                      _persistDraft();
                                                    },
                                                  ),
                                                ),
                                            ],
                                          ),
                                          const SizedBox(height: 8),
                                          NtTextField(
                                            controller: _referralCtrl,
                                            hintText:
                                                'Referred location (NRC Taloda, SDH, VCDC)',
                                            onChanged: (_) => _persistDraft(),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Feedback status',
                                      child: NtTextField(
                                        controller: _feedbackCtrl,
                                        hintText: 'Optional',
                                        onChanged: (_) => _persistDraft(),
                                      ),
                                    ),
                                    const SizedBox(height: 12),
                                    NtLabeledField(
                                      label: 'Remarks',
                                      child: NtTextField(
                                        controller: _remarksCtrl,
                                        hintText: 'Additional visit notes',
                                        maxLines: 2,
                                        onChanged: (_) => _persistDraft(),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              NtBottomActionBar(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_isEditMode) ...[
                      NtLabeledField(
                        label: 'Reason for correction (required)',
                        child: NtTextField(
                          controller: _reasonCtrl,
                          hintText: 'e.g. Updated Visit 2 weight / typo fix',
                        ),
                      ),
                      const SizedBox(height: 10),
                    ],
                    NtPrimaryButton(
                      label: _isEditMode ? 'Save changes' : 'Save Follow-up',
                      onPressed: _onReview,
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

class _ClassificationChip extends StatelessWidget {
  const _ClassificationChip({
    required this.status,
    required this.selected,
    required this.onTap,
  });

  final NutritionalClassification status;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (bg, fg, border) = switch ((status, selected)) {
      (NutritionalClassification.sam, true) => (
          AppColors.samBg,
          AppColors.samText,
          AppColors.samText.withValues(alpha: 0.35),
        ),
      (NutritionalClassification.mam, true) => (
          AppColors.mamBg,
          AppColors.mamText,
          AppColors.mamText.withValues(alpha: 0.35),
        ),
      (NutritionalClassification.normal, true) => (
          AppColors.normalBg,
          AppColors.normalText,
          AppColors.primary.withValues(alpha: 0.35),
        ),
      (NutritionalClassification.notAssessed, true) => (
          AppColors.border,
          AppColors.textPrimary,
          AppColors.textSecondary.withValues(alpha: 0.35),
        ),
      _ => (AppColors.surfaceMuted, AppColors.textSecondary, Colors.transparent),
    };

    return Material(
      color: bg,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(AppRadii.input),
        side: BorderSide(color: border),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AppRadii.input),
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          alignment: Alignment.center,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
          child: Text(
            status.label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppTypography.captionBold.copyWith(color: fg, fontSize: 11),
          ),
        ),
      ),
    );
  }
}
