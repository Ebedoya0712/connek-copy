import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:go_router/go_router.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadClientCard extends ConsumerWidget {
  final Lead lead;

  const LeadClientCard({super.key, required this.lead});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};

    final name = '${lead.clientFirstName} ${lead.clientLastName}'.trim();
    final leadImage = lead.clientImageUrl;
    final bucket = lead.isOboBusiness ? 'business' : 'client';
    final imageUrl = (leadImage != null && leadImage.isNotEmpty)
        ? (leadImage.startsWith('http')
            ? leadImage
            : 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/$bucket/${lead.clientId}/$leadImage')
        : '';

    final dateStr =
        '${lead.createdAt.day}/${lead.createdAt.month}/${lead.createdAt.year}'
        '  ${lead.createdAt.hour}:${lead.createdAt.minute.toString().padLeft(2, '0')}';
    final amount = (lead.requestBudgetMax ?? 0) / 100.0;

    // Status
    String statusText;
    Color statusColor;
    if (lead.status == 'completed' || lead.status == 'converted') {
      statusText = t['lead_status_completed'] ?? 'Completed';
      statusColor = CkColors.success500;
    } else if (lead.status == 'cancelled' || lead.status == 'declined') {
      statusText = t['lead_status_cancelled'] ?? 'Cancelled';
      statusColor = CkColors.error500;
    } else {
      statusText = t['lead_status_pending'] ?? 'Pending';
      statusColor = CkColors.warning500;
    }

    return Container(
      padding: const EdgeInsets.all(AppSpacing.px20),
      decoration: BoxDecoration(
        color: AppColors.surface(context),
        borderRadius: AppRadius.cardAll,
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
        ),
        boxShadow: AppShadows.card(isDark),
      ),
      child: Column(
        children: [
          // ── Avatar + name + status ────────────────────────────────
          Row(
            children: [
              // Gradient-ring avatar
              Container(
                padding: const EdgeInsets.all(2.5),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(AppRadius.lg),
                  gradient: const LinearGradient(
                    colors: AppColors.businessGradient,
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: _Avatar(url: imageUrl, isDark: isDark),
              ),
              const SizedBox(width: AppSpacing.px12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name.isNotEmpty ? name : 'Client',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textXl,
                        fontWeight: AppTypography.bold,
                        color: AppColors.primary(context),
                      ),
                    ),
                    const SizedBox(height: AppSpacing.px2),
                    Text(
                      'Lead #${lead.id}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textSm,
                        color: AppColors.muted(context),
                      ),
                    ),
                  ],
                ),
              ),
              // Status badge
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.px10,
                  vertical: AppSpacing.px4,
                ),
                decoration: BoxDecoration(
                  color: statusColor.withValues(alpha: 0.1),
                  borderRadius: AppRadius.fullAll,
                ),
                child: Text(
                  statusText,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textXs,
                    fontWeight: AppTypography.bold,
                    color: statusColor,
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: AppSpacing.px16),

          // ── Meta row: date + budget ───────────────────────────────
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedTime01,
                size: 14,
                color: AppColors.muted(context),
              ),
              const SizedBox(width: AppSpacing.px4),
              Expanded(
                child: Text(
                  dateStr,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textSm,
                    color: AppColors.muted(context),
                  ),
                ),
              ),
              if (amount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.px10,
                    vertical: AppSpacing.px4,
                  ),
                  decoration: BoxDecoration(
                    color: CkColors.success500.withValues(alpha: 0.1),
                    borderRadius: AppRadius.fullAll,
                  ),
                  child: Text(
                    '\$${amount.toStringAsFixed(0)}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textSm,
                      fontWeight: AppTypography.bold,
                      color: CkColors.success500,
                    ),
                  ),
                ),
            ],
          ),

          const SizedBox(height: AppSpacing.px16),

          // ── Action buttons ────────────────────────────────────────
          Row(
            children: [
              Expanded(
                child: _ActionPill(
                  icon: HugeIcons.strokeRoundedMessage01,
                  label: t['lead_action_message'] ?? 'Message',
                  isDark: isDark,
                  onTap: () => context.push('/chats/${lead.id}'),
                ),
              ),
              const SizedBox(width: AppSpacing.px10),
              Expanded(
                child: _ActionPill(
                  icon: HugeIcons.strokeRoundedCall,
                  label: t['lead_action_call'] ?? 'Call',
                  isDark: isDark,
                  onTap: () async {
                    final uri = Uri.parse('tel:${lead.clientPhone ?? ""}');
                    if (await canLaunchUrl(uri)) {
                      await launchUrl(uri);
                    } else if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            t['lead_error_call_failed'] ??
                                'Could not initiate call',
                          ),
                        ),
                      );
                    }
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ── Sub-widgets ──────────────────────────────────────────────────────────────

class _Avatar extends StatelessWidget {
  final String url;
  final bool isDark;
  const _Avatar({required this.url, required this.isDark});

  @override
  Widget build(BuildContext context) {
    const size = 52.0;
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral700 : CkColors.neutral200,
        borderRadius: BorderRadius.circular(AppRadius.md),
      ),
      child: Icon(
        HugeIcons.strokeRoundedUser,
        color: AppColors.muted(context),
        size: 26,
      ),
    );

    if (url.isEmpty) return placeholder;

    return CachedNetworkImage(
      imageUrl: url,
      imageBuilder: (_, img) => Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(AppRadius.md),
          image: DecorationImage(image: img, fit: BoxFit.cover),
        ),
      ),
      placeholder: (_, _) => placeholder,
      errorWidget: (_, _, _) => placeholder,
    );
  }
}

class _ActionPill extends StatefulWidget {
  final IconData icon;
  final String label;
  final bool isDark;
  final VoidCallback onTap;

  const _ActionPill({
    required this.icon,
    required this.label,
    required this.isDark,
    required this.onTap,
  });

  @override
  State<_ActionPill> createState() => _ActionPillState();
}

class _ActionPillState extends State<_ActionPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.96 : 1.0,
        duration: AppDurations.fast,
        curve: AppCurves.standard,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.px12),
          decoration: BoxDecoration(
            color: widget.isDark
                ? CkColors.neutral0.withValues(alpha: 0.06)
                : CkColors.neutral1000.withValues(alpha: 0.03),
            borderRadius: AppRadius.cardAll,
            border: Border.all(
              color: widget.isDark
                  ? CkColors.neutral0.withValues(alpha: 0.08)
                  : CkColors.neutral1000.withValues(alpha: 0.05),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(widget.icon, size: 16, color: AppColors.muted(context)),
              const SizedBox(width: AppSpacing.px6),
              Text(
                widget.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.medium,
                  color: AppColors.primary(context),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
