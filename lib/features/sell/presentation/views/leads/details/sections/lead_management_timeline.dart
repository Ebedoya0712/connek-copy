import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadManagementTimeline extends ConsumerWidget {
  final Lead lead;

  const LeadManagementTimeline({super.key, required this.lead});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessData = ref.watch(businessProvider).value;

    final hasMissingDate = lead.bookingMade && lead.proposedBookingDate == null;
    final hasDraftProposals = businessData?.quotes.any(
          (q) => q['status'] == 'draft' && q['lead_id'] == lead.id,
        ) ??
        false;

    // Define the sequence of steps
    final steps = <_InteractiveStep>[
      _InteractiveStep(
        title: 'Review Lead',
        isActive: lead.seen,
        fieldToUpdate: 'seen',
        time: lead.seen ? lead.createdAt.add(const Duration(minutes: 5)) : null,
      ),
      _InteractiveStep(
        title: 'Contact Client',
        isActive: lead.clientContacted,
        fieldToUpdate: 'client_contacted',
      ),
      _InteractiveStep(
        title: 'Send Proposal',
        isActive: lead.proposalSent,
        fieldToUpdate: 'proposal_sent',
        warningText: hasDraftProposals ? 'Draft proposals pending' : null,
      ),
      _InteractiveStep(
        title: 'Proposal Accepted',
        isActive: lead.proposalAccepted,
        fieldToUpdate: 'proposal_accepted',
      ),
      _InteractiveStep(
        title: 'Make Booking',
        isActive: lead.bookingMade,
        fieldToUpdate: 'booking_made',
        warningText: hasMissingDate ? 'Missing booking date' : null,
        extraWidget: _AppointmentAction(
          isDark: isDark,
          lead: lead,
          hasDate: lead.proposedBookingDate != null,
        ),
      ),
      _InteractiveStep(
        title: 'Receive Payment',
        isActive: lead.paymentMade,
        fieldToUpdate: 'payment_made',
      ),
    ];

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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Section Title ─────────────────────────────────────────
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(AppSpacing.px6),
                decoration: BoxDecoration(
                  color: CkColors.info500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(AppRadius.sm),
                ),
                child: Icon(
                  HugeIcons.strokeRoundedChartHistogram,
                  size: 16,
                  color: CkColors.info500,
                ),
              ),
              const SizedBox(width: AppSpacing.px10),
              Text(
                'Lead Progress',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textXl,
                  fontWeight: AppTypography.bold,
                  color: AppColors.primary(context),
                ),
              ),
            ],
          ),
          const SizedBox(height: AppSpacing.px20),

          // ── Interactive Steps ─────────────────────────────────────
          ...List.generate(steps.length, (i) {
            final step = steps[i];
            final isLast = i == steps.length - 1;
            return _buildStepNode(context, ref, step, isLast, isDark);
          }),

          // ── Divider ───────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.px16),
            child: Divider(
              height: 1,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.06)
                  : CkColors.neutral1000.withValues(alpha: 0.06),
            ),
          ),

          // ── Lead Status ───────────────────────────────────────────
          Text(
            'Lead Status',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              fontWeight: AppTypography.medium,
              color: AppColors.muted(context),
            ),
          ),
          const SizedBox(height: AppSpacing.px8),
          _StatusSelector(
            currentStatus:
                ['open', 'completed', 'cancelled'].contains(lead.status)
                    ? lead.status
                    : 'open',
            isDark: isDark,
            onChanged: (val) {
              if (val == 'completed') {
                ref.read(businessProvider.notifier).completeLead(lead.id);
              } else {
                ref.read(businessProvider.notifier).updateLeadField(
                  lead.id,
                  {'status': val},
                );
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildStepNode(
    BuildContext context,
    WidgetRef ref,
    _InteractiveStep step,
    bool isLast,
    bool isDark,
  ) {
    // Determine connection line color based on next step or current step
    final activeColor = CkColors.info500;
    final inactiveColor = isDark ? CkColors.neutral600 : CkColors.neutral300;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Timeline Dot + Connector ───────────────────────────────
          SizedBox(
            width: 24,
            child: Column(
              children: [
                Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: step.isActive
                        ? activeColor.withValues(alpha: 0.15)
                        : Colors.transparent,
                    border: Border.all(
                      color: step.isActive ? activeColor : inactiveColor,
                      width: step.isActive ? 2.5 : 1.5,
                    ),
                  ),
                  child: step.isActive
                      ? Center(
                          child: Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              color: activeColor,
                            ),
                          ),
                        )
                      : null,
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(
                        vertical: AppSpacing.px4,
                      ),
                      color: step.isActive
                          ? activeColor.withValues(alpha: 0.3)
                          : inactiveColor.withValues(alpha: 0.5),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.px12),

          // ── Step Content ──────────────────────────────────────────
          Expanded(
            child: Container(
              margin: EdgeInsets.only(
                bottom: isLast ? 0 : AppSpacing.px16,
              ),
              padding: const EdgeInsets.all(AppSpacing.px12),
              decoration: BoxDecoration(
                color: step.isActive
                    ? activeColor.withValues(alpha: isDark ? 0.06 : 0.04)
                    : isDark
                        ? CkColors.neutral0.withValues(alpha: 0.015)
                        : CkColors.neutral1000.withValues(alpha: 0.015),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: step.isActive
                      ? activeColor.withValues(alpha: 0.1)
                      : isDark
                          ? CkColors.neutral0.withValues(alpha: 0.03)
                          : CkColors.neutral1000.withValues(alpha: 0.03),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          step.title,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: AppTypography.textMd,
                            fontWeight: step.isActive
                                ? AppTypography.semibold
                                : AppTypography.medium,
                            color: step.isActive
                                ? AppColors.primary(context)
                                : AppColors.muted(context),
                          ),
                        ),
                      ),
                      SizedBox(
                        height: 24,
                        child: Switch.adaptive(
                          value: step.isActive,
                          activeTrackColor: activeColor,
                          onChanged: (val) {
                            ref
                                .read(businessProvider.notifier)
                                .updateLeadField(lead.id, {
                              step.fieldToUpdate: val,
                            });
                          },
                        ),
                      ),
                    ],
                  ),
                  if (step.warningText != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.px8),
                      child: Row(
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedAlert01,
                            size: 14,
                            color: CkColors.warning500,
                          ),
                          const SizedBox(width: AppSpacing.px6),
                          Text(
                            step.warningText!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: AppTypography.textXs,
                              fontWeight: AppTypography.medium,
                              color: CkColors.warning500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  if (step.extraWidget != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.px12),
                      child: step.extraWidget!,
                    ),
                  if (step.time != null)
                    Padding(
                      padding: const EdgeInsets.only(top: AppSpacing.px8),
                      child: Text(
                        'Completed at ${step.time!.hour}:${step.time!.minute.toString().padLeft(2, '0')}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textXs,
                          color: AppColors.muted(context),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Models ───────────────────────────────────────────────────────────────────

class _InteractiveStep {
  final String title;
  final bool isActive;
  final String fieldToUpdate;
  final DateTime? time;
  final String? warningText;
  final Widget? extraWidget;

  const _InteractiveStep({
    required this.title,
    required this.isActive,
    required this.fieldToUpdate,
    this.time,
    this.warningText,
    this.extraWidget,
  });
}

// ── Embedded Action Widgets ──────────────────────────────────────────────────

class _AppointmentAction extends ConsumerStatefulWidget {
  final bool isDark;
  final Lead lead;
  final bool hasDate;

  const _AppointmentAction({
    required this.isDark,
    required this.lead,
    required this.hasDate,
  });

  @override
  ConsumerState<_AppointmentAction> createState() => _AppointmentActionState();
}

class _AppointmentActionState extends ConsumerState<_AppointmentAction> {
  bool _pressed = false;

  Future<void> _proposeAppointment() async {
    final date = await showDatePicker(
      context: context,
      initialDate: DateTime.now(),
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 365)),
    );
    if (date != null && context.mounted) {
      final time = await showTimePicker(
        context: context,
        initialTime: TimeOfDay.now(),
      );
      if (time != null && context.mounted) {
        final dateTime = DateTime(
          date.year,
          date.month,
          date.day,
          time.hour,
          time.minute,
        );
        await ref
            .read(businessProvider.notifier)
            .updateLeadField(widget.lead.id, {
          'proposed_booking_date': dateTime.toIso8601String(),
        });
        if (!context.mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              'Appointment proposed for ${DateFormat('dd/MM', Localizations.localeOf(context).languageCode).format(date)} at ${time.format(context)}',
            ),
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    if (widget.hasDate) {
      final dt = widget.lead.proposedBookingDate!;
      return Container(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.px12,
          vertical: AppSpacing.px8,
        ),
        decoration: BoxDecoration(
          color: CkColors.success500.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(AppRadius.sm),
          border: Border.all(
            color: CkColors.success500.withValues(alpha: 0.2),
          ),
        ),
        child: Row(
          children: [
            Icon(
              HugeIcons.strokeRoundedCalendar01,
              size: 14,
              color: CkColors.success500,
            ),
            const SizedBox(width: AppSpacing.px8),
            Expanded(
              child: Text(
                'Booked for ${DateFormat('MMM dd', Localizations.localeOf(context).languageCode).format(dt)} at ${TimeOfDay.fromDateTime(dt).format(context)}',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textXs,
                  fontWeight: AppTypography.medium,
                  color: CkColors.success500,
                ),
              ),
            ),
            GestureDetector(
              onTap: _proposeAppointment,
              child: Padding(
                padding: const EdgeInsets.only(left: 8.0),
                child: Text(
                  'Change',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textXs,
                    fontWeight: AppTypography.semibold,
                    color: CkColors.success500,
                    decoration: TextDecoration.underline,
                    decorationColor: CkColors.success500,
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        _proposeAppointment();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1.0,
        duration: AppDurations.fast,
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.px10),
          decoration: BoxDecoration(
            color: widget.isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral1000.withValues(alpha: 0.04),
            borderRadius: BorderRadius.circular(AppRadius.sm),
            border: Border.all(
              color: widget.isDark
                  ? CkColors.neutral0.withValues(alpha: 0.1)
                  : CkColors.neutral1000.withValues(alpha: 0.06),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 14,
                color: AppColors.primary(context),
              ),
              const SizedBox(width: AppSpacing.px6),
              Text(
                'Propose Appointment',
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

// ── Lead Status ──────────────────────────────────────────────────────────────

class _StatusSelector extends StatelessWidget {
  final String currentStatus;
  final bool isDark;
  final ValueChanged<String> onChanged;

  const _StatusSelector({
    required this.currentStatus,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    const statuses = [
      ('open', 'Open', CkColors.info500),
      ('completed', 'Completed', CkColors.success500),
      ('cancelled', 'Cancelled', CkColors.error500),
    ];

    return Container(
      padding: const EdgeInsets.all(AppSpacing.px4),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.04)
            : CkColors.neutral1000.withValues(alpha: 0.03),
        borderRadius: AppRadius.fullAll,
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
        ),
      ),
      child: Row(
        children: statuses.map((s) {
          final (value, label, color) = s;
          final isActive = currentStatus == value;
          return Expanded(
            child: GestureDetector(
              onTap: () => onChanged(value),
              child: AnimatedContainer(
                duration: AppDurations.normal,
                curve: AppCurves.standard,
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.px8),
                decoration: BoxDecoration(
                  color: isActive
                      ? color.withValues(alpha: 0.12)
                      : Colors.transparent,
                  borderRadius: AppRadius.fullAll,
                ),
                child: Center(
                  child: Text(
                    label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textSm,
                      fontWeight: isActive
                          ? AppTypography.semibold
                          : AppTypography.regular,
                      color: isActive ? color : AppColors.muted(context),
                    ),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
