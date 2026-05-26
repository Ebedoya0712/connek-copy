import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class GregIntegrationsTab extends ConsumerWidget {
  final List<String> phoneNumbers;
  final String? selectedPhone;
  final ValueChanged<String?> onPhoneChanged;
  final List<String> instagramAccounts;
  final String? selectedInstagram;
  final ValueChanged<String?> onInstagramChanged;

  const GregIntegrationsTab({
    super.key,
    required this.phoneNumbers,
    required this.selectedPhone,
    required this.onPhoneChanged,
    required this.instagramAccounts,
    required this.selectedInstagram,
    required this.onInstagramChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).value ?? {};

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        // ── WhatsApp ──────────────────────────────────────────────────
        _IntegrationBox(
          icon: HugeIcons.strokeRoundedWhatsapp,
          iconColor: CkColors.success500,
          name: 'WhatsApp',
          description: t['greg_int_wa_desc'] ??
              'Connect a WhatsApp number so Greg can assist your clients.',
          items: phoneNumbers,
          selectedItem: selectedPhone,
          onChanged: onPhoneChanged,
          placeholder: t['greg_int_wa_placeholder'] ?? 'Select a number',
          emptyLabel: t['greg_int_wa_empty'] ?? 'No numbers registered',
          connectedLabel: t['greg_int_connected'] ?? 'Connected',
          notConnectedLabel: t['greg_int_not_connected'] ?? 'Not connected',
          noneLabel: t['greg_int_none'] ?? 'None',
        ),

        const SizedBox(height: 16),

        // ── Instagram ─────────────────────────────────────────────────
        _IntegrationBox(
          icon: HugeIcons.strokeRoundedInstagram,
          iconColor: CkColors.error500,
          name: 'Instagram',
          description: t['greg_int_ig_desc'] ??
              'Connect an Instagram account so Greg can reply to messages.',
          items: instagramAccounts,
          selectedItem: selectedInstagram,
          onChanged: onInstagramChanged,
          placeholder: t['greg_int_ig_placeholder'] ?? 'Select an account',
          emptyLabel: t['greg_int_ig_empty'] ?? 'No accounts registered',
          connectedLabel: t['greg_int_connected'] ?? 'Connected',
          notConnectedLabel: t['greg_int_not_connected'] ?? 'Not connected',
          noneLabel: t['greg_int_none'] ?? 'None',
        ),
      ],
    );
  }
}

// ────────────────────────────────────────────��────────────────────────────────

class _IntegrationBox extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String name;
  final String description;
  final List<String> items;
  final String? selectedItem;
  final ValueChanged<String?> onChanged;
  final String placeholder;
  final String emptyLabel;
  final String connectedLabel;
  final String notConnectedLabel;
  final String noneLabel;

  const _IntegrationBox({
    required this.icon,
    required this.iconColor,
    required this.name,
    required this.description,
    required this.items,
    required this.selectedItem,
    required this.onChanged,
    required this.placeholder,
    required this.emptyLabel,
    required this.connectedLabel,
    required this.notConnectedLabel,
    required this.noneLabel,
  });

  @override
  Widget build(BuildContext context) {
    final isConnected = selectedItem != null && selectedItem!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CkBnk.bnk1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isConnected
              ? iconColor.withValues(alpha: 0.3)
              : CkColors.neutral0.withValues(alpha: 0.07),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header row
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: iconColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: iconColor, size: 24),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  name,
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: isConnected
                      ? CkColors.success400.withValues(alpha: 0.12)
                      : CkColors.neutral0.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: isConnected
                        ? CkColors.success400.withValues(alpha: 0.3)
                        : CkColors.neutral0.withValues(alpha: 0.1),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isConnected
                            ? CkColors.success400
                            : CkColors.white38,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      isConnected ? connectedLabel : notConnectedLabel,
                      style: TextStyle(
                        color: isConnected
                            ? CkColors.success400
                            : CkColors.white38,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          Text(
            description,
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.45),
              fontSize: 13,
              height: 1.4,
            ),
          ),

          const SizedBox(height: 16),

          // Dropdown
          if (items.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.08)),
              ),
              child: Text(
                emptyLabel,
                style: TextStyle(
                  color: CkColors.neutral0.withValues(alpha: 0.3),
                  fontSize: 13,
                ),
              ),
            )
          else
            Container(
              decoration: BoxDecoration(
                color: CkColors.neutral0.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.08)),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: selectedItem,
                  hint: Text(
                    placeholder,
                    style: TextStyle(
                      color: CkColors.neutral0.withValues(alpha: 0.35),
                      fontSize: 13,
                    ),
                  ),
                  isExpanded: true,
                  dropdownColor: CkColors.neutral800,
                  borderRadius: BorderRadius.circular(12),
                  icon: Icon(
                    HugeIcons.strokeRoundedArrowDown01,
                    color: CkColors.neutral0.withValues(alpha: 0.4),
                    size: 18,
                  ),
                  style: const TextStyle(
                    color: CkColors.neutral0,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  items: [
                    DropdownMenuItem<String>(
                      value: null,
                      child: Text(
                        noneLabel,
                        style: TextStyle(
                          color: CkColors.neutral0.withValues(alpha: 0.4),
                        ),
                      ),
                    ),
                    ...items.map((item) => DropdownMenuItem<String>(
                          value: item,
                          child: Text(item),
                        )),
                  ],
                  onChanged: onChanged,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
