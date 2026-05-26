import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:go_router/go_router.dart';
import 'package:connek_frontend/core/ui/componentes/typography.dart';
import 'package:connek_frontend/core/ui/componentes/layout/buttons.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/features/sell/presentation/views/services/service_mini_card_widget.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessServicesSection extends StatelessWidget {
  final List<dynamic> services;
  final Map<String, dynamic> t;

  const BusinessServicesSection({
    super.key,
    required this.services,
    required this.t,
  });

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
              AppText.h4(t['services'] ?? 'Servicios'),
              AppButton.ghost(
                text: t['add'] ?? 'Añadir',
                icon: HugeIcons.strokeRoundedAdd01,
                onPressed: () => context.push('/business/create-service'),
              ),
            ],
          ),
          const SizedBox(height: 20),
          if (services.isEmpty)
            _NoServicesCard(t: t)
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: services.map((e) {
                return InkWell(
                  onTap: () {
                    context.push('/business/create-service', extra: e);
                  },
                  borderRadius: BorderRadius.circular(20),
                  child: ServiceMiniCardWidget(service: e),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}

class _NoServicesCard extends StatelessWidget {
  final Map<String, dynamic> t;
  const _NoServicesCard({required this.t});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Icon(HugeIcons.strokeRoundedBrain01, size: 40, color: CkColors.neutral400),
            const SizedBox(height: 10),
            AppText.p(
              t['no_services'] ?? 'No hay servicios registrados',
              style: TextStyle(color: CkColors.neutral600),
            ),
          ],
        ),
      ),
    );
  }
}
