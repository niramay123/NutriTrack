import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_buttons.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_inputs.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/domain/nutritrack_enums.dart';
import '../../shared/state/app_providers.dart';

/// Figma frame `15 · Register child` (node 2:311) — wired to SQLite AWCs.
class RegisterChildScreen extends ConsumerStatefulWidget {
  const RegisterChildScreen({super.key});

  @override
  ConsumerState<RegisterChildScreen> createState() =>
      _RegisterChildScreenState();
}

class _RegisterChildScreenState extends ConsumerState<RegisterChildScreen> {
  final _nameCtrl = TextEditingController();
  final _dobCtrl = TextEditingController();
  final _guardianCtrl = TextEditingController();
  final _contactCtrl = TextEditingController();
  Gender _gender = Gender.unknown;
  String? _awcId;
  String _awcName = '';
  String? _nameError;
  String? _dobError;
  String? _awcError;

  @override
  void initState() {
    super.initState();
    final draft = ref.read(dbRegistrationDraftProvider);
    _nameCtrl.text = draft.displayName;
    _dobCtrl.text = draft.dobRaw;
    _guardianCtrl.text = draft.guardianName;
    _contactCtrl.text = draft.guardianContact;
    _gender = draft.gender;
    _awcId = draft.awcId;
    _awcName = draft.awcName;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _dobCtrl.dispose();
    _guardianCtrl.dispose();
    _contactCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickOrAddAwc(List<Location> awcs) async {
    final nameCtrl = TextEditingController();
    final codeCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => Padding(
        padding: EdgeInsets.fromLTRB(
          20,
          16,
          20,
          MediaQuery.of(ctx).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Select AWC', style: AppTypography.appBarTitle),
              const SizedBox(height: 12),
              if (awcs.isNotEmpty)
                ...awcs.map(
                  (a) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(a.name, style: AppTypography.bodyBold),
                    subtitle: a.code == null ? null : Text(a.code!),
                    onTap: () {
                      setState(() {
                        _awcId = a.id;
                        _awcName = a.name;
                        _awcError = null;
                      });
                      Navigator.of(ctx).pop();
                    },
                  ),
                ),
              const Divider(height: 20),
              const Text(
                'Add a new Anganwadi centre',
                style: AppTypography.sectionTitle,
              ),
              const SizedBox(height: 10),
              NtLabeledField(
                label: 'Centre name',
                child: NtTextField(
                  controller: nameCtrl,
                  hintText: 'e.g. Dhanpur 3',
                ),
              ),
              const SizedBox(height: 10),
              NtLabeledField(
                label: 'Centre code (optional)',
                child: NtTextField(
                  controller: codeCtrl,
                  hintText: 'e.g. AWC-01',
                ),
              ),
              const SizedBox(height: 12),
              NtPrimaryButton(
                label: 'Save & select centre',
                onPressed: () async {
                  final n = nameCtrl.text.trim();
                  if (n.isEmpty) return;
                  final loc = await ref
                      .read(localChildrenRepositoryProvider)
                      .ensureAwc(name: n, code: codeCtrl.text);
                  ref.read(registryRevisionProvider.notifier).bump();
                  setState(() {
                    _awcId = loc.id;
                    _awcName = loc.name;
                    _awcError = null;
                  });
                  if (ctx.mounted) Navigator.of(ctx).pop();
                },
              ),
            ],
          ),
        ),
      ),
    );
    nameCtrl.dispose();
    codeCtrl.dispose();
  }

  void _onContinue(List<Location> awcs) {
    final trimmedName = _nameCtrl.text.trim();
    final rawDob = _dobCtrl.text.trim();
    DateTime? parsedDob;
    String? dobErr;
    if (rawDob.isNotEmpty) {
      parsedDob = tryParseUserDate(rawDob);
      if (parsedDob == null) {
        dobErr = 'Use YYYY-MM-DD, DD-MM-YYYY, or DD MMM YYYY.';
      }
    }

    final resolvedAwcId = _awcId ?? (awcs.isNotEmpty ? awcs.first.id : null);
    final resolvedAwcName = _awcName.isNotEmpty
        ? _awcName
        : (awcs.isNotEmpty ? awcs.first.name : '');

    setState(() {
      _nameError = trimmedName.isEmpty ? 'Please enter the child’s name.' : null;
      _dobError = dobErr;
      _awcError =
          resolvedAwcId == null ? 'Please select or add an Anganwadi centre.' : null;
    });
    if (_nameError != null || _dobError != null || _awcError != null) return;

    ref.read(dbRegistrationDraftProvider.notifier).update(
          DbRegistrationDraft(
            displayName: trimmedName,
            dobRaw: rawDob,
            dob: parsedDob,
            gender: _gender,
            awcId: resolvedAwcId,
            awcName: resolvedAwcName,
            guardianName: _guardianCtrl.text.trim(),
            guardianContact: _contactCtrl.text.trim(),
          ),
        );
    context.push('/children/register/review');
  }

  @override
  Widget build(BuildContext context) {
    final awcs = ref.watch(dbAwcListProvider).value ?? const <Location>[];
    final currentAwcLabel = _awcName.isNotEmpty
        ? _awcName
        : (awcs.isNotEmpty ? awcs.first.name : 'Select or add AWC');

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Register child',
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
                  const NtEyebrow('NEW CHILD RECORD'),
                  const SizedBox(height: 6),
                  const Text('Add a child', style: AppTypography.displayTitle),
                  const SizedBox(height: 6),
                  const Text(
                    'Optional fields can be added later if not yet available.',
                    style: AppTypography.body,
                  ),
                  const SizedBox(height: 18),
                  NtLabeledField(
                    label: 'Child name',
                    helper: _nameError,
                    child: NtTextField(
                      controller: _nameCtrl,
                      hintText: 'Full name as recorded',
                      onChanged: (_) {
                        if (_nameError != null) {
                          setState(() => _nameError = null);
                        }
                      },
                    ),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: NtLabeledField(
                          label: 'Date of birth (optional)',
                          helper: _dobError,
                          child: NtTextField(
                            controller: _dobCtrl,
                            hintText: 'DD-MM-YYYY',
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: NtLabeledField(
                          label: 'Gender (optional)',
                          child: NtDropdownTile(
                            label: 'Select',
                            value: switch (_gender) {
                              Gender.female => 'Girl',
                              Gender.male => 'Boy',
                              Gender.other => 'Other',
                              Gender.unknown => 'Unknown',
                            },
                            onTap: () => setState(() {
                              _gender = switch (_gender) {
                                Gender.unknown => Gender.female,
                                Gender.female => Gender.male,
                                Gender.male => Gender.other,
                                Gender.other => Gender.unknown,
                              };
                            }),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  NtLabeledField(
                    label: 'Anganwadi centre',
                    helper: _awcError,
                    child: NtDropdownTile(
                      label: 'Centre',
                      value: currentAwcLabel,
                      onTap: () => _pickOrAddAwc(awcs),
                    ),
                  ),
                  const SizedBox(height: 14),
                  NtLabeledField(
                    label: 'Guardian name (optional)',
                    child: NtTextField(
                      controller: _guardianCtrl,
                      hintText: 'Mother / father / caregiver',
                    ),
                  ),
                  const SizedBox(height: 14),
                  NtLabeledField(
                    label: 'Guardian contact (optional)',
                    child: NtTextField(
                      controller: _contactCtrl,
                      hintText: 'Mobile number',
                      keyboardType: TextInputType.phone,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const NtNoticeCard(
                    eyebrow: 'DUPLICATE SAFETY',
                    message:
                        'NutriTrack checks for similar existing children before creating a new permanent Child ID. It never merges automatically.',
                  ),
                ],
              ),
            ),
          ),
          NtBottomActionBar(
            child: NtPrimaryButton(
              label: 'Review details',
              onPressed: () => _onContinue(awcs),
            ),
          ),
        ],
      ),
    );
  }
}
