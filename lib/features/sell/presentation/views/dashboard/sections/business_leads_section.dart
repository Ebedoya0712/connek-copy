import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/ui/componentes/typography.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/views/leads/lead_newx_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessLeadsSection extends StatelessWidget {
  final List<Lead> leads;
  final Map<String, dynamic> t;

  const BusinessLeadsSection({super.key, required this.leads, required this.t});

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: theme.colorScheme.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              AppText.h4(t['recent_leads'] ?? 'Leads recientes'),
              // Optional: Add "View All" button here if needed
            ],
          ),
          const SizedBox(height: 20),
          if (leads.isEmpty)
            _NoLeadsCard(t: t)
          else
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...leads
                      .take(5)
                      .map(
                        (lead) => Padding(
                          padding: const EdgeInsets.only(right: 12),
                          child: LeadNewxWidget(lead: lead),
                        ),
                      ),
                  if (leads.length > 5)
                    _SeeAllLeadsCard(excessCount: leads.length - 5, t: t),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _NoLeadsCard extends StatelessWidget {
  final Map<String, dynamic> t;
  const _NoLeadsCard({required this.t});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Icon(HugeIcons.strokeRoundedInbox, size: 40, color: CkColors.neutral400),
            const SizedBox(height: 10),
            AppText.p(
              t['no_leads_yet'] ?? 'No hay leads recientes',
              style: TextStyle(color: CkColors.neutral600),
            ),
          ],
        ),
      ),
    );
  }
}

class _SeeAllLeadsCard extends StatelessWidget {
  final int excessCount;
  final Map<String, dynamic> t;

  const _SeeAllLeadsCard({required this.excessCount, required this.t});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 160,
      height: 200,
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1
            : CkColors.neutral50, // Match card bg
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CkColors.neutral500.withValues(alpha: 0.2)),
      ),
      child: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: CkColors.info500.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: AppText.h4(
                '+$excessCount',
                style: const TextStyle(color: CkColors.info500),
              ),
            ),
            const SizedBox(height: 8),
            AppText.small(t['see_all'] ?? 'Ver todos'),
          ],
        ),
      ),
    );
  }
}
