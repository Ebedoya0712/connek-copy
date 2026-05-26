import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/calls/sheets/schedule_call_sheet.dart';

import 'package:connek_frontend/core/utils/display.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/make_offer_sheet.dart';
import 'package:connek_frontend/features/search/models/job_request_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadDetailsPage extends ConsumerStatefulWidget {
  final Lead lead;
  final Map<String, dynamic>? service;
  final bool inSheet;

  const LeadDetailsPage({
    super.key,
    required this.lead,
    this.service,
    this.inSheet = false,
  });

  @override
  ConsumerState<LeadDetailsPage> createState() => _LeadDetailsPageState();
}

class _LeadDetailsPageState extends ConsumerState<LeadDetailsPage> {
  Lead? _freshLead;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _fetchData();
  }

  Future<void> _fetchData() async {
    final notifier = ref.read(businessProvider.notifier);
    final leadData = await notifier.getLeadById(widget.lead.id);
    if (!mounted) return;
    setState(() {
      if (leadData != null) _freshLead = Lead.fromJson(leadData);
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final t = ref.watch(translationProvider).value ?? {};
    final locale = ref.watch(localeProvider);

    ref.listen(businessProvider, (prev, next) {
      if (prev?.value != next.value && next.hasValue) _fetchData();
    });

    final lead = _freshLead ?? widget.lead;
    final bgColor = AppColors.scaffold(context);
    final cardColor = AppColors.surface(context);
    final textColor = AppColors.primary(context);
    final mutedColor = AppColors.muted(context);

    final clientName =
        '${lead.clientFirstName} ${lead.clientLastName}'.trim();
    final leadImage = lead.clientImageUrl;
    final bucket = lead.isOboBusiness ? 'business' : 'client';
    final imageUrl = (leadImage != null && leadImage.isNotEmpty)
        ? (leadImage.startsWith('http')
            ? leadImage
            : 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/$bucket/${lead.clientId}/$leadImage')
        : '';

    return Scaffold(
      backgroundColor: bgColor,
      body: SafeArea(
        top: !widget.inSheet,
        bottom: false,
        child: CkPageEntry(
        child: Column(
          children: [
            // ── Header (Figma: ← back + title + ⋮ menu) ──
            Padding(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.px16,
                widget.inSheet ? AppSpacing.px12 : AppSpacing.px8,
                AppSpacing.px16,
                AppSpacing.px4,
              ),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => Navigator.pop(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.06)
                            : CkColors.neutral1000.withValues(alpha: 0.04),
                        borderRadius: BorderRadius.circular(100),
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        size: 20,
                        color: mutedColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Text(
                    t['lead_details_title'] ?? 'Lead detail',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textLg,
                      fontWeight: AppTypography.semibold,
                      color: textColor,
                    ),
                  ),
                  const Spacer(),
                  // 3-dot menu (Schedule call + Delete)
                  _LeadMenuButton(
                    isDark: isDark,
                    onSchedule: () => _handleScheduleCall(lead),
                    onDelete: () => _handleDelete(lead, t),
                    t: t,
                  ),
                ],
              ),
            ),

            // ── Content ──
            Expanded(
              child: _loading
                  ? const Center(
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: CkColors.info500,
                      ),
                    )
                  : SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(
                        AppSpacing.px16,
                        AppSpacing.px12,
                        AppSpacing.px16,
                        AppSpacing.px16,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // ── Hero centrado (avatar + name + tags) ──
                          // Figma: this is the first thing the eye lands on.
                          DsContactHero(
                            name: clientName.isNotEmpty
                                ? clientName
                                : 'Client',
                            avatarUrl: imageUrl.isNotEmpty ? imageUrl : null,
                            subtitle: _heroSubtitle(lead, t),
                          ),

                          // ── Servicio solicitado label ────────────
                          if (lead.requestDescription.trim().isNotEmpty) ...[
                            Row(
                              children: [
                                Icon(
                                  HugeIcons.strokeRoundedBriefcase01,
                                  color: CkColors.info600,
                                  size: 14,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  t['service_requested'] ??
                                      'Servicio solicitado',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.info600,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            // ── Description card ──
                            Container(
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: cardColor,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: AppColors.outline(context)
                                      .withValues(
                                          alpha: isDark ? 0.25 : 0.45),
                                ),
                              ),
                              child: Text(
                                lead.requestDescription,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  height: 1.5,
                                  color: textColor.withValues(alpha: 0.85),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                          ],

                          // ── Info tiles: Presupuesto + Fecha ────────
                          Row(
                            children: [
                              Expanded(
                                child: DsInfoTile(
                                  icon: HugeIcons.strokeRoundedMoney01,
                                  iconColor: CkColors.info600,
                                  label: t['budget'] ?? 'Presupuesto',
                                  value: _budgetLabel(lead, t),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: DsInfoTile(
                                  icon: HugeIcons.strokeRoundedCalendar03,
                                  iconColor: CkColors.warning500,
                                  label: t['date'] ?? 'Fecha',
                                  value: lead.proposedBookingDate != null
                                      ? formatDisplayDate(
                                          lead.proposedBookingDate!,
                                          locale: locale,
                                        )
                                      : formatDisplayDate(
                                          lead.createdAt,
                                          locale: locale,
                                        ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),

                          // ── Location card (Figma) ──────────────────
                          DsInfoTile(
                            icon: HugeIcons.strokeRoundedLocation01,
                            iconColor: CkColors.info600,
                            label: t['location'] ?? 'Location',
                            value: _locationLabel(lead, t),
                          ),
                        ],
                      ),
                    ),
            ),

            // ── Bottom action bar (Figma exacto) ───────────────────
            // [← back] [📅 calendar] + [Send offer pill]
            if (!_loading)
              DsBottomActionBar(
                leadingActions: [
                  DsBarIcon(
                    icon: HugeIcons.strokeRoundedArrowLeft01,
                    onTap: () => Navigator.pop(context),
                  ),
                  DsBarIcon(
                    icon: HugeIcons.strokeRoundedCalendarAdd02,
                    onTap: () => _handleScheduleCall(lead),
                  ),
                ],
                primary: DsBarPrimary(
                  icon: HugeIcons.strokeRoundedSent02,
                  label: t['send_offer'] ?? 'Send offer',
                  onTap: () => _openMakeOffer(lead),
                ),
              ),
          ],
        ),
        ),
      ),
    );
  }

  /// Etiqueta de location del lead. Si el request no especifica
  /// modalidad, default "Remote / Virtual" (matchea el Figma).
  String _locationLabel(Lead lead, Map<String, dynamic> t) {
    return t['remote_virtual'] ?? 'Remote / Virtual';
  }

  void _openMakeOffer(Lead lead) async {
    final job = JobRequestSearchItem(
      id: lead.requestId,
      title: lead.requestDescription,
      description: lead.requestDescription,
      status: lead.status,
      createdAt: lead.createdAt,
      budgetMinCents: lead.requestBudgetMin,
      budgetMaxCents: lead.requestBudgetMax,
      client: JobClient(
        id: lead.clientId,
        name: '${lead.clientFirstName} ${lead.clientLastName}'.trim(),
        profileImage: lead.clientImageUrl,
      ),
    );

    final created = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MakeOfferSheet(job: job),
    );

    if (created == true) _fetchData();
  }

  Future<void> _handleScheduleCall(Lead lead) async {
    final biz = ref.read(businessProvider).value?.businessProfile;
    if (biz == null) return;
    final rawId = biz['id'];
    final businessId = rawId is int ? rawId : int.tryParse('${rawId ?? ''}');
    if (businessId == null) return;
    final name = '${lead.clientFirstName} ${lead.clientLastName}'.trim();
    await ScheduleCallSheet.show(
      context,
      businessId: businessId,
      prefilledContactId: lead.clientId,
      prefilledContactName: name.isEmpty ? null : name,
    );
  }

  /// Subtitle "tags" del hero: combina indicadores del lead en una
  /// linea ("Potential Client • High Priority", "Direct lead",
  /// "Has proposal", etc.). Se filtra a max 2-3 tags por estetica.
  String _heroSubtitle(Lead lead, Map<String, dynamic> t) {
    final tags = <String>[];
    final status = lead.status.toLowerCase();
    if (status == 'pending' || status == 'new') {
      tags.add(t['potential_client'] ?? 'Potential Client');
    } else if (status == 'accepted' || status == 'paid') {
      tags.add(t['active_client'] ?? 'Active Client');
    } else if (status == 'rejected') {
      tags.add(t['rejected'] ?? 'Rejected');
    }
    if (lead.requestIsDirect) {
      tags.add(t['high_priority'] ?? 'High Priority');
    }
    return tags.take(2).join('  •  ');
  }

  /// "$889 - $6,000" si hay min y max, "$X,XXX" si solo uno, o
  /// "Sin presupuesto" si ambos cero.
  String _budgetLabel(Lead lead, Map<String, dynamic> t) {
    final minC = lead.requestBudgetMin ?? 0;
    final maxC = lead.requestBudgetMax ?? 0;
    final min = minC / 100.0;
    final max = maxC / 100.0;
    if (max > 0 && min > 0 && min != max) {
      return '\$${min.toStringAsFixed(0)} - \$${max.toStringAsFixed(0)}';
    }
    if (max > 0) return '\$${max.toStringAsFixed(0)}';
    if (min > 0) return '\$${min.toStringAsFixed(0)}';
    return t['no_budget'] ?? 'Sin presupuesto';
  }

  Future<void> _handleDelete(Lead lead, Map<String, dynamic> t) async {
    showAppDialog(
      context: context,
      title: t['lead_action_delete'] ?? 'Delete Lead',
      description: t['lead_delete_confirm'] ??
          'This action cannot be undone. Are you sure?',
      okText: t['lead_delete_confirm_btn'] ?? 'Delete',
      cancelText: t['lead_delete_cancel'] ?? 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedDelete01,
      okCallback: () async {
        final error =
            await ref.read(businessProvider.notifier).deleteLead(lead.id);
        if (!context.mounted) return;

        if (error == null) {
          // Close the bottom sheet
          Navigator.of(context).pop();
          if (context.mounted) {
            showAppDialog(
              context: context,
              title: t['lead_deleted_title'] ?? 'Lead Deleted',
              description:
                  t['lead_deleted'] ?? 'The lead has been removed.',
              icon: HugeIcons.strokeRoundedCheckmarkCircle01,
            );
          }
        } else {
          // Don't close — show error with API message
          if (context.mounted) {
            showAppDialog(
              context: context,
              title: t['lead_delete_error_title'] ?? 'Error',
              description: error,
              icon: HugeIcons.strokeRoundedAlert01,
              destructive: true,
            );
          }
        }
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════════
// PRIVATE WIDGETS
// ═══════════════════════════════════════════════════════════════════════════════

/// Botón ⋮ del header. Reemplaza los 2 iconos sueltos (schedule + delete)
/// del diseño viejo. Tap → popup menu con las mismas acciones.
class _LeadMenuButton extends StatelessWidget {
  final bool isDark;
  final VoidCallback onSchedule;
  final VoidCallback onDelete;
  final Map<String, dynamic> t;

  const _LeadMenuButton({
    required this.isDark,
    required this.onSchedule,
    required this.onDelete,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<String>(
      tooltip: '',
      position: PopupMenuPosition.under,
      color: AppColors.surface(context),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: BorderSide(
          color: AppColors.outline(context)
              .withValues(alpha: isDark ? 0.2 : 0.4),
        ),
      ),
      onSelected: (v) {
        if (v == 'schedule') onSchedule();
        if (v == 'delete') onDelete();
      },
      itemBuilder: (_) => [
        PopupMenuItem(
          value: 'schedule',
          child: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedCalendarAdd02,
                  size: 18, color: CkColors.info500),
              const SizedBox(width: 10),
              Text(
                t['schedule_call'] ?? 'Schedule call',
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: 'delete',
          child: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedDelete01,
                  size: 18, color: CkColors.error500),
              const SizedBox(width: 10),
              Text(
                t['lead_action_delete'] ?? 'Delete',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14, color: CkColors.error500),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: 40,
        height: 40,
        decoration: BoxDecoration(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(100),
        ),
        child: Icon(
          HugeIcons.strokeRoundedMoreVertical,
          size: 20,
          color: AppColors.muted(context),
        ),
      ),
    );
  }
}
