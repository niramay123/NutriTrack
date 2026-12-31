import 'package:drift/drift.dart' show OrderingTerm;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../app/theme/app_colors.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/app_typography.dart';
import '../../core/database/app_database.dart';
import '../../core/utils/date_age_utils.dart';
import '../../core/widgets/nt_cards.dart';
import '../../core/widgets/nt_states.dart';
import '../../core/widgets/nt_top_bar.dart';
import '../../shared/state/app_providers.dart';

final localAuditTrailProvider = FutureProvider<List<AuditRecord>>((ref) {
  ref.watch(registryRevisionProvider);
  final db = ref.watch(appDatabaseProvider);
  return (db.select(db.auditRecords)
        ..orderBy([(a) => OrderingTerm.desc(a.occurredAt)])
        ..limit(100))
      .get();
});

/// Read-only viewer for immutable local `audit_records` (zero child PII shown).
class AuditTrailScreen extends ConsumerWidget {
  const AuditTrailScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auditAsync = ref.watch(localAuditTrailProvider);

    return Scaffold(
      appBar: NtBackAppBar(
        title: 'Audit trail',
        onBack: () => context.pop(),
      ),
      body: auditAsync.when(
        loading: () => const NtLoadingState(message: 'Loading audit log…'),
        error: (_, _) => const NtErrorState(
          title: 'Could not load audit trail',
          message: 'Unable to read local immutable audit records.',
        ),
        data: (records) {
          if (records.isEmpty) {
            return const Padding(
              padding: EdgeInsets.all(AppSpacing.screenX),
              child: NtEmptyState(
                title: 'No audit events yet',
                message:
                    'Registrations, screenings, corrections, merges, transfers, and exports are logged automatically.',
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.screenX,
              8,
              AppSpacing.screenX,
              24,
            ),
            itemCount: records.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (context, index) {
              final r = records[index];
              return NtCard(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(r.action, style: AppTypography.cardTitle),
                        ),
                        Text(
                          formatDisplayDate(r.occurredAt),
                          style: AppTypography.caption,
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${r.entityType} · ${r.source} · Device ${r.deviceId}',
                      style: AppTypography.captionMedium.copyWith(
                        color: AppColors.primaryAccent,
                      ),
                    ),
                    if (r.reason != null && r.reason!.trim().isNotEmpty) ...[
                      const SizedBox(height: 4),
                      Text(
                        'Reason: ${r.reason}',
                        style: AppTypography.caption,
                      ),
                    ],
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }
}
