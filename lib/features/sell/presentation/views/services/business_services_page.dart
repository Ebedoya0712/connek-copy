import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/sheets/business_service_sheet.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/texts.dart';
import 'package:connek_frontend/core/ui/componentes/organismos/ds_tab_pills.dart';
import 'package:connek_frontend/core/theme/locale_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import '../sales/create_event_dialog.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Business Services Page — Servicios + Items + Events unificados
//
//   Header (title + subtitle)
//   Segmented tab: [Services N] [Items N] [Events N]
//   Toolbar: search · list/grid toggle · Add
//   Cards (estilo booking, sin colores locos)
// ─────────────────────────────────────────────────────────────────────────────

enum _Tab { services, items, events }
enum _View { list, grid }

class BusinessServicesWidget extends ConsumerStatefulWidget {
  const BusinessServicesWidget({super.key});

  @override
  ConsumerState<BusinessServicesWidget> createState() =>
      _BusinessServicesWidgetState();
}

class _BusinessServicesWidgetState
    extends ConsumerState<BusinessServicesWidget> {
  final _searchController = TextEditingController();
  String _searchQuery = '';
  bool _searchActive = false;
  _Tab _tab = _Tab.services;
  _View _view = _View.list;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.invalidate(businessProvider));
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final businessDataAsync = ref.watch(businessProvider);
    final t = ref.watch(translationProvider).value ?? {};

    return businessDataAsync.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (err, _) => Center(child: Text('Error: $err')),
      data: (data) {
        final all = data.services;
        final services = all
            .where((s) {
              final type = (s['type'] ?? '').toString().toLowerCase();
              return type != 'event' && type != 'item';
            })
            .toList();
        final items = all
            .where((s) => (s['type'] ?? '').toString().toLowerCase() == 'item')
            .toList();
        final eventsFromServices = all
            .where((s) => (s['type'] ?? '').toString().toLowerCase() == 'event')
            .toList();
        final events = data.events.isNotEmpty
            ? data.events
            : eventsFromServices;

        final current = switch (_tab) {
          _Tab.services => services,
          _Tab.items => items,
          _Tab.events => events,
        };
        final filtered = _searchQuery.isEmpty
            ? current
            : current
                .where((s) => (s['name'] ?? '')
                    .toString()
                    .toLowerCase()
                    .contains(_searchQuery.toLowerCase()))
                .toList();

        return Scaffold(
          backgroundColor: Colors.transparent,
          body: SafeArea(
            child: CustomScrollView(
              slivers: [
                const SliverToBoxAdapter(child: EmptySpace()),
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 0, 20, 0),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        HeaderText(t['business_services_title'] ?? 'Servicios'),
                        const SizedBox(height: 4),
                        Text(
                          t['business_services_subtitle'] ??
                              'Gestiona tus servicios, ítems y eventos.',
                          style: const TextStyle(
                            fontFamily: CkTypography.family,
                            fontSize: 13,
                            color: CkColors.neutral500,
                          ),
                        ),
                        const SizedBox(height: 20),

                        // ── Tabs estilo Reservas (DsTabPills) ─────────────
                        DsTabPills<_Tab>(
                          selected: _tab,
                          onChanged: (tab) => setState(() => _tab = tab),
                          options: [
                            DsTabPillOption(
                                value: _Tab.services, label: 'Servicios'),
                            DsTabPillOption(
                                value: _Tab.items, label: 'Items'),
                            DsTabPillOption(
                                value: _Tab.events, label: 'Eventos'),
                          ],
                        ),
                        const SizedBox(height: 14),

                        // ── Toolbar: search · view toggle · add ────────────
                        _Toolbar(
                          searchActive: _searchActive,
                          view: _view,
                          onToggleSearch: () => setState(() {
                            _searchActive = !_searchActive;
                            if (!_searchActive) {
                              _searchController.clear();
                              _searchQuery = '';
                            }
                          }),
                          onToggleView: () => setState(() =>
                              _view = _view == _View.list ? _View.grid : _View.list),
                          onAdd: () => _openAddSheet(context),
                        ),

                        if (_searchActive) ...[
                          const SizedBox(height: 12),
                          _SearchField(
                            controller: _searchController,
                            hint: t['search_services'] ?? 'Buscar...',
                            onChanged: (v) => setState(() => _searchQuery = v),
                          ),
                        ],

                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),

                // ── Lista / Grid ────────────────────────────────────────────
                if (filtered.isEmpty)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverToBoxAdapter(child: _EmptyState(tab: _tab)),
                  )
                else if (_view == _View.list)
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverList.separated(
                      itemCount: filtered.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (_, i) => _ItemCard(
                        item: filtered[i],
                        tab: _tab,
                        view: _view,
                        onTap: () => _openEditSheet(context, filtered[i]),
                      ),
                    ),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    sliver: SliverGrid.builder(
                      gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
                        maxCrossAxisExtent: 220,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: 0.78,
                      ),
                      itemCount: filtered.length,
                      itemBuilder: (_, i) => _ItemCard(
                        item: filtered[i],
                        tab: _tab,
                        view: _view,
                        onTap: () => _openEditSheet(context, filtered[i]),
                      ),
                    ),
                  ),

                const SliverToBoxAdapter(child: SizedBox(height: 140)),
              ],
            ),
          ),
        );
      },
    );
  }

  void _openAddSheet(BuildContext context) {
    switch (_tab) {
      case _Tab.services:
        _openServiceLikeSheet(context, 'service');
      case _Tab.items:
        _openServiceLikeSheet(context, 'item');
      case _Tab.events:
        showCreateEventSheet(context);
    }
  }

  void _openEditSheet(BuildContext context, Map<String, dynamic> item) {
    if (_tab == _Tab.events) return; // events use a different flow
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          child: BusinessServiceSheet(serviceToEdit: item),
        ),
      ),
    );
  }

  void _openServiceLikeSheet(BuildContext context, String type) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.88,
        child: BusinessServiceSheet(type: type),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tabs segmentados
// ─────────────────────────────────────────────────────────────────────────────


class _Toolbar extends StatelessWidget {
  final bool searchActive;
  final _View view;
  final VoidCallback onToggleSearch;
  final VoidCallback onToggleView;
  final VoidCallback onAdd;

  const _Toolbar({
    required this.searchActive,
    required this.view,
    required this.onToggleSearch,
    required this.onToggleView,
    required this.onAdd,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        _IconBtn(
          icon: searchActive
              ? HugeIcons.strokeRoundedCancel01
              : HugeIcons.strokeRoundedSearch01,
          onTap: onToggleSearch,
          active: searchActive,
        ),
        const SizedBox(width: 8),
        _IconBtn(
          icon: view == _View.list
              ? HugeIcons.strokeRoundedGridView
              : HugeIcons.strokeRoundedMenu01,
          onTap: onToggleView,
        ),
        const SizedBox(width: 8),
        _AddBtn(onTap: onAdd),
      ],
    );
  }
}

class _IconBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  final bool active;
  const _IconBtn({required this.icon, required this.onTap, this.active = false});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = active
        ? (isDark ? CkColors.neutral0 : CkColors.neutral900)
        : (isDark ? CkColors.white10 : CkColors.neutral100);
    final fg = active
        ? (isDark ? CkBnk.bnk1 : CkColors.neutral0)
        : (isDark ? CkColors.neutral0 : CkColors.neutral800);
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(CkRadius.rs5),
          border: Border.all(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.08)
                : CkColors.neutral200,
          ),
        ),
        child: Icon(icon, size: 18, color: fg),
      ),
    );
  }
}

class _AddBtn extends StatelessWidget {
  final VoidCallback onTap;
  const _AddBtn({required this.onTap});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final fg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 38,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(CkRadius.rs5),
        ),
        child: Row(
          children: [
            Icon(HugeIcons.strokeRoundedAdd01, size: 16, color: fg),
            const SizedBox(width: 6),
            Text(
              'Agregar',
              style: TextStyle(
                fontFamily: CkTypography.family,
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: fg,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Search Field — neutral, sin colores
// ─────────────────────────────────────────────────────────────────────────────

class _SearchField extends StatelessWidget {
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  const _SearchField({
    required this.controller,
    required this.hint,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return TextField(
      controller: controller,
      onChanged: onChanged,
      style: const TextStyle(
        fontFamily: CkTypography.family,
        fontSize: 14,
      ),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(
          fontFamily: CkTypography.family,
          fontSize: 14,
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.4) : CkColors.neutral500,
        ),
        prefixIcon: const Icon(HugeIcons.strokeRoundedSearch01, size: 18),
        prefixIconColor: isDark ? CkColors.neutral0.withValues(alpha: 0.4) : CkColors.neutral500,
        filled: true,
        fillColor: isDark ? CkColors.white10 : CkColors.neutral100,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CkRadius.rs5),
          borderSide: BorderSide.none,
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CkRadius.rs5),
          borderSide: BorderSide.none,
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(CkRadius.rs5),
          borderSide: BorderSide(
            color: isDark
                ? CkColors.neutral0.withValues(alpha: 0.2)
                : CkColors.neutral400,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Item Card — unificada para services, items, events (estilo bookings)
// ─────────────────────────────────────────────────────────────────────────────

class _ItemCard extends StatelessWidget {
  final Map<String, dynamic> item;
  final _Tab tab;
  final _View view;
  final VoidCallback onTap;

  const _ItemCard({
    required this.item,
    required this.tab,
    required this.view,
    required this.onTap,
  });

  String get _name => (item['name'] ?? item['title'] ?? '—').toString();
  String? get _image => item['image'] as String?;
  String? get _price {
    final raw = item['price'];
    if (raw == null) return null;
    final n = raw is num ? raw : num.tryParse(raw.toString());
    if (n == null) return raw.toString();
    return '\$${n.toStringAsFixed(n == n.toInt() ? 0 : 2)}';
  }
  String? get _duration {
    final raw = item['duration'] ?? item['duration_minutes'];
    if (raw == null) return null;
    return '${raw.toString()} min';
  }
  String? get _category =>
      (item['service_category'] ?? item['category'])?.toString();

  IconData get _typeIcon => switch (tab) {
        _Tab.services => HugeIcons.strokeRoundedBrain01,
        _Tab.items => HugeIcons.strokeRoundedPackage,
        _Tab.events => HugeIcons.strokeRoundedCalendar01,
      };

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral0;
    final borderCol = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral200;
    final titleCol = isDark ? CkColors.neutral0 : CkColors.neutral900;
    final mutedCol = isDark ? CkColors.white60 : CkColors.neutral500;

    final body = view == _View.list
        ? _listBody(isDark, titleCol, mutedCol)
        : _gridBody(isDark, titleCol, mutedCol);

    return GestureDetector(
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(CkRadius.rs6),
          border: Border.all(color: borderCol),
        ),
        clipBehavior: Clip.antiAlias,
        child: body,
      ),
    );
  }

  Widget _listBody(bool isDark, Color titleCol, Color mutedCol) {
    return Padding(
      padding: const EdgeInsets.all(12),
      child: Row(
        children: [
          _thumbnail(56, isDark),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        _name,
                        style: TextStyle(
                          fontFamily: CkTypography.family,
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: titleCol,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    if (_price != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        _price!,
                        style: TextStyle(
                          fontFamily: CkTypography.family,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: titleCol,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (_category != null) _Badge(label: _category!),
                    if (_duration != null)
                      _Badge(
                        label: _duration!,
                        icon: HugeIcons.strokeRoundedClock01,
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Icon(
            HugeIcons.strokeRoundedArrowRight01,
            size: 16,
            color: mutedCol,
          ),
        ],
      ),
    );
  }

  Widget _gridBody(bool isDark, Color titleCol, Color mutedCol) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        AspectRatio(
          aspectRatio: 16 / 11,
          child: _thumbnail(double.infinity, isDark),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 10, 10, 12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                _name,
                style: TextStyle(
                  fontFamily: CkTypography.family,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: titleCol,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 6),
              Row(
                children: [
                  if (_price != null)
                    Text(
                      _price!,
                      style: TextStyle(
                        fontFamily: CkTypography.family,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: titleCol,
                      ),
                    ),
                  const Spacer(),
                  if (_duration != null)
                    Text(
                      _duration!,
                      style: TextStyle(
                        fontFamily: CkTypography.family,
                        fontSize: 11,
                        color: mutedCol,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _thumbnail(double size, bool isDark) {
    final bg = isDark ? CkColors.white10 : CkColors.neutral100;
    final fallback = Icon(_typeIcon, size: 24, color: CkColors.neutral400);
    return Container(
      width: size,
      height: size == double.infinity ? null : size,
      color: bg,
      child: _image != null && _image!.isNotEmpty
          ? CachedNetworkImage(
              imageUrl: _image!,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Center(child: fallback),
              placeholder: (_, _) => Center(child: fallback),
            )
          : Center(child: fallback),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Badge — neutral, sin colores
// ─────────────────────────────────────────────────────────────────────────────

class _Badge extends StatelessWidget {
  final String label;
  final IconData? icon;
  const _Badge({required this.label, this.icon});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkColors.white10 : CkColors.neutral100;
    final fg = isDark ? CkColors.neutral0.withValues(alpha: 0.85) : CkColors.neutral700;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(CkRadius.rs2),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 11, color: fg),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: TextStyle(
              fontFamily: CkTypography.family,
              fontSize: 11,
              fontWeight: FontWeight.w500,
              color: fg,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyState extends StatelessWidget {
  final _Tab tab;
  const _EmptyState({required this.tab});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final (icon, msg) = switch (tab) {
      _Tab.services => (HugeIcons.strokeRoundedBrain01, 'Aún no tienes servicios. Toca Agregar.'),
      _Tab.items => (HugeIcons.strokeRoundedPackage, 'Aún no tienes ítems. Toca Agregar.'),
      _Tab.events => (HugeIcons.strokeRoundedCalendar01, 'Aún no tienes eventos. Toca Agregar.'),
    };
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
        borderRadius: BorderRadius.circular(CkRadius.rs6),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral200,
        ),
      ),
      child: Column(
        children: [
          Icon(icon, size: 28, color: CkColors.neutral400),
          const SizedBox(height: 10),
          Text(
            msg,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: CkTypography.family,
              fontSize: 13,
              color: isDark ? CkColors.neutral0.withValues(alpha: 0.6) : CkColors.neutral500,
            ),
          ),
        ],
      ),
    );
  }
}
