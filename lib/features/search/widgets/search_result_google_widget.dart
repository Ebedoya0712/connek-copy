import 'dart:math';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:geolocator/geolocator.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart' as latlng;
import 'dart:convert';
import 'package:visibility_detector/visibility_detector.dart';
import 'destacados_feed_widget.dart';
import 'google_result_card.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/quick_booking_sheet.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/client_service_details_sheet.dart';
import 'search_bar_widget.dart';
import 'search_result_business_tile_square.dart';
import 'search_result_google_card.dart';
import 'search_result_service_card.dart';
import 'search_result_service_card_compact.dart';
import 'smart_connek_dialog.dart';
import 'package:connek_frontend/features/search/models/business_model.dart';
import '../../../core/constants/business_categories.dart';
import '../../../core/theme/locale_provider.dart';
import '../../../core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/ui.dart';
import '../providers/search_provider.dart';
import '../providers/job_search_provider.dart';
import '../providers/view_mode_provider.dart';
import 'search_result_job_card.dart';
import 'view_mode_toggle.dart';
import '../models/job_request_search_item.dart';
import '../models/service_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// Local state provider for the selected tab
// Local Notifier for the selected tab
class SelectedTabNotifier extends Notifier<String> {
  @override
  String build() => 'Connektar';

  void select(String tab) {
    state = tab;
  }
}

final selectedTabProvider = NotifierProvider<SelectedTabNotifier, String>(
  SelectedTabNotifier.new,
);

class SearchResultGoogleWidget extends ConsumerStatefulWidget {
  final bool autofocus;
  final VoidCallback? onClose; // Added callback
  final String? initialPrompt;

  const SearchResultGoogleWidget({
    super.key,
    this.autofocus = false,
    this.onClose,
    this.initialPrompt,
  });

  @override
  @override
  ConsumerState<SearchResultGoogleWidget> createState() =>
      _SearchResultGoogleWidgetState();
}

class _SearchResultGoogleWidgetState
    extends ConsumerState<SearchResultGoogleWidget>
    with SingleTickerProviderStateMixin {
  void _toggleNearest(bool enable) async {
    if (!mounted) return;
    if (!enable) {
      setState(() {
        _nearestEnabled = false;
        _userPosition = null;
        _locationError = null;
      });
      return;
    }

    setState(() {
      _nearestEnabled = true;
      _locationError = null;
    });

    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        setState(() {
          _locationError = 'Ubicación desactivada en el dispositivo.';
        });
        return;
      }

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        setState(() {
          _locationError = 'Permiso de ubicación denegado.';
        });
        return;
      }
      if (permission == LocationPermission.deniedForever) {
        setState(() {
          _locationError =
              'Permiso de ubicación bloqueado. Actívalo en configuración.';
        });
        return;
      }

      // ignore: deprecated_member_use
      final pos = await Geolocator.getCurrentPosition(
        desiredAccuracy: LocationAccuracy.high,
      );
      if (!mounted) return;
      setState(() {
        _userPosition = pos;
        _locationError = null;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _locationError = 'No se pudo obtener ubicación: $e';
      });
    }
  }

  late ScrollController _scrollController;
  late AnimationController _metaEffectController;
  double _scrollOpacity = 0.0;

  bool _nearestEnabled = false;
  Position? _userPosition;
  String? _locationError;

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onScroll);
    _metaEffectController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    final prompt = widget.initialPrompt?.trim() ?? '';
    if (prompt.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ref.read(searchProvider.notifier).onQueryChanged(prompt);
        ref.read(searchProvider.notifier).submitQuery(prompt);
      });
    }
  }

  void _onScroll() {
    final offset = _scrollController.offset;
    // Fade in over 100 pixels
    final newOpacity = (offset / 100).clamp(0.0, 1.0);
    if (newOpacity != _scrollOpacity) {
      setState(() {
        _scrollOpacity = newOpacity;
      });
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    _metaEffectController.dispose();
    super.dispose();
  }

  Future<void> _openSmartConnek(BuildContext context) async {
    await SmartConnekDialog.show(
      context,
      onQuery: (result) {
        if (!mounted) return;
        final query = result.query.trim();
        if (query.isEmpty) return;
        // Run the search live while the assistant stays open. The user can
        // keep refining via voice and watch the results update behind the
        // overlay.
        ref.read(searchProvider.notifier).onQueryChanged(query);
        ref.read(searchProvider.notifier).submitQuery(query);
        if (result.parsed?.categoryId != null) {
          ref.read(selectedTabProvider.notifier).select('Connektar');
        }
      },
    );
  }

  static double _degToRad(double deg) => deg * 3.141592653589793 / 180.0;

  static double _haversineKm({
    required double lat1,
    required double lon1,
    required double lat2,
    required double lon2,
  }) {
    const r = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a =
        (sin(dLat / 2) * sin(dLat / 2)) +
        cos(_degToRad(lat1)) *
            cos(_degToRad(lat2)) *
            (sin(dLon / 2) * sin(dLon / 2));
    final c = 2 * atan2(sqrt(a), sqrt(1 - a));
    return r * c;
  }

  double? _distanceToBusinessKm(Business b) {
    if (_userPosition == null || b.latitude == null || b.longitude == null) {
      return null;
    }
    return _haversineKm(
      lat1: _userPosition!.latitude,
      lon1: _userPosition!.longitude,
      lat2: b.latitude!,
      lon2: b.longitude!,
    );
  }

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final searchState = ref.watch(searchProvider);
    final selectedTab = ref.watch(selectedTabProvider);
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final textColor = theme.textTheme.bodyLarge?.color ?? scheme.onSurface;
    final subTitleColor =
        theme.textTheme.bodyMedium?.color ?? scheme.onSurface.withAlpha(180);
    final cardBgColor = isDark ? scheme.surface : CkColors.neutral0;

    final hasQuery = searchState.query.trim().isNotEmpty;
    final isJobsTab = selectedTab == 'Trabajos';
    final shouldShowResults = hasQuery || isJobsTab;

    final jobsAsync = isJobsTab
        ? ref.watch(
            jobSearchProvider(
              JobSearchParams(
                query: searchState.query,
                category: searchState.category,
              ),
            ),
          )
        : const AsyncValue.data(<JobRequestSearchItem>[]);

    const serviceResultCategory = 'Service Result';
    final List<Business> googleResults = searchState.results
        .where((b) => b.id < 0)
        .toList();
    final List<Business> localResults = searchState.results
        .where((b) => b.id > 0)
        .toList();
    final List<Business> businessResults = localResults
        .where((b) => (b.category ?? '') != serviceResultCategory)
        .toList();

    // Connektar muestra businesses (en grid) + servicios (en cards) juntos.
    final isConnektarTab = selectedTab == 'Connektar';
    final similarBusinesses = ((selectedTab == 'Servicios' || isConnektarTab) &&
            hasQuery)
        ? _pickSimilarBusinesses(
            query: searchState.query,
            candidates: businessResults,
            limit: 12,
          )
        : const <Business>[];

    List<Business> filteredResults = switch (selectedTab) {
      'Google' => googleResults,
      'Servicios' =>
        localResults
            .where(
              (b) =>
                  b.services.isNotEmpty ||
                  (b.category ?? '') == serviceResultCategory,
            )
            .toList(),
      'Empresas' => businessResults,
      'Connektar' =>
        // Para extraer servicios usamos los businesses con servicios.
        localResults
            .where(
              (b) =>
                  b.services.isNotEmpty ||
                  (b.category ?? '') == serviceResultCategory,
            )
            .toList(),
      'Trabajos' => const <Business>[],
      _ => localResults,
    };

    if (_nearestEnabled &&
        _userPosition != null &&
        filteredResults.isNotEmpty) {
      final copy = [...filteredResults];
      copy.sort((a, b) {
        final da = _distanceToBusinessKm(a);
        final db = _distanceToBusinessKm(b);
        if (da == null && db == null) return 0;
        if (da == null) return 1;
        if (db == null) return -1;
        return da.compareTo(db);
      });
      filteredResults = copy;
    }

    final List<ServiceSearchItem> serviceItems =
        (selectedTab == 'Servicios' || isConnektarTab)
            ? filteredResults
                .where((b) => b.services.isNotEmpty)
                .map(
                  (b) => ServiceSearchItem.fromBusinessAndService(
                    business: b,
                    service: b.services.first,
                  ),
                )
                .toList()
            : const <ServiceSearchItem>[];

    return SafeArea(
      // Transparent background — let the underlying screen show through.
      child: Stack(
        children: [
          Column(
          children: [
            // ── Header: back button + search bar (tabs live as icons in
            //    the search bar's suffix so the tab strip is gone). ────────
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 10, 8, 12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Back button — sits in a soft grey circle so it reads
                  // clearly even over the now-transparent search bar.
                  GestureDetector(
                    onTap: () {
                      if (widget.onClose != null) {
                        widget.onClose!();
                      } else if (GoRouter.of(context).canPop()) {
                        context.pop();
                      } else {
                        FocusManager.instance.primaryFocus?.unfocus();
                        ref.read(searchProvider.notifier).onQueryChanged('');
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 38,
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDark
                            ? CkColors.white10
                            : CkColors.neutral1000.withValues(alpha: 0.06),
                      ),
                      child: Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        size: 18,
                        color: textColor,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: SearchBarWidget(
                      autofocus: widget.autofocus,
                      hintText:
                          t['search_placeholder'] ??
                          'Search for a service or business',
                      initialValue: searchState.query,
                      onChanged: (val) =>
                          ref.read(searchProvider.notifier).onQueryChanged(val),
                      onSubmitted: (val) =>
                          ref.read(searchProvider.notifier).submitQuery(val),
                      // Tabs as compact icon buttons inside the search bar.
                      // The mic / Smart Connek entry moves to the back of
                      // the suffix row so the three tabs stay grouped.
                      suffix: _InlineTabIcons(
                        selectedTab: selectedTab,
                        isDark: isDark,
                        onSelect: (tab) => ref
                            .read(selectedTabProvider.notifier)
                            .select(tab),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Body ─────────────────────────────────────────────────────
            Expanded(
              child: shouldShowResults
                  ? _buildResultsBody(
                      t: t,
                      textColor: textColor,
                      subTitleColor: subTitleColor,
                      cardBgColor: cardBgColor,
                      isDark: isDark,
                      searchState: searchState,
                      selectedTab: selectedTab,
                      isJobsTab: isJobsTab,
                      hasQuery: hasQuery,
                      jobsAsync: jobsAsync,
                      filteredResults: filteredResults,
                      serviceItems: serviceItems,
                      similarBusinesses: similarBusinesses,
                    )
                  : DestacadosFeedWidget(
                      isDark: isDark,
                      textColor: textColor,
                      subTitleColor: subTitleColor,
                      selectedTab: selectedTab,
                      scrollController: _scrollController,
                    ),
            ),
          ],
        ),
          // ── Floating Smart Connek mic (bottom-right corner) ───────────
          Positioned(
            right: 18,
            bottom: 84, // Higher up to avoid collision with scroll-to-top button
            child: _SmartConnekFab(
              onTap: () => _openSmartConnek(context),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResultsBody({
    required Map<String, dynamic> t,
    required Color textColor,
    required Color subTitleColor,
    required Color cardBgColor,
    required bool isDark,
    required SearchState searchState,
    required String selectedTab,
    required bool isJobsTab,
    required bool hasQuery,
    required AsyncValue<List<JobRequestSearchItem>> jobsAsync,
    required List<Business> filteredResults,
    required List<ServiceSearchItem> serviceItems,
    required List<Business> similarBusinesses,
  }) {
    final isConnektarTab = selectedTab == 'Connektar';
    // Padding por defecto para los hijos que NO van edge-to-edge.
    const sidePad = EdgeInsets.symmetric(horizontal: 16);
    return SingleChildScrollView(
      controller: _scrollController,
      padding: const EdgeInsets.only(bottom: 40),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: AppBreakpoints.ultraWide),
          child: Padding(
            // Solo padding vertical aquí; el horizontal se aplica por hijo
            // para que el feed estilo Instagram pueda ir edge-to-edge.
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (isJobsTab)
                  Padding(
                    padding: sidePad,
                    child: jobsAsync.when(
                    data: (jobs) {
                      final marketplaceJobs = jobs
                          .where((j) => !j.isDirect)
                          .toList();
                      if (marketplaceJobs.isEmpty) {
                        return Center(
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                HugeIcons.strokeRoundedBriefcase01,
                                size: 64,
                                color: CkColors.neutral500.withAlpha(100),
                              ),
                              const SizedBox(height: 16),
                              Text(
                                'No se encontraron trabajos',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: textColor.withAlpha(150),
                                  fontSize: 16,
                                ),
                              ),
                            ],
                          ),
                        );
                      }
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            hasQuery
                                ? '${marketplaceJobs.length} trabajos para: ${searchState.query}'
                                : '${marketplaceJobs.length} trabajos disponibles',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: textColor,
                              fontSize: 14,
                              fontWeight: FontWeight.normal,
                            ),
                          ),
                          const SizedBox(height: 20),
                          ListView.separated(
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            itemCount: marketplaceJobs.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 16),
                            itemBuilder: (context, index) =>
                                SearchResultJobCard(
                                  job: marketplaceJobs[index],
                                ),
                          ),
                        ],
                      );
                    },
                    loading: () => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20.0),
                        child: CircularProgressIndicator(
                          color: isDark
                              ? CkColors.neutral0
                              : Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                    error: (e, s) => Center(
                      child: Text(
                        'Error: $e',
                        style: const TextStyle(color: CkColors.error500),
                      ),
                    ),
                    ),
                  )
                else if (searchState.isLoading)
                  Padding(
                    padding: sidePad,
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.all(20.0),
                        child: CircularProgressIndicator(
                          color: isDark
                              ? CkColors.neutral0
                              : Theme.of(context).primaryColor,
                        ),
                      ),
                    ),
                  )
                else if (searchState.error != null)
                  Padding(
                    padding: sidePad,
                    child: Center(
                      child: Text(
                        'Error: ${searchState.error}',
                        style: const TextStyle(color: CkColors.error500),
                      ),
                    ),
                  )
                else if (searchState.results.isEmpty && hasQuery)
                  Padding(
                    padding: sidePad,
                    child: Center(
                      child: Column(
                        children: [
                          Icon(
                            HugeIcons.strokeRoundedSearch01,
                            size: 50,
                            color: subTitleColor,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            t['no_results_found'] ??
                                'No se encontraron resultados',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: textColor,
                              fontSize: 16,
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else if (
                  isConnektarTab
                      ? (serviceItems.isNotEmpty ||
                          similarBusinesses.isNotEmpty)
                      : selectedTab == 'Servicios'
                          ? serviceItems.isNotEmpty
                          : filteredResults.isNotEmpty)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Padding(
                        padding: sidePad,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              () {
                                final n = isConnektarTab
                                    ? (serviceItems.length +
                                        similarBusinesses.length)
                                    : (selectedTab == 'Servicios'
                                        ? serviceItems.length
                                        : filteredResults.length);
                                return '$n resultados para: ${searchState.query}';
                              }(),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: textColor,
                                fontSize: 14,
                                fontWeight: FontWeight.normal,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 10,
                              runSpacing: 10,
                              children: [
                                FilterChip(
                                  selected: _nearestEnabled,
                                  label: Text(
                                    t['search_nearest'] ?? 'M\u00e1s cerca',
                                  ),
                                  onSelected: (v) => _toggleNearest(v),
                                ),
                              ],
                            ),
                            if (_nearestEnabled)
                              Padding(
                                padding: const EdgeInsets.only(top: 12),
                                child: _buildNearestMap(
                                  context: context,
                                  isDark: isDark,
                                  cardBgColor: cardBgColor,
                                  textColor: textColor,
                                  subTitleColor: subTitleColor,
                                  businesses: filteredResults,
                                ),
                              ),
                            const SizedBox(height: 20),
                          ],
                        ),
                      ),
                      if (selectedTab == 'Servicios' || isConnektarTab) ...[
                        if (serviceItems.isNotEmpty ||
                            similarBusinesses.isNotEmpty) ...[
                          Padding(
                            padding: sidePad,
                            child: _SectionHeaderWithToggle(
                              title:
                                  t['search_section_services'] ?? 'Servicios',
                              textColor: textColor,
                              ctx: ViewModeContext.services,
                            ),
                          ),
                          const SizedBox(height: 10),
                          // Grid edge-to-edge (sin padding lateral) \u2014 id\u00e9ntico
                          // al Explore de Instagram.
                          _InstagramFeedView(
                            serviceItems: serviceItems,
                            businesses: similarBusinesses,
                            buildListServiceCard: (s) =>
                                SearchResultServiceCard(service: s),
                            buildListBusinessCard: (b) =>
                                _buildCompactBusinessTile(
                              context: context,
                              business: b,
                            ),
                          ),
                        ],
                      ] else if (selectedTab == 'Google') ...[
                        // Google tab → vertical list of Knowledge Panel
                        // cards. Edge-to-edge so the cards can use their
                        // own internal padding without double indentation.
                        for (final b in filteredResults)
                          _FeedEntryAnimation(
                            detectorKey: 'gres-${b.id}',
                            child: GoogleResultCard(business: b),
                          ),
                      ] else
                        Padding(
                          padding: sidePad,
                          child: _BusinessesView(
                            businesses: filteredResults,
                            buildCompactTile: (b) =>
                                _buildCompactBusinessTile(
                              context: context,
                              business: b,
                            ),
                          ),
                        ),
                    ],
                  )
                else
                  Padding(
                    padding: sidePad,
                    child: Center(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const SizedBox(height: 40),
                          Icon(
                            selectedTab == 'Trabajos'
                                ? HugeIcons.strokeRoundedBriefcase01
                                : HugeIcons.strokeRoundedSearch01,
                            size: 64,
                            color: subTitleColor.withAlpha(120),
                          ),
                          const SizedBox(height: 16),
                          Text(
                            'No hay resultados en "${selectedTab}" para "${searchState.query}"',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: textColor,
                              fontSize: 16,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Intenta con otra palabra clave o revisa las demás pestañas.',
                            textAlign: TextAlign.center,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: subTitleColor,
                              fontSize: 14,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildFiltersRow({
    required SearchState searchState,
    required bool isDark,
  }) {
    final notifier = ref.read(searchProvider.notifier);

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final borderColor = scheme.outline.withAlpha(isDark ? 60 : 45);
    final focusedBorderColor = scheme.primary.withAlpha(isDark ? 180 : 170);

    final categoryValue = (searchState.category ?? '').trim();
    final minRatingValue = searchState.minRating ?? 0.0;
    final categories = BusinessCategories.all;

    InputDecoration decoration({required String label}) {
      return InputDecoration(
        labelText: label,
        isDense: true,
        filled: true,
        fillColor: scheme.surface,
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: focusedBorderColor, width: 2),
        ),
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 12,
          vertical: 10,
        ),
      );
    }

    return Row(
      children: [
        Expanded(
          child: DropdownButtonFormField<String>(
            initialValue: categoryValue,
            isExpanded: true,
            style: theme.textTheme.bodyMedium,
            decoration: decoration(label: 'Categoría'),
            items: [
              const DropdownMenuItem<String>(value: '', child: Text('Todas')),
              ...categories.map(
                (c) => DropdownMenuItem<String>(
                  value: c.id,
                  child: Text('${c.icon} ${c.name}'),
                ),
              ),
            ],
            onChanged: (val) {
              final v = (val ?? '').trim();
              notifier.setCategory(v.isEmpty ? null : v);
            },
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: DropdownButtonFormField<double>(
            initialValue: minRatingValue,
            isExpanded: true,
            style: theme.textTheme.bodyMedium,
            decoration: decoration(label: 'Rating'),
            items: const [
              DropdownMenuItem<double>(value: 0.0, child: Text('Cualquiera')),
              DropdownMenuItem<double>(value: 3.0, child: Text('3.0+')),
              DropdownMenuItem<double>(value: 4.0, child: Text('4.0+')),
              DropdownMenuItem<double>(value: 4.5, child: Text('4.5+')),
            ],
            onChanged: (val) {
              final v = val ?? 0.0;
              notifier.setMinRating(v <= 0 ? null : v);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildNearestMap({
    required BuildContext context,
    required bool isDark,
    required Color cardBgColor,
    required Color textColor,
    required Color subTitleColor,
    required List<Business> businesses,
  }) {
    final pos = _userPosition;
    final hasUser = pos != null;
    final coordsBusinesses = businesses
        .where((b) => b.addresses.isNotEmpty)
        .where(
          (b) => b.addresses.first.lat != null && b.addresses.first.lng != null,
        )
        .toList();

    final mapCenter = hasUser
        ? latlng.LatLng(pos.latitude, pos.longitude)
        : (coordsBusinesses.isNotEmpty
              ? latlng.LatLng(
                  coordsBusinesses.first.addresses.first.lat!,
                  coordsBusinesses.first.addresses.first.lng!,
                )
              : const latlng.LatLng(0, 0));

    final markers = <Marker>[];
    if (hasUser) {
      markers.add(
        Marker(
          point: latlng.LatLng(pos.latitude, pos.longitude),
          width: 34,
          height: 34,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Theme.of(context).colorScheme.primary,
            ),
            child: const Icon(
              HugeIcons.strokeRoundedLocation01,
              color: CkColors.neutral0,
              size: 20,
            ),
          ),
        ),
      );
    }

    for (final b in coordsBusinesses) {
      final a = b.addresses.first;
      markers.add(
        Marker(
          point: latlng.LatLng(a.lat!, a.lng!),
          width: 36,
          height: 36,
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: isDark
                  ? CkColors.neutral0.withAlpha(230)
                  : CkColors.neutral1000.withAlpha(230),
            ),
            child: Icon(
              HugeIcons.strokeRoundedLocation01,
              color: isDark ? CkColors.neutral1000 : CkColors.neutral0,
              size: 20,
            ),
          ),
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: cardBgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withAlpha(26) : CkColors.neutral200,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 220,
        child: Stack(
          children: [
            FlutterMap(
              options: MapOptions(
                initialCenter: mapCenter,
                initialZoom: hasUser ? 12 : 11,
                interactionOptions: const InteractionOptions(
                  flags: InteractiveFlag.drag | InteractiveFlag.pinchZoom,
                ),
              ),
              children: [
                TileLayer(
                  urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                  userAgentPackageName: 'connek_frontend',
                ),
                if (markers.isNotEmpty) MarkerLayer(markers: markers),
              ],
            ),

            if (_locationError != null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkColors.neutral1000.withAlpha(180)
                        : CkColors.neutral0.withAlpha(230),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? CkColors.neutral0.withAlpha(26)
                          : CkColors.neutral200,
                    ),
                  ),
                  child: Text(
                    _locationError!,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor, fontSize: 12),
                  ),
                ),
              )
            else if (_nearestEnabled && pos == null)
              Positioned(
                left: 12,
                right: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: isDark
                        ? CkColors.neutral1000.withAlpha(180)
                        : CkColors.neutral0.withAlpha(230),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: isDark
                          ? CkColors.neutral0.withAlpha(26)
                          : CkColors.neutral200,
                    ),
                  ),
                  child: Text(
                    'Activa la ubicación para ordenar por cercanía.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: subTitleColor,
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _buildSuggestedBusinesses({
    required bool isDark,
    required String selectedTab,
  }) {
    String cleanSuggestedText(String raw) {
      var text = raw.trim();
      text = text.replaceAll(RegExp(r'(?i)eliminar\s*0%'), '').trim();
      return text.isEmpty ? 'Negocio' : text;
    }

    // Determine title based on tab
    String title = 'Negocios Sugeridos';
    if (selectedTab == 'Servicios') title = 'Servicios Populares';
    if (selectedTab == 'Empresas') title = 'Empresas Destacadas';

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontWeight: FontWeight.bold,
            fontSize: 14,
            color: isDark ? CkColors.white70 : CkColors.black87,
          ),
        ),
        const SizedBox(height: 12),
        SizedBox(
          height: 140, // Height for cards
          child: FutureBuilder<List<Map<String, dynamic>>>(
            future: Supabase.instance.client
                .from('business')
                .select(
                  'id, name, profile_image, services:service(name, price)',
                ) // Added price for services
                .limit(10),
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return Center(
                  child: SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                );
              }
              if (snapshot.data == null || (snapshot.data as List).isEmpty) {
                return const SizedBox.shrink();
              }

              // Real Data Adapter
              final List<Map<String, dynamic>> businesses =
                  List<Map<String, dynamic>>.from(snapshot.data as List);
              for (var b in businesses) {
                b['is_service'] = false;
              }

              return ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: EdgeInsets.zero,
                itemCount: businesses.length,
                separatorBuilder: (_, _) => const SizedBox(width: 16),
                itemBuilder: (context, index) {
                  final b = businesses[index];
                  final safeName = cleanSuggestedText(
                    (b['name'] ?? '').toString(),
                  );
                  String? imageUrl;
                  final rawProfileImage = b['profile_image']?.toString();
                  if (rawProfileImage != null && rawProfileImage.isNotEmpty) {
                    final trimmed = rawProfileImage.trim();
                    if (trimmed.startsWith('http://') ||
                        trimmed.startsWith('https://')) {
                      imageUrl = trimmed;
                    } else if (!trimmed.startsWith('assets/')) {
                      var storagePath = trimmed;
                      while (storagePath.startsWith('/')) {
                        storagePath = storagePath.substring(1);
                      }

                      final idRaw = b['id'];
                      final id = idRaw is int
                          ? idRaw
                          : int.tryParse(idRaw?.toString() ?? '') ?? -1;

                      if (!storagePath.contains('/') && id > 0) {
                        storagePath = '$id/$storagePath';
                      }

                      imageUrl = Supabase.instance.client.storage
                          .from('business')
                          .getPublicUrl(storagePath);
                    }
                  }

                  // Category & IsService logic
                  final isService = b['is_service'] == true;
                  String categoryText = 'Servicios';
                  if (isService) {
                    categoryText = b['category'] ?? 'General';
                  } else {
                    // Business logic
                    final services = b['services'] as List?;
                    if (services != null && services.isNotEmpty) {
                      categoryText = (services[0] is Map
                          ? (services[0]['name'] as String? ?? 'Servicios')
                          : 'Servicios');
                    }
                  }

                  // Generate gradients based on index for variety
                  final gradients = [
                    const [CkColors.primary900, Color(0xFF1BFFFF)], // Blue/Cyan
                    const [Color(0xFFD4145A), CkColors.warning400], // Red/Orange
                    const [
                      CkColors.success600,
                      CkColors.warning400,
                    ], // Green/Yellow
                    const [CkColors.secondary900, Color(0xFFED1E79)], // Purple/Pink
                    const [
                      CkColors.info900,
                      Color(0xFF26D0CE),
                    ], // Dark Blue/Teal
                  ];
                  final gradient = gradients[index % gradients.length];

                  return GestureDetector(
                    onTap: () => context.push('/public/business/${b['id']}'),
                    // Business Card Container
                    child: Container(
                      width: 240,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        // Use image as background if available, else gradient
                        image: imageUrl != null
                            ? DecorationImage(
                                image: CachedNetworkImageProvider(imageUrl),
                                fit: BoxFit.cover,
                                colorFilter: ColorFilter.mode(
                                  CkColors.neutral1000.withValues(
                                    alpha: 0.4,
                                  ), // Darken image
                                  BlendMode.darken,
                                ),
                              )
                            : null,
                        gradient: imageUrl == null
                            ? LinearGradient(
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                                colors: gradient,
                              )
                            : null,
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.neutral1000.withValues(alpha: 0.2),
                            blurRadius: 8,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          // Content Overlay
                          Padding(
                            padding: const EdgeInsets.all(16),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Top Right Badge (Category / Price)
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: CkColors.neutral0.withValues(
                                          alpha: 0.2,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: CkColors.neutral0.withValues(
                                            alpha: 0.3,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        categoryText,
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 10,
                                          color: CkColors.neutral0,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                    if (isService)
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 8,
                                          vertical: 4,
                                        ),
                                        decoration: BoxDecoration(
                                          color: CkColors.success500.withValues(
                                            alpha: 0.8,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            8,
                                          ),
                                        ),
                                        child: Text(
                                          '\$${b['price']}',
                                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                            fontSize: 12,
                                            color: CkColors.neutral0,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      )
                                    else if (imageUrl != null)
                                      Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Icon(
                                            HugeIcons
                                                .strokeRoundedCheckmarkBadge01,
                                            color: CkColors.info400,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 4),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: CkColors.neutral0.withValues(
                                                alpha: 0.2,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                              border: Border.all(
                                                color: CkColors.neutral0.withValues(
                                                  alpha: 0.3,
                                                ),
                                              ),
                                            ),
                                            child: Text(
                                              'Revisado',
                                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                fontSize: 10,
                                                color: CkColors.neutral0,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                  ],
                                ),
                                const Spacer(),

                                // Business Name
                                Text(
                                  safeName,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 18,
                                    fontWeight: FontWeight.bold,
                                    color: CkColors.neutral0,
                                    shadows: [
                                      Shadow(
                                        color: CkColors.black45,
                                        blurRadius: 4,
                                        offset: Offset(0, 2),
                                      ),
                                    ],
                                  ),
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 4),
                                // Rating
                                Row(
                                  children: [
                                    Icon(
                                      HugeIcons.strokeRoundedStar,
                                      color: CkColors.warning500,
                                      size: 16,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '5.0 (24)',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 12,
                                        color: CkColors.neutral0.withValues(
                                          alpha: 0.9,
                                        ),
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              );
            },
          ),
        ),
      ],
    );
  }

  List<Business> _pickSimilarBusinesses({
    required String query,
    required List<Business> candidates,
    required int limit,
  }) {
    final q = query.trim().toLowerCase();
    if (candidates.isEmpty) return const <Business>[];
    if (q.isEmpty) return candidates.take(limit).toList();

    bool matches(Business b) {
      if (b.name.toLowerCase().contains(q)) return true;
      if ((b.category ?? '').toLowerCase().contains(q)) return true;
      for (final s in b.services) {
        if (s.name.toLowerCase().contains(q)) return true;
        if ((s.description ?? '').toLowerCase().contains(q)) return true;
      }
      return false;
    }

    final matched = candidates.where(matches).toList();
    if (matched.isNotEmpty) return matched.take(limit).toList();
    return candidates.take(limit).toList();
  }

  Widget _buildCompactBusinessTile({
    required BuildContext context,
    required Business business,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final borderColor = scheme.outline.withAlpha(isDark ? 60 : 45);
    final bg = Color.alphaBlend(
      scheme.primary.withAlpha(isDark ? 12 : 10),
      scheme.surface,
    );

    final imageUrl = (business.profileImage ?? business.bannerImage);

    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => context.push('/public/business/${business.id}'),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: borderColor),
        ),
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Container(
                width: 44,
                height: 44,
                color: scheme.surface,
                child: imageUrl == null || imageUrl.trim().isEmpty
                    ? Icon(
                        HugeIcons.strokeRoundedBuilding01,
                        color: scheme.onSurface.withAlpha(150),
                        size: 22,
                      )
                    : CachedNetworkImage(
                        imageUrl: imageUrl,
                        fit: BoxFit.cover,
                        placeholder: (context, url) => Center(
                          child: SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        errorWidget: (context, url, error) => Icon(
                          HugeIcons.strokeRoundedBuilding01,
                          color: scheme.onSurface.withAlpha(150),
                          size: 22,
                        ),
                      ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    business.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: scheme.onSurface,
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    (business.category ?? '').isEmpty
                        ? 'Empresa'
                        : (business.category ?? 'Empresa'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: scheme.onSurface.withAlpha(160),
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedStar,
                        color: CkColors.warning500,
                        size: 16,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        business.avgRating == null
                            ? '—'
                            : business.avgRating!.toStringAsFixed(1),
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: scheme.onSurface.withAlpha(190),
                          fontWeight: FontWeight.w600,
                          fontSize: 12,
                        ),
                      ),
                      if (business.reviewsCount != null) ...[
                        const SizedBox(width: 6),
                        Text(
                          '(${business.reviewsCount})',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: scheme.onSurface.withAlpha(150),
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ── Pill tab chip (icon + label) used in the always-visible tab row ──────

  Widget _tabChip({
    required String label,
    required IconData icon,
    required String selectedTab,
    required ColorScheme scheme,
    required bool isDark,
    required VoidCallback onTap,
    String? tabId,
  }) {
    final isSelected = selectedTab == (tabId ?? label);
    final activeColor = scheme.primary;
    final textAndIcon = isSelected
        ? scheme.onSurface
        : scheme.onSurface.withAlpha(isDark ? 140 : 120);

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: [
                    activeColor.withAlpha(isDark ? 55 : 30),
                    activeColor.withAlpha(isDark ? 35 : 16),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected
                ? activeColor.withAlpha(isDark ? 110 : 70)
                : scheme.outline.withAlpha(isDark ? 40 : 30),
            width: isSelected ? 1 : 0.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withAlpha(isDark ? 25 : 12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: textAndIcon),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: textAndIcon,
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabChipGoogle({
    required String selectedTab,
    required ColorScheme scheme,
    required bool isDark,
    required VoidCallback onTap,
  }) {
    const label = 'Google';
    final isSelected = selectedTab == label;
    final activeColor = scheme.primary;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
        decoration: BoxDecoration(
          gradient: isSelected
              ? LinearGradient(
                  colors: [
                    activeColor.withAlpha(isDark ? 55 : 30),
                    activeColor.withAlpha(isDark ? 35 : 16),
                  ],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                )
              : null,
          color: isSelected ? null : Colors.transparent,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isSelected
                ? activeColor.withAlpha(isDark ? 110 : 70)
                : scheme.outline.withAlpha(isDark ? 40 : 30),
            width: isSelected ? 1 : 0.5,
          ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: activeColor.withAlpha(isDark ? 25 : 12),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SvgPicture.asset(
              'assets/images/google-logo-icon.svg',
              width: 14,
              height: 14,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12.5,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected
                    ? scheme.onSurface
                    : scheme.onSurface.withAlpha(isDark ? 140 : 120),
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ignore: unused_element
  Widget _tabIconButton({
    required String label,
    required String selectedTab,
    required ColorScheme scheme,
    required bool isDark,
    required VoidCallback onTap,
    required Widget child,
    String? tabId,
  }) {
    final isSelected = selectedTab == (tabId ?? label);
    final iconColor = isSelected
        ? scheme.onSurface
        : scheme.onSurface.withAlpha(isDark ? 170 : 150);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 2),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 140),
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: isSelected
                ? scheme.primary.withAlpha(isDark ? 50 : 26)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(999),
          ),
          alignment: Alignment.center,
          child: IconTheme(
            data: IconThemeData(color: iconColor),
            child: child,
          ),
        ),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// View-mode aware section helpers
// ═══════════════════════════════════════════════════════════════════════════

class _SectionHeaderWithToggle extends StatelessWidget {
  final String title;
  final Color textColor;
  final ViewModeContext ctx;

  const _SectionHeaderWithToggle({
    required this.title,
    required this.textColor,
    required this.ctx,
  });

  @override
  Widget build(BuildContext context) {
    // Grid/list toggle removed — the search feed always renders in the
    // IG-style layout. The `ctx` field is preserved on the widget API so
    // existing callsites compile without changes.
    return Text(
      title,
      style: TextStyle(fontFamily: 'GoogleSansFlex', 
        color: textColor,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }
}

/// Feed estilo Instagram: tiles cuadrados (1:1) en grid de 3 columnas,
/// servicios y perfiles de business intercalados.
///
/// Reglas de mezcla:
///   - Cabecera: 3 perfiles relacionados + 4 servicios opcionales.
///   - Resto: cada 3 servicios se inserta 1 perfil de business.
class _InstagramFeedView extends ConsumerWidget {
  final List<ServiceSearchItem> serviceItems;
  final List<Business> businesses;
  final Widget Function(ServiceSearchItem) buildListServiceCard;
  final Widget Function(Business) buildListBusinessCard;

  const _InstagramFeedView({
    required this.serviceItems,
    required this.businesses,
    required this.buildListServiceCard,
    required this.buildListBusinessCard,
  });

  List<_FeedItem> _composeFeed() {
    final feed = <_FeedItem>[];
    final svcQueue = List<ServiceSearchItem>.from(serviceItems);
    final bizQueue = List<Business>.from(businesses);

    // Take up to 3 services and add them as a 3-column grid block.
    // Always shows whatever it has (1, 2 or 3) — never as a standalone
    // big-post, so services keep the same compact look across the feed.
    void pushServiceGridIfAny() {
      if (svcQueue.isEmpty) return;
      final chunk = <ServiceSearchItem>[];
      for (int i = 0; i < 3 && svcQueue.isNotEmpty; i++) {
        chunk.add(svcQueue.removeAt(0));
      }
      feed.add(_FeedItem.serviceGrid(chunk));
    }

    // Initial grid at the top (visible without scrolling).
    pushServiceGridIfAny();

    // Drain ALL businesses, no take/limit. Every 3 business posts inject
    // another service grid. Don't gate the post-business header — the
    // user explicitly asked for 100% of search results to show up.
    int bizSinceLastGrid = 0;
    while (bizQueue.isNotEmpty) {
      feed.add(_FeedItem.business(bizQueue.removeAt(0)));
      bizSinceLastGrid++;
      if (bizSinceLastGrid >= 3) {
        pushServiceGridIfAny();
        bizSinceLastGrid = 0;
      }
    }

    // Any leftover services tail end as one final grid block (still
    // grid-styled, never as a big post).
    while (svcQueue.isNotEmpty) {
      pushServiceGridIfAny();
    }

    return feed;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(viewModeProvider(ViewModeContext.services));

    if (mode == ViewMode.list) {
      // Modo lista mantiene el comportamiento previo: servicios primero,
      // luego perfiles relacionados.
      return Column(
        children: [
          ListView.separated(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: serviceItems.length,
            separatorBuilder: (_, __) => const SizedBox(height: 16),
            itemBuilder: (context, index) =>
                buildListServiceCard(serviceItems[index]),
          ),
          if (businesses.isNotEmpty) ...[
            const SizedBox(height: 16),
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: businesses.length,
              separatorBuilder: (_, __) => const SizedBox(height: 16),
              itemBuilder: (context, index) =>
                  buildListBusinessCard(businesses[index]),
            ),
          ],
        ],
      );
    }

    final feed = _composeFeed();
    if (feed.isEmpty) return const SizedBox.shrink();

    // Feed estilo Instagram: una sola columna, posts apilados verticalmente.
    // Cada post incluye su propio header/acciones/caption. Cada 3 posts de
    // business se intercala un bloque 2×2 con servicios reservables.
    return ListView.builder(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: feed.length,
      itemBuilder: (context, index) {
        final item = feed[index];
        late final Widget child;
        late final String key;
        switch (item.kind) {
          case _FeedItemKind.business:
            child = SearchResultBusinessTileSquare(business: item.business!);
            key = 'biz-${item.business!.id}-$index';
          case _FeedItemKind.service:
            // Legacy single-service post is never produced by the composer
            // anymore (services live exclusively in the 3-column grid), but
            // the case is kept exhaustive for the enum.
            child = SearchResultServiceCardCompact(service: item.service!);
            key = 'svc-${item.service!.serviceId}-$index';
          case _FeedItemKind.serviceGrid:
            child = _ServicesGrid3(services: item.serviceGrid!);
            // Use the first service's id so the key is stable across rebuilds.
            key = 'svcgrid-${item.serviceGrid!.first.serviceId}-$index';
        }
        return _FeedEntryAnimation(detectorKey: key, child: child);
      },
    );
  }
}

enum _FeedItemKind { business, service, serviceGrid }

class _FeedItem {
  final _FeedItemKind kind;
  final ServiceSearchItem? service;
  final Business? business;
  final List<ServiceSearchItem>? serviceGrid;

  const _FeedItem._({
    required this.kind,
    this.service,
    this.business,
    this.serviceGrid,
  });

  factory _FeedItem.service(ServiceSearchItem s) =>
      _FeedItem._(kind: _FeedItemKind.service, service: s);
  factory _FeedItem.business(Business b) =>
      _FeedItem._(kind: _FeedItemKind.business, business: b);
  factory _FeedItem.serviceGrid(List<ServiceSearchItem> svcs) =>
      _FeedItem._(kind: _FeedItemKind.serviceGrid, serviceGrid: svcs);

  bool get isService => kind == _FeedItemKind.service;
}

// ═══════════════════════════════════════════════════════════════════════════
// _FeedEntryAnimation
// Reusable fade + slide-up entrance for any feed item (business posts,
// service reel carousels, Google results, …). Uses VisibilityDetector so
// the animation fires the moment the item crosses the viewport, regardless
// of which axis the user scrolls. Plays only once per item.
// ═══════════════════════════════════════════════════════════════════════════

class _FeedEntryAnimation extends StatefulWidget {
  final Widget child;
  final String detectorKey;
  final Duration duration;
  final double slideFrom;
  final double visibleThreshold;

  const _FeedEntryAnimation({
    required this.child,
    required this.detectorKey,
    this.duration = const Duration(milliseconds: 380),
    this.slideFrom = 0.12,
    this.visibleThreshold = 0.18,
  });

  @override
  State<_FeedEntryAnimation> createState() => _FeedEntryAnimationState();
}

class _FeedEntryAnimationState extends State<_FeedEntryAnimation> {
  bool _seen = false;

  @override
  Widget build(BuildContext context) {
    return VisibilityDetector(
      key: Key('feedanim-${widget.detectorKey}'),
      onVisibilityChanged: (info) {
        if (!_seen &&
            info.visibleFraction > widget.visibleThreshold &&
            mounted) {
          setState(() => _seen = true);
        }
      },
      child: AnimatedSlide(
        duration: widget.duration,
        curve: Curves.easeOutCubic,
        offset: _seen ? Offset.zero : Offset(0, widget.slideFrom),
        child: AnimatedOpacity(
          duration: widget.duration,
          curve: Curves.easeOut,
          opacity: _seen ? 1 : 0,
          child: widget.child,
        ),
      ),
    );
  }
}
// ═══════════════════════════════════════════════════════════════════════════
// _ServicesGrid3
// "Servicios destacados" block: large vertical Reel-like cards in a 2-up
// row. Renders whatever it gets (1, 2 or 3 cards). The third card on
// 3-item blocks goes on a second row to keep each tile big and readable.
// Each tile = cover photo + price chip + headline. Tap → service details.
// ═══════════════════════════════════════════════════════════════════════════

class _ServicesGrid3 extends StatefulWidget {
  final List<ServiceSearchItem> services;
  const _ServicesGrid3({required this.services});

  @override
  State<_ServicesGrid3> createState() => _ServicesGrid3State();
}

class _ServicesGrid3State extends State<_ServicesGrid3> {
  int? _expandedIndex;

  List<ServiceSearchItem> get services => widget.services;

  @override
  Widget build(BuildContext context) {
    if (services.isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.55);
    final dividerColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);

    final items = services.take(3).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(0, 10, 0, 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Section header ──────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
            child: Row(
              children: [
                Icon(
                  HugeIcons.strokeRoundedSparkles,
                  size: 16,
                  color: textColor,
                ),
                const SizedBox(width: 6),
                Text(
                  'Servicios destacados',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: textColor,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Text(
                  'Toca para abrir',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: mutedColor,
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
          // ── Horizontal carousel: 3 narrow tiles visible by default ──
          // Tap a tile → it grows sideways (NOT downward) to reveal the
          // description + Reservar CTA. The whole row scrolls horizontally
          // so neighbouring tiles get pushed off-screen instead of
          // breaking the layout vertically.
          LayoutBuilder(
            builder: (ctx, constraints) {
              const spacing = 8.0;
              const sidePad = 14.0;
              // Three cards visible at once when nothing is expanded.
              final cellWidth =
                  (constraints.maxWidth - sidePad * 2 - spacing * 2) / 3;
              // Expanded width: image keeps its size, the description +
              // CTA panel slides in to the right of it.
              final expandedWidth = cellWidth * 2 + spacing;
              // Single height for both states so the row never grows tall.
              final cellHeight = cellWidth * 1.55 + 50;
              return SizedBox(
                height: cellHeight,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding:
                      const EdgeInsets.symmetric(horizontal: sidePad),
                  itemCount: items.length,
                  separatorBuilder: (_, _) =>
                      const SizedBox(width: spacing),
                  // No animated width transition — Flutter web's
                  // mouse_tracker explodes into an infinite
                  // `_debugDuringDeviceUpdate` assertion loop whenever a
                  // widget that contains MouseRegion descendants
                  // (InkWell, Tooltip, GestureDetector) animates its
                  // size every frame. Switching to discrete sizing keeps
                  // the layout stable and the hit-tester happy. The
                  // RepaintBoundary still isolates each card's repaints
                  // from its neighbours.
                  itemBuilder: (ctx, i) {
                    final isExpanded = _expandedIndex == i;
                    return RepaintBoundary(
                      child: SizedBox(
                        width: isExpanded ? expandedWidth : cellWidth,
                        height: cellHeight,
                        child: _ServiceTinyCard(
                          service: items[i],
                          expanded: isExpanded,
                          onToggle: () => setState(() {
                            _expandedIndex =
                                (_expandedIndex == i) ? null : i;
                          }),
                        ),
                      ),
                    );
                  },
                ),
              );
            },
          ),
          const SizedBox(height: 14),
          Container(height: 0.5, color: dividerColor),
        ],
      ),
    );
  }
}

class _ServiceTinyCard extends StatelessWidget {
  final ServiceSearchItem service;
  final bool expanded;
  final VoidCallback onToggle;

  const _ServiceTinyCard({
    required this.service,
    required this.expanded,
    required this.onToggle,
  });

  String _resolveImage() {
    const fallback =
        'https://images.unsplash.com/photo-1600607686527-6fb886090705?q=80&w=2727&auto=format&fit=crop';
    final raw = service.serviceImage ??
        service.serviceProfileImage ??
        service.businessBannerImage;
    if (raw == null || raw.isEmpty) return fallback;
    var trimmed = raw.trim();
    if (trimmed.startsWith('[')) {
      try {
        final decoded = jsonDecode(trimmed);
        if (decoded is List && decoded.isNotEmpty) {
          trimmed = decoded.first.toString();
        }
      } catch (_) {}
    }
    if (trimmed.isEmpty) return fallback;
    if (trimmed.startsWith('http://') || trimmed.startsWith('https://')) {
      return trimmed;
    }
    if (trimmed.startsWith('assets/')) return fallback;
    var storagePath = trimmed;
    while (storagePath.startsWith('/')) {
      storagePath = storagePath.substring(1);
    }
    if (!storagePath.contains('/') && service.businessId > 0) {
      storagePath = '${service.businessId}/$storagePath';
    }
    return Supabase.instance.client.storage
        .from('business')
        .getPublicUrl(storagePath);
  }

  String get _priceLabel {
    if (service.servicePrice <= 0) return 'Gratis';
    final p = service.servicePrice;
    final str = p % 1 == 0 ? p.toStringAsFixed(0) : p.toStringAsFixed(2);
    return '\$$str';
  }

  /// "Ver perfil" → navega al perfil público del business propietario del
  /// servicio. Antes abría el sheet del servicio; ahora va directo al
  /// perfil completo donde el usuario puede explorar el negocio.
  void _openProfile(BuildContext context) {
    if (service.businessId > 0) {
      context.push('/public/business/${service.businessId}');
    }
  }

  /// "Reservar" → abre directamente el sheet de booking listo para
  /// confirmar la reserva (sin pasar por la vista intermedia del servicio).
  void _openBooking(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => QuickBookingSheet(service: service),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final borderColor = isDark
        ? CkColors.white10
        : CkColors.neutral1000.withValues(alpha: 0.08);
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.65);

    // Cover stack — same image + price chip + title that the user already
    // liked. When expanded we shrink it slightly so the description block
    // below has breathing room.
    final cover = Stack(
      fit: StackFit.expand,
      children: [
        CachedNetworkImage(
          imageUrl: _resolveImage(),
          fit: BoxFit.cover,
          placeholder: (_, _) => Container(color: CkColors.neutral300),
          errorWidget: (_, _, _) =>
              Container(color: CkColors.neutral300),
        ),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Colors.transparent, CkColors.black87],
              stops: [0.45, 1.0],
            ),
          ),
        ),
        Positioned(
          top: 6,
          right: 6,
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 7,
              vertical: 3,
            ),
            decoration: BoxDecoration(
              color: CkColors.neutral1000.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Text(
              _priceLabel,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontSize: 11,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
        Positioned(
          left: 8,
          right: 8,
          bottom: 8,
          child: Text(
            service.serviceName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: CkColors.neutral0,
              fontSize: 12,
              fontWeight: FontWeight.w700,
              height: 1.2,
            ),
          ),
        ),
      ],
    );

    return GestureDetector(
      onTap: onToggle,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: borderColor),
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          boxShadow: expanded
              ? [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.20),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ]
              : null,
        ),
        // Layout horizontal: cover a la izquierda, panel revelado a la
        // derecha cuando expanded. Si no está expanded, el panel no se
        // renderiza y el cover ocupa todo el ancho del card colapsado.
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Cover SIEMPRE ocupa el flex base (1). Como el AnimatedContainer
            // padre tiene width = collapsed o expanded, el cover crece
            // proporcionalmente (siempre la mitad cuando expanded → keeps
            // the original visible footprint).
            Expanded(
              flex: 1,
              child: cover,
            ),
            // Reveal panel — solo cuando expanded. Comparte 1 flex con el
            // cover, así el panel revelado queda a la derecha en horizontal.
            // Sin OverflowBox: estaba disparando un loop infinito de
            // `_debugDuringDeviceUpdate` en mouse_tracker porque su
            // tamaño intrínseco cambiaba cada frame durante la animación.
            if (expanded)
              Expanded(
                flex: 1,
                child: ClipRect(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                          Text(
                            service.businessName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              color: mutedColor,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if ((service.serviceDescription ?? '').isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Expanded(
                              child: Text(
                                service.serviceDescription!,
                                maxLines: 5,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: textColor.withValues(alpha: 0.78),
                                  fontSize: 11.5,
                                  height: 1.35,
                                ),
                              ),
                            ),
                          ] else
                            const Spacer(),
                          const SizedBox(height: 8),
                          // Stack the two CTAs vertically. Side-by-side with
                          // the reveal panel (~half the card width on a
                          // phone) the labels "Ver perfil" / "Reservar" got
                          // visually clipped — even with FittedBox the
                          // letters squished into something unreadable.
                          // Vertical gives each button the full panel
                          // width, no cropping, no font-shrinking.
                          GestureDetector(
                            onTap: () => _openProfile(context),
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              height: 30,
                              width: double.infinity,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: textColor.withValues(alpha: 0.06),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color:
                                      textColor.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Text(
                                'Ver perfil',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: textColor,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: 6),
                          GestureDetector(
                            onTap: () => _openBooking(context),
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              height: 30,
                              width: double.infinity,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  colors: [
                                    CkColors.info500,
                                    CkColors.info600,
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Reservar',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: CkColors.neutral0,
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
          ],
        ),
      ),
    );
  }
}

class _BusinessesView extends ConsumerWidget {
  final List<Business> businesses;
  final Widget Function(Business) buildCompactTile;

  const _BusinessesView({
    required this.businesses,
    required this.buildCompactTile,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(viewModeProvider(ViewModeContext.businesses));

    if (mode == ViewMode.list) {
      // List mode (covers the Google tab too) reuses the IG-style square
      // post so the visual language stays consistent across tabs. Each
      // post fades + slides up as it scrolls into view.
      return ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: businesses.length,
        separatorBuilder: (_, __) => const SizedBox(height: 16),
        itemBuilder: (context, index) {
          final b = businesses[index];
          return _FeedEntryAnimation(
            detectorKey: 'bizlist-${b.id}-$index',
            child: SearchResultBusinessTileSquare(business: b),
          );
        },
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final w = constraints.maxWidth;
        final crossAxisCount = w >= 900 ? 4 : (w >= 600 ? 3 : 2);
        return GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          itemCount: businesses.length,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: crossAxisCount,
            mainAxisSpacing: 10,
            crossAxisSpacing: 10,
            childAspectRatio: 1.05,
          ),
          itemBuilder: (context, index) {
            final b = businesses[index];
            return _FeedEntryAnimation(
              detectorKey: 'bizgrid-${b.id}-$index',
              slideFrom: 0.10,
              child: buildCompactTile(b),
            );
          },
        );
      },
    );
  }
}

// ═══════════════════════════════════════════════════════════════════════════
// _InlineTabIcons
// Compact tab switcher rendered inside the search bar's suffix slot. Each
// tab is shown as a single icon (Connektar = sparkles, Google = G logo,
// Trabajos = briefcase). The active tab gets a subtle blue background so it
// reads as selected without dragging in extra chrome around the field.
// The Smart Connek mic stays at the end so voice search remains reachable.
// ═══════════════════════════════════════════════════════════════════════════

class _InlineTabIcons extends StatelessWidget {
  final String selectedTab;
  final bool isDark;
  final ValueChanged<String> onSelect;

  const _InlineTabIcons({
    required this.selectedTab,
    required this.isDark,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _IconTab(
            label: 'Connektar',
            selected: selectedTab == 'Connektar',
            isDark: isDark,
            onTap: () => onSelect('Connektar'),
            child: const Icon(HugeIcons.strokeRoundedSparkles, size: 16),
          ),
          _IconTab(
            label: 'Google',
            selected: selectedTab == 'Google',
            isDark: isDark,
            onTap: () => onSelect('Google'),
            child: SvgPicture.asset(
              'assets/images/google-logo-icon.svg',
              width: 14,
              height: 14,
            ),
          ),
          _IconTab(
            label: 'Trabajos',
            selected: selectedTab == 'Trabajos',
            isDark: isDark,
            onTap: () => onSelect('Trabajos'),
            child: const Icon(HugeIcons.strokeRoundedBriefcase01, size: 16),
          ),
        ],
      ),
    );
  }
}

class _IconTab extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;
  final Widget child;

  const _IconTab({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final activeBg = isDark
        ? CkColors.primary800
        : CkColors.info100;
    final activeFg = isDark
        ? CkColors.info300
        : CkColors.info700;
    final inactiveFg = isDark ? CkColors.white70 : CkColors.black54;

    final fg = selected ? activeFg : inactiveFg;

    // Active pill expands horizontally to fit the icon + label. Inactive
    // tabs stay as a 28px circle so three of them fit comfortably inside
    // the search bar suffix without crowding it.
    return Tooltip(
      message: label,
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          margin: const EdgeInsets.symmetric(horizontal: 2),
          height: 28,
          padding: EdgeInsets.symmetric(
            horizontal: selected ? 8 : 0,
          ),
          constraints: BoxConstraints(
            minWidth: selected ? 0 : 28,
          ),
          decoration: BoxDecoration(
            color: selected ? activeBg : Colors.transparent,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconTheme(
                data: IconThemeData(color: fg, size: 16),
                child: child,
              ),
              if (selected) ...[
                const SizedBox(width: 6),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}



// ═══════════════════════════════════════════════════════════════════════════
// _SmartConnekFab
// Floating action button anchored to the bottom-right of the search screen.
// Replaces the mic that previously lived inside the search bar's suffix so
// the input stays visually clean.
// ═══════════════════════════════════════════════════════════════════════════

class _SmartConnekFab extends StatelessWidget {
  final VoidCallback onTap;
  const _SmartConnekFab({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(30),
        child: Container(
          width: 56,
          height: 56,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [CkColors.info500, CkColors.primary500],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            boxShadow: [
              BoxShadow(
                color: CkColors.info500.withValues(alpha: 0.45),
                blurRadius: 18,
                spreadRadius: 1,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(
            HugeIcons.strokeRoundedMic01,
            color: CkColors.neutral0,
            size: 26,
          ),
        ),
      ),
    );
  }
}

