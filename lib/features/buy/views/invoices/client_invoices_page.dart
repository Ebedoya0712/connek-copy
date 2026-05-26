import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/buy/models/service_request_model.dart';
import 'package:connek_frontend/features/buy/providers/client_requests_provider.dart';

/// # ClientDashboardInvoices
///
/// Page de "Mis Facturas" en cliente. **Composicion pura**:
///
/// - `EmptySpace` + page title + subtitulo.
/// - `DsStatsBar` cuando hay facturas (Total / Aceptadas / Pendientes / Pagado).
/// - `DsFilterChips<String>` (All / Pending / Accepted / Declined).
/// - `DsActionListCard` (sin leading, con monto azul a la derecha).
/// - `DsEmptyState.withIcon` / `DsErrorState` para estados.
class ClientDashboardInvoices extends ConsumerStatefulWidget {
  const ClientDashboardInvoices({super.key});

  @override
  ConsumerState<ClientDashboardInvoices> createState() =>
      _ClientDashboardInvoicesState();
}

class _ClientDashboardInvoicesState
    extends ConsumerState<ClientDashboardInvoices> {
  String _filter = 'all';
  bool _didInvalidate = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_didInvalidate) {
      _didInvalidate = true;
      ref.invalidate(clientQuotesProvider);
    }
  }

  @override
  Widget build(BuildContext context) {
    final quotesAsync = ref.watch(clientQuotesProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final mutedColor =
        isDark ? CkColors.neutral0.withValues(alpha: 0.5) : CkColors.neutral500;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
          child: RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(clientQuotesProvider);
              try {
                await ref.read(clientQuotesProvider.future);
              } catch (_) {}
            },
            child: quotesAsync.when(
              loading: () => _buildSkeleton(textColor: textColor, mutedColor: mutedColor),
              error: (err, _) => ListView(
                physics: const AlwaysScrollableScrollPhysics(
                  parent: BouncingScrollPhysics(),
                ),
                padding: const EdgeInsets.all(CkSpacing.sp6),
                children: [
                  const SizedBox(height: CkSpacing.sp8),
                  DsErrorState(
                    text: 'Error al cargar',
                    detail: err.toString(),
                    onRetry: () => ref.invalidate(clientQuotesProvider),
                  ),
                ],
              ),
              data: (quotes) => _buildContent(
                context,
                quotes,
                textColor: textColor,
                mutedColor: mutedColor,
              ),
            ),
          ),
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
        CkSpacing.sp6,
        0,
        CkSpacing.sp6,
        100,
      ),
      children: [
        const EmptySpace(),
        Text(
          'Invoices',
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
          'Realiza y visualiza el pago de las facturas que te envian.',
          style: TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 13,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: CkSpacing.sp6),
        for (int i = 0; i < 4; i++) ...[
          const DsActionListCardSkeleton(withLeading: false),
          const SizedBox(height: CkSpacing.sp4),
        ],
      ],
    );
  }

  Widget _buildContent(
    BuildContext context,
    List<Quote> quotes, {
    required Color textColor,
    required Color mutedColor,
  }) {
    final filtered = quotes.where((q) {
      if (_filter == 'all') return true;
      return q.status.toLowerCase() == _filter;
    }).toList();

    return ListView(
      physics: const AlwaysScrollableScrollPhysics(
        parent: BouncingScrollPhysics(),
      ),
      padding: const EdgeInsets.fromLTRB(
        CkSpacing.sp6,
        0,
        CkSpacing.sp6,
        100,
      ),
      children: [
        const EmptySpace(),

        // ── Page title ────────────────────────────────────────────
        Text(
          'Invoices',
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
          'Realiza y visualiza el pago de las facturas que te envian.',
          style: TextStyle(
            fontFamily: 'GoogleSansFlex',
            fontSize: 13,
            color: mutedColor,
          ),
        ),
        const SizedBox(height: CkSpacing.sp5),

        // ── Stats bar (solo cuando hay facturas) ───────────────────
        if (quotes.isNotEmpty) ...[
          _statsBar(quotes),
          const SizedBox(height: CkSpacing.sp5),
        ],

        // ── Filter pills ──────────────────────────────────────────
        DsFilterChips<String>(
          selected: _filter,
          onChanged: (v) => setState(() => _filter = v),
          horizontalPadding: 0,
          options: const [
            DsFilterOption(value: 'all', label: 'All'),
            DsFilterOption(value: 'accepted', label: 'Completed'),
            DsFilterOption(value: 'declined', label: 'Cancelled'),
            DsFilterOption(value: 'pending', label: 'Pending'),
          ],
        ),
        const SizedBox(height: CkSpacing.sp5),

        // ── List o empty ──────────────────────────────────────────
        if (filtered.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: CkSpacing.sp9),
            child: DsEmptyState.withIcon(
              icon: HugeIcons.strokeRoundedReceiptDollar,
              text: _filter == 'all'
                  ? 'Aún no tienes facturas'
                  : 'No hay facturas con este filtro',
              hint: 'Aquí aparecerán las propuestas que te envíen los negocios.',
            ),
          )
        else
          ...filtered.map((q) => Padding(
                padding: const EdgeInsets.only(bottom: CkSpacing.sp4),
                child: DsActionListCard(
                  title: 'INV-${q.id.toString().padLeft(6, '0')}',
                  subtitle: q.businessName,
                  footerIcon: HugeIcons.strokeRoundedCalendar03,
                  footerText: q.expiring != null
                      ? DateFormat('MMM d, yyyy \'at\' h:mm a')
                          .format(q.expiring!)
                      : '',
                  trailing: DsActionTrailingAmount(
                    NumberFormat.currency(
                      symbol: '\$ ',
                      decimalDigits: 2,
                    ).format(q.amount),
                  ),
                  onTap: () => context.push('/client/invoices/pdf/${q.id}'),
                ),
              )),
      ],
    );
  }

  /// Stats bar: Total / Accepted / Pending / Paid.
  Widget _statsBar(List<Quote> quotes) {
    final accepted =
        quotes.where((q) => q.status.toLowerCase() == 'accepted').length;
    final pending = quotes.where((q) {
      final s = q.status.toLowerCase();
      return s == 'pending' || s == 'sent';
    }).length;
    final totalAmount = quotes
        .where((q) => q.status.toLowerCase() == 'accepted')
        .fold<double>(0, (s, q) => s + q.amount);
    final fmt = NumberFormat.currency(symbol: 'RD\$', decimalDigits: 0);
    return DsStatsBar(
      items: [
        DsStatItem(value: '${quotes.length}', label: 'Total'),
        DsStatItem(value: '$accepted', label: 'Accepted'),
        DsStatItem(value: '$pending', label: 'Pending'),
        DsStatItem(value: fmt.format(totalAmount), label: 'Paid'),
      ],
    );
  }
}
