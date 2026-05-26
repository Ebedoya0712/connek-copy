import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/buy/models/service_request_model.dart';
import 'package:connek_frontend/features/buy/pages/client_request_details_page.dart';
import 'package:connek_frontend/features/buy/providers/client_requests_provider.dart';
import 'package:connek_frontend/features/buy/sheets/create_request_sheet.dart';

// ─────────────────────────────────────────────────────────────────────────────
// BUCKETS — logica de dominio de "etapa" de una oportunidad.
// Se preserva del codigo anterior porque mapea estado tecnico → estado de
// negocio que el usuario entiende.
// ─────────────────────────────────────────────────────────────────────────────

enum _Bucket { abierta, interes, negociando, lista, completas }

// `label` solia usarse para los filter chips. Removidos esos chips, solo
// queda `color` para tintar el icon-square del folder segun la etapa.
extension on _Bucket {
  Color get color => switch (this) {
        _Bucket.abierta => CkColors.warning500,
        _Bucket.interes => CkColors.info500,
        _Bucket.negociando => CkColors.secondary500,
        _Bucket.lista => CkColors.success500,
        _Bucket.completas => CkColors.neutral500,
      };
}

_Bucket _bucketFor(ServiceRequest r) {
  final status = r.status.toLowerCase();
  if (status == 'completed' || status == 'closed') return _Bucket.completas;
  if (r.proposals.isEmpty) return _Bucket.abierta;

  final hasAccepted = r.proposals.any((p) {
    final s = p.status.toLowerCase();
    return s == 'accepted' || s == 'paid' || s == 'sent' || s == 'pending';
  });
  if (hasAccepted) {
    final readyToPay = r.proposals.any((p) {
      final s = p.status.toLowerCase();
      return s == 'accepted' || s == 'pending' || s == 'sent';
    });
    if (readyToPay && r.proposals.length == 1) return _Bucket.negociando;
    if (readyToPay) return _Bucket.lista;
  }
  return _Bucket.interes;
}

/// # ClientDashboardRequests
///
/// Page de "Opportunities" del cliente. **Composicion pura** con DS:
///
/// - `EmptySpace` + page title "Opportunities" + subtitulo.
/// - Boton CTA "+" para crear nueva solicitud.
/// - `DsFilterChips<_Bucket?>` con bucket labels (Todas + 5 buckets).
/// - `DsSectionHeader` "My requests" + lista.
/// - `DsActionListCard` con folder icon-square + title + service + date
///   + trailing "N offers" en azul.
class ClientDashboardRequests extends ConsumerStatefulWidget {
  const ClientDashboardRequests({super.key});

  @override
  ConsumerState<ClientDashboardRequests> createState() =>
      _ClientDashboardRequestsState();
}

class _ClientDashboardRequestsState
    extends ConsumerState<ClientDashboardRequests> {
  bool _didInvalidate = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInvalidate) {
      _didInvalidate = true;
      Future.microtask(() => ref.invalidate(clientRequestsProvider));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final requestsAsync = ref.watch(clientRequestsProvider);
    final all = requestsAsync.valueOrNull ?? const <ServiceRequest>[];

    final tagged = all.map((r) => (req: r, bucket: _bucketFor(r))).toList();

    // Recent proposals across all requests — "Offers Received" section.
    final recentOffers = _recentOffers(all);

    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: RefreshIndicator(
        onRefresh: () async {
          ref.invalidate(clientRequestsProvider);
          try {
            await ref.read(clientRequestsProvider.future);
          } catch (_) {}
        },
        child: requestsAsync.isLoading && all.isEmpty
            ? _buildSkeleton(
                textColor: textColor,
                mutedColor: mutedColor,
              )
            : ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(
                  CkSpacing.sp5,
                  0,
                  CkSpacing.sp5,
                  100,
                ),
                children: [
                  const EmptySpace(),

                  // ── Page title + "+" CTA ────────────────────────────
                  _Header(
                    textColor: textColor,
                    mutedColor: mutedColor,
                    onCreate: () => _createOpportunity(context),
                  ),
                  const SizedBox(height: CkSpacing.sp6),

                  // ── Offers Received (preview de propuestas) ─────────
                  if (recentOffers.isNotEmpty) ...[
                    const DsSectionHeader(text: 'Offers Received'),
                    const SizedBox(height: CkSpacing.sp4),
                    ...recentOffers.take(2).map((off) => Padding(
                          padding: const EdgeInsets.only(bottom: CkSpacing.sp4),
                          child: DsActionListCard(
                            leading: DsActionLeadingAvatar(
                              imageUrl: off.businessImageUrl,
                              fallbackText: off.businessName,
                            ),
                            title: off.businessName,
                            subtitle: off.requestTitle,
                            footerIcon: HugeIcons.strokeRoundedReceiptDollar,
                            footerText: 'Pending offer',
                            trailing: const DsActionTrailingLabel('NEW'),
                            onTap: () => _openDetails(off.request),
                          ),
                        )),
                    const SizedBox(height: CkSpacing.sp5),
                  ],

                  // ── Section header ──────────────────────────────────
                  const DsSectionHeader(text: 'My requests'),
                  const SizedBox(height: CkSpacing.sp4),

                  // ── Empty state / list ──────────────────────────────
                  if (tagged.isEmpty)
                    Padding(
                      padding: const EdgeInsets.only(top: CkSpacing.sp7),
                      child: DsEmptyState.withIcon(
                        icon: HugeIcons.strokeRoundedTaskAdd02,
                        text: 'No requests found',
                        hint:
                            'Create your first request by tapping the + button above.',
                      ),
                    )
                  else
                    ...tagged.map((t) => Padding(
                          padding:
                              const EdgeInsets.only(bottom: CkSpacing.sp4),
                          child: DsActionListCard(
                            leading: DsActionLeadingIconSquare(
                              icon: HugeIcons.strokeRoundedFolder01,
                              iconColor: t.bucket.color,
                            ),
                            title: t.req.title.isNotEmpty
                                ? t.req.title
                                : 'Solicitud',
                            subtitle: _subtitleFor(t.req),
                            footerIcon: HugeIcons.strokeRoundedCalendar03,
                            footerText: _formatDate(t.req.createdAt),
                            // Total de ofertas recibidas. Si todavia no
                            // hay ninguna, mostramos "0 offers" en lugar
                            // del chevron — asi el usuario sabe a primera
                            // vista cuantas propuestas tiene.
                            trailing: DsActionTrailingLabel(
                              '${t.req.proposals.length} '
                              '${t.req.proposals.length == 1 ? 'offer' : 'offers'}',
                            ),
                            onTap: () => _openDetails(t.req),
                          ),
                        )),
                ],
              ),
      ),
    );
  }

  Widget _buildSkeleton({
    required Color textColor,
    required Color mutedColor,
  }) {
    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        CkSpacing.sp5,
        0,
        CkSpacing.sp5,
        100,
      ),
      children: [
        const EmptySpace(),
        _Header(
          textColor: textColor,
          mutedColor: mutedColor,
          onCreate: () => _createOpportunity(context),
        ),
        const SizedBox(height: CkSpacing.sp6),
        for (int i = 0; i < 4; i++) ...[
          const DsActionListCardSkeleton(),
          const SizedBox(height: CkSpacing.sp4),
        ],
      ],
    );
  }

  // Propuestas activas que recibimos en cualquiera de las solicitudes
  // del cliente. Las pintamos en la seccion "Offers Received" del top.
  List<_RecentOffer> _recentOffers(List<ServiceRequest> all) {
    final offers = <_RecentOffer>[];
    for (final r in all) {
      for (final p in r.proposals) {
        final status = p.status.toLowerCase();
        if (status != 'pending' && status != 'sent') continue;
        offers.add(_RecentOffer(
          request: r,
          businessName: p.businessName,
          businessImageUrl: p.businessImageUrl,
          requestTitle: r.title.isNotEmpty ? r.title : 'Solicitud',
        ));
      }
    }
    return offers;
  }

  // ── Actions ──────────────────────────────────────────────────────

  Future<void> _createOpportunity(BuildContext context) async {
    final created = await CreateRequestSheet.show(context);
    if (!context.mounted || created != true) return;
    final navHeight = AppLayoutMetrics.bottomNavOf(context);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: const Text('✓ Solicitud creada'),
        behavior: SnackBarBehavior.floating,
        backgroundColor: CkColors.success500,
        margin: EdgeInsets.fromLTRB(
          CkSpacing.sp5,
          0,
          CkSpacing.sp5,
          navHeight + CkSpacing.sp5,
        ),
      ),
    );
  }

  void _openDetails(ServiceRequest r) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ClientRequestDetailsPage(request: r),
      ),
    );
  }

  // ── Helpers ──────────────────────────────────────────────────────

  String _subtitleFor(ServiceRequest r) {
    if (r.serviceTitle.isNotEmpty) return r.serviceTitle;
    if (r.servicePriceRange.isNotEmpty) return r.servicePriceRange;
    return 'Service';
  }

  String _formatDate(DateTime d) {
    return DateFormat('MMM d, yyyy \'at\' h:mm a').format(d);
  }
}

// ── New opportunity round button ("+" azul). Mantiene el patron de fab
//    pero como widget inline al lado del titulo, como en el screenshot. ──

class _NewOpportunityFab extends StatelessWidget {
  final VoidCallback onTap;
  const _NewOpportunityFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: CkColors.info500,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: const SizedBox(
          width: 48,
          height: 48,
          child: Icon(
            HugeIcons.strokeRoundedAdd01,
            color: CkColors.neutral0,
            size: 22,
          ),
        ),
      ),
    );
  }
}

// ── Header — title + subtitle + "+" CTA en la misma fila ─────────────

class _Header extends StatelessWidget {
  final Color textColor;
  final Color mutedColor;
  final VoidCallback onCreate;

  const _Header({
    required this.textColor,
    required this.mutedColor,
    required this.onCreate,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                'Opportunities',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 26,
                  fontWeight: FontWeight.w800,
                  color: textColor,
                  height: 1.1,
                ),
              ),
              const SizedBox(height: CkSpacing.sp2),
              Text(
                'Check your requests to different businesses.',
                style: TextStyle(
                  fontFamily: 'GoogleSansFlex',
                  fontSize: 13,
                  color: mutedColor,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: CkSpacing.sp4),
        _NewOpportunityFab(onTap: onCreate),
      ],
    );
  }
}

// ── _RecentOffer — DTO de UI para la seccion "Offers Received" ─────

class _RecentOffer {
  final ServiceRequest request;
  final String businessName;
  final String? businessImageUrl;
  final String requestTitle;

  const _RecentOffer({
    required this.request,
    required this.businessName,
    required this.businessImageUrl,
    required this.requestTitle,
  });
}
