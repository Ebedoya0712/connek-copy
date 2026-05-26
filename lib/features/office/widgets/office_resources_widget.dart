import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/services/business_resource_sheet.dart';
import 'package:connek_frontend/features/office/widgets/resource_assignment_dialog.dart';
import 'package:connek_frontend/features/office/widgets/material_invoice_sheet.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

bool _isValidUrl(String? url) =>
    url != null &&
    url.isNotEmpty &&
    (url.startsWith('http://') || url.startsWith('https://'));

// ─────────────────────────────────────────────────────────────────────────────
// Resources widget — unified view with pill tabs, stat cards, and clean cards.
// ─────────────────────────────────────────────────────────────────────────────
class OfficeResourcesWidget extends ConsumerStatefulWidget {
  const OfficeResourcesWidget({super.key});

  @override
  ConsumerState<OfficeResourcesWidget> createState() =>
      _OfficeResourcesWidgetState();
}

class _OfficeResourcesWidgetState extends ConsumerState<OfficeResourcesWidget> {
  bool _dialOpen = false;
  String _selectedTab = 'all';
  String _searchQuery = '';
  final _searchCtrl = TextEditingController();

  // Cache the future to avoid recreating it on every rebuild (fixes bad requests).
  Future<List<Map<String, dynamic>>>? _resourcesFuture;
  int? _lastBusinessId;

  // Quick Assign state
  List<Map<String, dynamic>> _qaEmployees = [];
  bool _qaLoadingEmployees = false;
  int? _qaResourceId;
  int? _qaEmployeeId;
  bool _qaAssigning = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _ensureLoaded(int businessId) {
    if (_lastBusinessId == businessId && _resourcesFuture != null) return;
    _lastBusinessId = businessId;
    _resourcesFuture = ref.read(businessRepositoryProvider).getResources(businessId);
    _loadQaEmployees(businessId);
  }

  Future<void> _loadQaEmployees(int businessId) async {
    if (_qaEmployees.isNotEmpty || _qaLoadingEmployees) return;
    setState(() => _qaLoadingEmployees = true);
    try {
      final res = await Supabase.instance.client
          .from('employees')
          .select('id, name, image, status')
          .eq('business_id', businessId)
          .eq('status', 'Activo')
          .order('name');
      if (mounted) {
        setState(() {
          _qaEmployees = List<Map<String, dynamic>>.from(res);
          _qaLoadingEmployees = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _qaLoadingEmployees = false);
    }
  }

  Future<void> _doQuickAssign(int businessId) async {
    if (_qaResourceId == null || _qaEmployeeId == null) return;
    setState(() => _qaAssigning = true);
    try {
      final repo = ref.read(businessRepositoryProvider);
      await repo.assignResource(
        businessId: businessId,
        resourceId: _qaResourceId!,
        assigneeType: 'employee',
        assigneeId: _qaEmployeeId!,
      );
      if (mounted) {
        setState(() {
          _qaResourceId = null;
          _qaEmployeeId = null;
          _qaAssigning = false;
        });
        _refresh(businessId);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Recurso asignado correctamente'),
            duration: Duration(seconds: 2),
          ),
        );
      }
    } catch (_) {
      if (mounted) setState(() => _qaAssigning = false);
    }
  }

  void _refresh(int businessId) {
    setState(() {
      _resourcesFuture = ref.read(businessRepositoryProvider).getResources(businessId);
      _lastBusinessId = businessId;
    });
  }

  void _toggleDial() => setState(() => _dialOpen = !_dialOpen);
  void _closeDial() {
    if (_dialOpen) setState(() => _dialOpen = false);
  }

  void _openCreateResource() {
    _closeDial();
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const BusinessResourceSheet(),
    ).then((_) {
      if (_lastBusinessId != null) _refresh(_lastBusinessId!);
    });
  }

  void _openMaterialInvoice(int businessId, List<Map<String, dynamic>> resources) {
    _closeDial();
    final repo = ref.read(businessRepositoryProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MaterialInvoiceSheet(
        businessId: businessId,
        repo: repo,
        resources: resources,
      ),
    ).then((_) => _refresh(businessId));
  }

  // Tab definitions with HugeIcons
  static const _tabs = <({String key, String label, IconData icon})>[
    (key: 'all', label: 'Todo', icon: HugeIcons.strokeRoundedPackage),
    (key: 'materials', label: 'Materiales', icon: HugeIcons.strokeRoundedCube),
    (key: 'sites', label: 'Sitios', icon: HugeIcons.strokeRoundedBuilding06),
    (key: 'offices', label: 'Oficinas', icon: HugeIcons.strokeRoundedBuilding03),
    (key: 'vehicles', label: 'Vehiculos', icon: HugeIcons.strokeRoundedTruck),
    (key: 'equipment', label: 'Equipos', icon: HugeIcons.strokeRoundedSettings02),
    (key: 'docs', label: 'Docs', icon: HugeIcons.strokeRoundedFile01),
    (key: 'other', label: 'Otros', icon: HugeIcons.strokeRoundedMoreHorizontal),
  ];

  @override
  Widget build(BuildContext context) {
    final businessAsync = ref.watch(businessProvider);
    final businessId = businessAsync.value?.businessProfile?['id'] as int?;

    if (businessId != null && businessId != 0) {
      _ensureLoaded(businessId);
    }

    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Offstage(
        offstage: true,
        child: _ResourcesSpeedDial(
          isOpen: _dialOpen,
          onToggle: _toggleDial,
          onCreateResource: _openCreateResource,
          onLoadInvoice: businessId == null
              ? null
              : () {
                  final data = _resourcesFuture == null
                      ? <Map<String, dynamic>>[]
                      : null;
                  if (data != null) {
                    _openMaterialInvoice(businessId, data);
                  } else {
                    _openMaterialInvoice(businessId, const []);
                  }
                },
        ),
      ),
      body: GestureDetector(
        onTap: _closeDial,
        behavior: HitTestBehavior.translucent,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildHeader(context, businessId),
            const SizedBox(height: 12),
            _buildSearchBar(context),
            const SizedBox(height: 10),
            _buildTabPills(context),
            const SizedBox(height: 10),
            Expanded(child: _buildContent(context, businessId)),
            // Always-visible "Agregar Recurso" button at the bottom
            _buildBottomAddButton(context, businessId),
          ],
        ),
      ),
    );
  }

  // ── Header with visual stats ──────────────────────────────────────────────
  Widget _buildHeader(BuildContext context, int? businessId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Recursos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: theme.colorScheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Gestiona y asigna los recursos de tu negocio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              _HeaderIconButton(
                icon: HugeIcons.strokeRoundedRefresh,
                onTap: businessId == null ? null : () => _refresh(businessId),
                isDark: isDark,
              ),
            ],
          ),
          const SizedBox(height: 14),
          // Stats row
          FutureBuilder<List<Map<String, dynamic>>>(
            future: _resourcesFuture,
            builder: (context, snapshot) {
              final all = snapshot.data ?? [];
              final total = all.length;
              final assigned = all.where((r) {
                final assignee = r['assigned_to_name'] ?? r['assignee_name'];
                return assignee != null && assignee.toString().isNotEmpty;
              }).length;
              final lowStock = all.where((r) {
                final tracksStock = r['track_stock'] == true;
                final stock = (r['stock_quantity'] as num?)?.toInt() ?? 0;
                final minLevel = (r['min_stock_level'] as num?)?.toInt() ?? 5;
                return tracksStock && stock <= minLevel;
              }).length;

              return Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: HugeIcons.strokeRoundedPackage,
                      iconColor: CkColors.info500,
                      label: 'Total',
                      value: '$total',
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      icon: HugeIcons.strokeRoundedUserMultiple,
                      iconColor: CkColors.success500,
                      label: 'Asignados',
                      value: '$assigned',
                      isDark: isDark,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _StatCard(
                      icon: HugeIcons.strokeRoundedAlert02,
                      iconColor: lowStock > 0
                          ? CkColors.error500
                          : CkColors.neutral400,
                      label: 'Stock bajo',
                      value: '$lowStock',
                      isDark: isDark,
                      highlight: lowStock > 0,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  // ── Search bar ────────────────────────────────────────────────────────────
  Widget _buildSearchBar(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: isDark
              ? theme.colorScheme.surfaceContainerHighest
              : CkColors.neutral0,
          borderRadius: BorderRadius.circular(14),
          boxShadow: isDark
              ? null
              : [
                  BoxShadow(
                    color: CkColors.neutral1000.withValues(alpha: 0.04),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ],
          border: Border.all(
            color: isDark
                ? theme.colorScheme.outlineVariant.withValues(alpha: 0.3)
                : theme.colorScheme.outline.withValues(alpha: 0.12),
          ),
        ),
        child: TextField(
          controller: _searchCtrl,
          onChanged: (v) => setState(() => _searchQuery = v.trim()),
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
          decoration: InputDecoration(
            hintText: 'Buscar recurso por nombre o tipo...',
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
            ),
            prefixIcon: Icon(
              HugeIcons.strokeRoundedSearch01,
              size: 18,
              color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
            ),
            suffixIcon: _searchQuery.isNotEmpty
                ? IconButton(
                    icon: Icon(
                      HugeIcons.strokeRoundedCancel01,
                      size: 16,
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                    onPressed: () {
                      _searchCtrl.clear();
                      setState(() => _searchQuery = '');
                    },
                  )
                : null,
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
          ),
        ),
      ),
    );
  }

  // ── Tab pills with HugeIcons ──────────────────────────────────────────────
  Widget _buildTabPills(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          for (int i = 0; i < _tabs.length; i++) ...[
            _TabPill(
              icon: _tabs[i].icon,
              label: _tabs[i].label,
              isSelected: _selectedTab == _tabs[i].key,
              onTap: () => setState(() => _selectedTab = _tabs[i].key),
            ),
            if (i < _tabs.length - 1) const SizedBox(width: 6),
          ],
        ],
      ),
    );
  }

  // ── Content area ──────────────────────────────────────────────────────────
  Widget _buildContent(BuildContext context, int? businessId) {
    if (businessId == null || businessId == 0) {
      return const Center(child: CircularProgressIndicator());
    }

    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _resourcesFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }

        if (snapshot.hasError) {
          return _buildError(context, snapshot.error.toString(), businessId);
        }

        final all = snapshot.data ?? const <Map<String, dynamic>>[];
        var filtered = _filterForTab(all, _selectedTab);
        if (_searchQuery.isNotEmpty) {
          final q = _searchQuery.toLowerCase();
          filtered = filtered.where((r) {
            final name = (r['name'] ?? '').toString().toLowerCase();
            final type = (r['resource_type'] ?? '').toString().toLowerCase();
            return name.contains(q) || type.contains(q);
          }).toList();
        }

        return _buildList(context, filtered, all, businessId);
      },
    );
  }

  // ── Error state ───────────────────────────────────────────────────────────
  Widget _buildError(BuildContext context, String error, int businessId) {
    final theme = Theme.of(context);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: AppCard(
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(HugeIcons.strokeRoundedWifiOff01,
                    size: 40, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(height: 12),
                Text(
                  'No se pudieron cargar los recursos',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 6),
                Text(
                  error,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
                const SizedBox(height: 16),
                AppButton.outline(
                  text: 'Reintentar',
                  icon: HugeIcons.strokeRoundedRefresh,
                  onPressed: () => _refresh(businessId),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ── Resource list ─────────────────────────────────────────────────────────
  Widget _buildList(
    BuildContext context,
    List<Map<String, dynamic>> resources,
    List<Map<String, dynamic>> allResources,
    int businessId,
  ) {
    if (resources.isEmpty) {
      return _buildEmptyState(context, businessId);
    }

    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      itemCount: resources.length,
      separatorBuilder: (context, index) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final r = resources[index];
        return _ResourceCard(
          resource: r,
          onEdit: () => _openEdit(context, r, businessId),
          onAssign: () => _openAssign(context, r, businessId),
          onUsages: () => _openUsages(context, r, businessId),
          onHistory: () => _openHistory(context, r, businessId),
          onDelete: () => _confirmDelete(context, r, businessId),
        );
      },
    );
  }

  // ── Empty state with onboarding steps ─────────────────────────────────────
  Widget _buildEmptyState(BuildContext context, int businessId) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: CkColors.info500.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Icon(
                  HugeIcons.strokeRoundedPackage,
                  size: 36,
                  color: CkColors.info500,
                ),
              ),
              const SizedBox(height: 20),
              Text(
                'Sin recursos todavia',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: theme.colorScheme.onSurface,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Empieza a gestionar los recursos de tu negocio en 3 pasos',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 28),
              // Step 1
              _OnboardingStep(
                step: '1',
                icon: HugeIcons.strokeRoundedAddSquare,
                iconColor: CkColors.info500,
                title: 'Crea tu primer recurso',
                subtitle: 'Materiales, equipos, vehiculos o mas',
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              // Step 2
              _OnboardingStep(
                step: '2',
                icon: HugeIcons.strokeRoundedUserMultiple,
                iconColor: CkColors.success500,
                title: 'Asignalo a un empleado',
                subtitle: 'Controla quien tiene cada recurso',
                isDark: isDark,
              ),
              const SizedBox(height: 12),
              // Step 3
              _OnboardingStep(
                step: '3',
                icon: HugeIcons.strokeRoundedChartIncrease,
                iconColor: CkColors.secondary500,
                title: 'Controla su uso',
                subtitle: 'Historial, stock y facturacion',
                isDark: isDark,
              ),
              const SizedBox(height: 28),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [CkColors.info500, CkColors.secondary600],
                    ),
                    borderRadius: BorderRadius.circular(14),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.info500.withValues(alpha: 0.3),
                        blurRadius: 12,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: _openCreateResource,
                      borderRadius: BorderRadius.circular(14),
                      child: Center(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(HugeIcons.strokeRoundedAdd01,
                                color: CkColors.neutral0, size: 20),
                            const SizedBox(width: 8),
                            Text(
                              'Crear primer recurso',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Bottom add button (always visible) ────────────────────────────────────
  Widget _buildBottomAddButton(BuildContext context, int? businessId) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
      child: Row(
        children: [
          // Main add button
          Expanded(
            child: SizedBox(
              height: 50,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [CkColors.info500, CkColors.secondary600],
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.info500.withValues(alpha: 0.25),
                      blurRadius: 12,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: _openCreateResource,
                    borderRadius: BorderRadius.circular(14),
                    child: Center(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(HugeIcons.strokeRoundedAdd01,
                              color: CkColors.neutral0, size: 20),
                          const SizedBox(width: 8),
                          Text(
                            'Agregar Recurso',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: CkColors.neutral0,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
          // Material invoice button
          if (businessId != null) ...[
            const SizedBox(width: 10),
            SizedBox(
              width: 50,
              height: 50,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: CkColors.warning500.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: CkColors.warning500.withValues(alpha: 0.3),
                  ),
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _openMaterialInvoice(businessId, const []),
                    borderRadius: BorderRadius.circular(14),
                    child: const Center(
                      child: Icon(
                        HugeIcons.strokeRoundedReceiptDollar,
                        color: CkColors.warning500,
                        size: 22,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  // ── Actions ───────────────────────────────────────────────────────────────

  void _openEdit(
      BuildContext context, Map<String, dynamic> resource, int businessId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessResourceSheet(resourceToEdit: resource),
    ).then((_) => _refresh(businessId));
  }

  void _openAssign(
      BuildContext context, Map<String, dynamic> resource, int businessId) {
    final repo = ref.read(businessRepositoryProvider);
    showShadDialog(
      context: context,
      builder: (_) => ResourceAssignmentDialog(
        businessId: businessId,
        resource: resource,
        repo: repo,
      ),
    );
  }

  void _openHistory(
      BuildContext context, Map<String, dynamic> resource, int businessId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ResourceHistorySheet(
        resource: resource,
        businessId: businessId,
      ),
    );
  }

  void _openUsages(
      BuildContext context, Map<String, dynamic> resource, int businessId) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _ResourceUsagesSheet(
        resource: resource,
        businessId: businessId,
      ),
    );
  }

  Future<void> _confirmDelete(
      BuildContext context, Map<String, dynamic> resource, int businessId) async {
    final name = (resource['name'] ?? 'Recurso').toString();
    final id = (resource['id'] as num).toInt();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar recurso'),
        content: Text('Deseas eliminar "$name"? Esta accion no se puede deshacer.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: CkColors.error700),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    try {
      await Supabase.instance.client
          .from('resources')
          .delete()
          .eq('id', id);
      _refresh(businessId);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('"$name" eliminado'),
            duration: const Duration(seconds: 2),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error: $e'),
            backgroundColor: CkColors.error700,
          ),
        );
      }
    }
  }

  // ── Helpers ───────────────────────────────────────────────────────────────

  String _resourceEmoji(String type) {
    final t = type.toLowerCase();
    if (t.contains('material') || t.contains('insumo')) return '🧱';
    if (t.contains('equipo')) return '⚙️';
    if (t.contains('vehículo') || t.contains('vehiculo')) return '🚗';
    if (t.contains('sala') || t.contains('oficina') || t.contains('puesto')) {
      return '🏢';
    }
    if (t.contains('sitio') || t.contains('obra')) return '🏗️';
    if (t.contains('documento') || t.contains('doc')) return '📄';
    return '🔷';
  }

  List<Map<String, dynamic>> _filterForTab(
      List<Map<String, dynamic>> all, String tab) {
    bool matchKw(String? type, List<String> kws) {
      final v = (type ?? '').toLowerCase();
      return kws.any((k) => v.contains(k));
    }

    switch (tab) {
      case 'docs':
        return all
            .where((r) => matchKw(r['resource_type']?.toString(),
                ['document', 'documento', 'doc', 'archivo', 'file', 'pdf']))
            .toList();
      case 'vehicles':
        return all
            .where((r) =>
                (r['resource_type'] ?? '').toString() == 'Vehículo')
            .toList();
      case 'equipment':
        return all
            .where((r) => (r['resource_type'] ?? '').toString() == 'Equipo')
            .toList();
      case 'offices':
        return all
            .where((r) =>
                (r['resource_type'] ?? '').toString() == 'Sala' ||
                (r['resource_type'] ?? '').toString() == 'Oficina' ||
                (r['resource_type'] ?? '').toString() == 'Puesto')
            .toList();
      case 'sites':
        return all
            .where((r) => matchKw(r['resource_type']?.toString(),
                ['sitio', 'obra', 'work', 'site']))
            .toList();
      case 'materials':
        return all
            .where((r) => matchKw(r['resource_type']?.toString(),
                ['material', 'insumo', 'inventario']))
            .toList();
      case 'other':
        final known = {
          'vehículo', 'equipo', 'sala', 'oficina', 'puesto', 'material',
          'documento', 'sitio', 'obra'
        };
        return all.where((r) {
          final t = (r['resource_type'] ?? '').toString().toLowerCase();
          return !known.any((k) => t.contains(k));
        }).toList();
      default:
        return all;
    }
  }

  String _tabEmoji(String tab) {
    // Keep for compatibility
    const emojiMap = {
      'all': '📦', 'materials': '🧱', 'sites': '🏗️', 'offices': '🏢',
      'vehicles': '🚗', 'equipment': '⚙️', 'docs': '📄', 'other': '🔷',
    };
    return emojiMap[tab] ?? '📦';
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Header icon button
// ─────────────────────────────────────────────────────────────────────────────
class _HeaderIconButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback? onTap;
  final bool isDark;

  const _HeaderIconButton({
    required this.icon,
    required this.onTap,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: isDark
          ? theme.colorScheme.surfaceContainerHighest
          : CkColors.neutral100,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          child: Icon(
            icon,
            size: 18,
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stat Card
// ─────────────────────────────────────────────────────────────────────────────
class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final bool isDark;
  final bool highlight;

  const _StatCard({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.isDark,
    this.highlight = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: highlight
            ? iconColor.withValues(alpha: 0.08)
            : (isDark
                ? theme.colorScheme.surfaceContainerHighest
                : CkColors.neutral0),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: highlight
              ? iconColor.withValues(alpha: 0.25)
              : (isDark
                  ? theme.colorScheme.outlineVariant.withValues(alpha: 0.3)
                  : theme.colorScheme.outline.withValues(alpha: 0.1)),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.03),
                  blurRadius: 6,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: iconColor),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 17,
                    fontWeight: FontWeight.w800,
                    color: highlight ? iconColor : theme.colorScheme.onSurface,
                  ),
                ),
                Text(
                  label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    fontWeight: FontWeight.w500,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Onboarding Step
// ─────────────────────────────────────────────────────────────────────────────
class _OnboardingStep extends StatelessWidget {
  final String step;
  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final bool isDark;

  const _OnboardingStep({
    required this.step,
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest
            : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isDark
              ? theme.colorScheme.outlineVariant.withValues(alpha: 0.3)
              : theme.colorScheme.outline.withValues(alpha: 0.08),
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Center(
              child: Icon(icon, size: 20, color: iconColor),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: theme.colorScheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Text(
                step,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w800,
                  color: iconColor,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Tab Pill (with HugeIcons instead of emojis)
// ─────────────────────────────────────────────────────────────────────────────
class _TabPill extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabPill({
    required this.icon,
    required this.label,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        curve: Curves.easeInOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: isSelected
              ? theme.colorScheme.primary
              : (isDark
                  ? theme.colorScheme.surfaceContainerHighest
                  : CkColors.neutral100),
          borderRadius: BorderRadius.circular(10),
          border: isSelected
              ? null
              : Border.all(
                  color: isDark
                      ? theme.colorScheme.outlineVariant.withValues(alpha: 0.3)
                      : theme.colorScheme.outline.withValues(alpha: 0.08),
                ),
          boxShadow: isSelected
              ? [
                  BoxShadow(
                    color: theme.colorScheme.primary.withValues(alpha: 0.25),
                    blurRadius: 8,
                    offset: const Offset(0, 2),
                  ),
                ]
              : null,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected
                  ? theme.colorScheme.onPrimary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12,
                fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                color: isSelected
                    ? theme.colorScheme.onPrimary
                    : theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resource Card — Clean redesign with 3-dot menu, stock bar, inline assign
// ─────────────────────────────────────────────────────────────────────────────
class _ResourceCard extends StatelessWidget {
  final Map<String, dynamic> resource;
  final VoidCallback onEdit;
  final VoidCallback onAssign;
  final VoidCallback onUsages;
  final VoidCallback onHistory;
  final VoidCallback onDelete;

  const _ResourceCard({
    required this.resource,
    required this.onEdit,
    required this.onAssign,
    required this.onUsages,
    required this.onHistory,
    required this.onDelete,
  });

  static const _typeIcons = <String, IconData>{
    'material': HugeIcons.strokeRoundedCube,
    'insumo': HugeIcons.strokeRoundedCube,
    'equipo': HugeIcons.strokeRoundedSettings02,
    'vehículo': HugeIcons.strokeRoundedTruck,
    'vehiculo': HugeIcons.strokeRoundedTruck,
    'sala': HugeIcons.strokeRoundedBuilding03,
    'oficina': HugeIcons.strokeRoundedBuilding03,
    'puesto': HugeIcons.strokeRoundedChair01,
    'sitio': HugeIcons.strokeRoundedBuilding06,
    'obra': HugeIcons.strokeRoundedBuilding06,
    'documento': HugeIcons.strokeRoundedFile01,
    'doc': HugeIcons.strokeRoundedFile01,
  };

  static const _typeColors = <String, Color>{
    'material': Color(0xFFEF8C3B),
    'insumo': Color(0xFFEF8C3B),
    'equipo': CkColors.primary500,
    'vehículo': CkColors.info500,
    'vehiculo': CkColors.info500,
    'sala': CkColors.success500,
    'oficina': CkColors.success500,
    'puesto': CkColors.success500,
    'sitio': CkColors.warning500,
    'obra': CkColors.warning500,
    'documento': CkColors.secondary500,
    'doc': CkColors.secondary500,
  };

  IconData _typeIcon(String type) {
    final t = type.toLowerCase();
    for (final entry in _typeIcons.entries) {
      if (t.contains(entry.key)) return entry.value;
    }
    return HugeIcons.strokeRoundedPackage;
  }

  Color _typeColor(String type) {
    final t = type.toLowerCase();
    for (final entry in _typeColors.entries) {
      if (t.contains(entry.key)) return entry.value;
    }
    return CkColors.neutral500;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final name = (resource['name'] ?? 'Recurso').toString();
    final type = (resource['resource_type'] ?? 'Otro').toString();
    final description = (resource['description'] ?? '').toString().trim();
    final isActive = (resource['active'] ?? true) == true;
    final stock = resource['stock_quantity'];
    final unit = (resource['unit'] ?? '').toString();
    final tracksStock = resource['track_stock'] == true;
    final minStockLevel = (resource['min_stock_level'] as num?)?.toInt() ?? 5;
    final maxStock = (resource['max_stock_level'] as num?)?.toInt();
    final stockQty = (stock as num?)?.toInt() ?? 0;
    final isLowStock = tracksStock && stock != null && stockQty <= minStockLevel;
    final imageUrl = (resource['image_url'] ?? resource['image'] ?? '').toString();
    final hasImage = _isValidUrl(imageUrl);

    // Assignment info
    final assigneeName = (resource['assigned_to_name'] ??
            resource['assignee_name'] ??
            '')
        .toString()
        .trim();

    final typeColor = _typeColor(type);
    final typeIcon = _typeIcon(type);

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? theme.colorScheme.surfaceContainerHighest
            : CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isLowStock
              ? CkColors.error500.withValues(alpha: 0.3)
              : (isDark
                  ? theme.colorScheme.outlineVariant.withValues(alpha: 0.2)
                  : theme.colorScheme.outline.withValues(alpha: 0.08)),
        ),
        boxShadow: isDark
            ? null
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          onTap: onHistory,
          onLongPress: onEdit,
          borderRadius: BorderRadius.circular(14),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top row: icon + name/type + menu
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Resource icon/image
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: typeColor.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                        image: hasImage
                            ? DecorationImage(
                                image: NetworkImage(imageUrl),
                                fit: BoxFit.cover,
                              )
                            : null,
                      ),
                      child: hasImage
                          ? null
                          : Center(
                              child: Icon(typeIcon, size: 22, color: typeColor),
                            ),
                    ),
                    const SizedBox(width: 12),

                    // Name, type badge, description
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: theme.colorScheme.onSurface,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              // Type badge
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: typeColor.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  type,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: typeColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              // Status badge
                              Container(
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 8, vertical: 3),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? CkColors.success500.withValues(alpha: 0.1)
                                      : CkColors.error500.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: isActive
                                            ? CkColors.success500
                                            : CkColors.error500,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      isActive ? 'Activo' : 'Inactivo',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: isActive
                                            ? CkColors.success500
                                            : CkColors.error500,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              description,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: theme.colorScheme.onSurfaceVariant,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),

                    // 3-dot menu
                    PopupMenuButton<String>(
                      icon: Icon(
                        HugeIcons.strokeRoundedMoreVertical,
                        size: 18,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      onSelected: (value) {
                        switch (value) {
                          case 'edit':
                            onEdit();
                          case 'assign':
                            onAssign();
                          case 'usages':
                            onUsages();
                          case 'history':
                            onHistory();
                          case 'delete':
                            onDelete();
                        }
                      },
                      itemBuilder: (ctx) => [
                        _buildPopupItem(
                          'edit',
                          'Editar',
                          HugeIcons.strokeRoundedEdit01,
                          theme.colorScheme.onSurfaceVariant,
                        ),
                        // TODO: Re-enable when resource assignment is ready
                        // _buildPopupItem(
                        //   'assign',
                        //   'Asignar',
                        //   HugeIcons.strokeRoundedUserMultiple,
                        //   theme.colorScheme.primary,
                        // ),
                        _buildPopupItem(
                          'usages',
                          'Uso en reservas',
                          HugeIcons.strokeRoundedBarChart,
                          CkColors.secondary500,
                        ),
                        _buildPopupItem(
                          'history',
                          'Historial',
                          HugeIcons.strokeRoundedTime03,
                          CkColors.info500,
                        ),
                        const PopupMenuDivider(),
                        _buildPopupItem(
                          'delete',
                          'Eliminar',
                          HugeIcons.strokeRoundedDelete01,
                          CkColors.error500,
                        ),
                      ],
                    ),
                  ],
                ),

                // Stock indicator bar (for materials/tracked items)
                if (tracksStock && stock != null) ...[
                  const SizedBox(height: 10),
                  _StockBar(
                    current: stockQty,
                    min: minStockLevel,
                    max: maxStock ?? (minStockLevel * 10).clamp(20, 1000),
                    unit: unit,
                    isLow: isLowStock,
                    isDark: isDark,
                  ),
                ],

                // Bottom row: assignment info + assign button
                const SizedBox(height: 10),
                Row(
                  children: [
                    // Assignment info
                    if (assigneeName.isNotEmpty) ...[
                      Icon(
                        HugeIcons.strokeRoundedUser,
                        size: 13,
                        color: CkColors.info500,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          assigneeName,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CkColors.info500,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ] else ...[
                      Icon(
                        HugeIcons.strokeRoundedUserRemove01,
                        size: 13,
                        color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          'Sin asignar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.5),
                          ),
                        ),
                      ),
                    ],

                    // Compact action buttons
                    // TODO: Re-enable when resource assignment is ready
                    // _CompactActionButton(
                    //   icon: HugeIcons.strokeRoundedUserMultiple,
                    //   label: 'Asignar',
                    //   color: theme.colorScheme.primary,
                    //   onTap: onAssign,
                    // ),
                    // const SizedBox(width: 6),
                    _CompactActionButton(
                      icon: HugeIcons.strokeRoundedTime03,
                      label: 'Historial',
                      color: CkColors.info500,
                      onTap: onHistory,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  PopupMenuItem<String> _buildPopupItem(
    String value,
    String label,
    IconData icon,
    Color color,
  ) {
    return PopupMenuItem<String>(
      value: value,
      height: 40,
      child: Row(
        children: [
          Icon(icon, size: 16, color: color),
          const SizedBox(width: 10),
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Compact Action Button
// ─────────────────────────────────────────────────────────────────────────────
class _CompactActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;
  final VoidCallback onTap;

  const _CompactActionButton({
    required this.icon,
    required this.label,
    required this.color,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: color.withValues(alpha: 0.15)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 12, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stock Progress Bar
// ─────────────────────────────────────────────────────────────────────────────
class _StockBar extends StatelessWidget {
  final int current;
  final int min;
  final int max;
  final String unit;
  final bool isLow;
  final bool isDark;

  const _StockBar({
    required this.current,
    required this.min,
    required this.max,
    required this.unit,
    required this.isLow,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = max > 0 ? (current / max).clamp(0.0, 1.0) : 0.0;

    final barColor = isLow
        ? CkColors.error500
        : progress > 0.6
            ? CkColors.success500
            : CkColors.warning500;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              children: [
                Icon(
                  HugeIcons.strokeRoundedPackage,
                  size: 12,
                  color: barColor,
                ),
                const SizedBox(width: 4),
                Text(
                  unit.isNotEmpty ? '$current $unit' : '$current',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: barColor,
                  ),
                ),
              ],
            ),
            if (isLow)
              Text(
                'Stock bajo',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: CkColors.error500,
                ),
              ),
          ],
        ),
        const SizedBox(height: 4),
        ClipRRect(
          borderRadius: BorderRadius.circular(4),
          child: SizedBox(
            height: 4,
            child: LinearProgressIndicator(
              value: progress,
              backgroundColor: isDark
                  ? theme.colorScheme.surfaceContainerHigh
                  : CkColors.neutral200,
              valueColor: AlwaysStoppedAnimation<Color>(barColor),
            ),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Speed Dial FAB (simplified: 2 options)
// ─────────────────────────────────────────────────────────────────────────────
class _ResourcesSpeedDial extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onToggle;
  final VoidCallback onCreateResource;
  final VoidCallback? onLoadInvoice;

  const _ResourcesSpeedDial({
    required this.isOpen,
    required this.onToggle,
    required this.onCreateResource,
    this.onLoadInvoice,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        AnimatedOpacity(
          opacity: isOpen ? 1.0 : 0.0,
          duration: const Duration(milliseconds: 180),
          child: IgnorePointer(
            ignoring: !isOpen,
            child: AnimatedSlide(
              offset: isOpen ? Offset.zero : const Offset(0, 0.2),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOut,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _DialOption(
                    label: 'Recurso',
                    icon: HugeIcons.strokeRoundedAddSquare,
                    color: CkColors.success500,
                    onTap: onCreateResource,
                  ),
                  const SizedBox(height: 10),
                  _DialOption(
                    label: 'Factura',
                    icon: HugeIcons.strokeRoundedReceiptDollar,
                    color: CkColors.warning500,
                    onTap: onLoadInvoice ?? () {},
                    disabled: onLoadInvoice == null,
                  ),
                  const SizedBox(height: 12),
                ],
              ),
            ),
          ),
        ),
        _GlassSpeedDialButton(isOpen: isOpen, onPressed: onToggle),
      ],
    );
  }
}

class _GlassSpeedDialButton extends StatelessWidget {
  final bool isOpen;
  final VoidCallback onPressed;

  const _GlassSpeedDialButton(
      {required this.isOpen, required this.onPressed});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: CkColors.black12,
            blurRadius: 15,
            spreadRadius: 2,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipOval(
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 15, sigmaY: 15),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  CkColors.neutral0.withValues(alpha: 0.85),
                  CkColors.neutral0.withValues(alpha: 0.45),
                ],
              ),
              border: Border.all(
                color: CkColors.neutral0.withValues(alpha: 0.6),
                width: 1.5,
              ),
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onPressed,
                customBorder: const CircleBorder(),
                child: Center(
                  child: AnimatedRotation(
                    turns: isOpen ? 0.125 : 0,
                    duration: const Duration(milliseconds: 200),
                    child: const Icon(
                      HugeIcons.strokeRoundedAdd01,
                      color: CkColors.primary900,
                      size: 32,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resource Booking Usages Sheet
// ─────────────────────────────────────────────────────────────────────────────
class _ResourceUsagesSheet extends StatefulWidget {
  final Map<String, dynamic> resource;
  final int businessId;

  const _ResourceUsagesSheet({
    required this.resource,
    required this.businessId,
  });

  @override
  State<_ResourceUsagesSheet> createState() => _ResourceUsagesSheetState();
}

class _ResourceUsagesSheetState extends State<_ResourceUsagesSheet> {
  List<Map<String, dynamic>> _usages = [];
  List<Map<String, dynamic>> _recentBookings = [];
  bool _loading = true;
  bool _loadingBookings = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  int get _resourceId => (widget.resource['id'] as num).toInt();

  Future<void> _load() async {
    setState(() => _loading = true);
    try {
      final res = await Supabase.instance.client
          .from('booking_resource_usages')
          .select(
              '*, bookings(id, start_time_utc, status, client:client_id(first_name, last_name))')
          .eq('resource_id', _resourceId)
          .order('created_at', ascending: false);
      if (mounted) {
        setState(() {
          _usages = List<Map<String, dynamic>>.from(res);
          _loading = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadRecentBookings() async {
    if (_recentBookings.isNotEmpty || _loadingBookings) return;
    setState(() => _loadingBookings = true);
    try {
      final res = await Supabase.instance.client
          .from('bookings')
          .select(
              'id, start_time_utc, status, client:client_id(first_name, last_name)')
          .eq('business_id', widget.businessId)
          .order('start_time_utc', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _recentBookings = List<Map<String, dynamic>>.from(res);
          _loadingBookings = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingBookings = false);
    }
  }

  double get _totalRevenue {
    double total = 0;
    for (final u in _usages) {
      if (u['billable'] == true) {
        final qty = (u['quantity'] as num?)?.toDouble() ?? 1;
        final price = (u['unit_price_cents'] as num?)?.toDouble() ?? 0;
        total += qty * price;
      }
    }
    return total;
  }

  Future<void> _addUsage({
    required int bookingId,
    required double quantity,
    required int? unitPriceCents,
    required int? unitCostCents,
    required bool billable,
    required String? notes,
  }) async {
    try {
      final unit = (widget.resource['unit'] as String?)?.trim();
      final row = <String, dynamic>{
        'booking_id': bookingId,
        'business_id': widget.businessId,
        'resource_id': _resourceId,
        'quantity': quantity,
        'billable': billable,
      };
      if (unit != null && unit.isNotEmpty) row['unit'] = unit;
      if (unitPriceCents != null) row['unit_price_cents'] = unitPriceCents;
      if (unitCostCents != null) row['unit_cost_cents'] = unitCostCents;
      if (notes != null && notes.isNotEmpty) row['notes'] = notes;
      await Supabase.instance.client
          .from('booking_resource_usages')
          .insert(row);
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Uso registrado'),
          duration: Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error500,
        ));
      }
    }
  }

  Future<void> _deleteUsage(int usageId) async {
    try {
      await Supabase.instance.client
          .from('booking_resource_usages')
          .delete()
          .eq('id', usageId);
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error500,
        ));
      }
    }
  }

  void _showAddDialog() async {
    await _loadRecentBookings();
    if (!mounted) return;
    showDialog(
      context: context,
      builder: (ctx) => _AddUsageDialog(
        resource: widget.resource,
        bookings: _recentBookings,
        loadingBookings: _loadingBookings,
        onAdd: (bookingId, qty, priceCents, costCents, billable, notes) {
          Navigator.of(ctx).pop();
          _addUsage(
            bookingId: bookingId,
            quantity: qty,
            unitPriceCents: priceCents,
            unitCostCents: costCents,
            billable: billable,
            notes: notes,
          );
        },
      ),
    );
  }

  String _formatDate(dynamic dt) {
    if (dt == null) return '—';
    try {
      final d = DateTime.parse(dt.toString()).toLocal();
      return '${d.day}/${d.month}/${d.year}';
    } catch (_) {
      return dt.toString().substring(0, 10);
    }
  }

  String _clientName(Map<String, dynamic>? booking) {
    if (booking == null) return '—';
    final client = booking['client'] as Map<String, dynamic>?;
    if (client == null) return 'Booking #${booking['id']}';
    final first = (client['first_name'] ?? '').toString();
    final last = (client['last_name'] ?? '').toString();
    final full = '$first $last'.trim();
    return full.isEmpty ? 'Booking #${booking['id']}' : full;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (widget.resource['name'] ?? 'Recurso').toString();
    final unit = (widget.resource['unit'] ?? '').toString();

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.92,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 6),
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Uso en reservaciones',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (_usages.isNotEmpty)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          '${_usages.length} uso${_usages.length != 1 ? 's' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                    const SizedBox(width: 8),
                    TextButton.icon(
                      onPressed: _showAddDialog,
                      icon: const Icon(HugeIcons.strokeRoundedAdd01, size: 18),
                      label: const Text('Agregar'),
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                      ),
                    ),
                  ],
                ),
              ),
              // Revenue banner
              if (_totalRevenue > 0) ...[
                const SizedBox(height: 10),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                        horizontal: 16, vertical: 10),
                    decoration: BoxDecoration(
                      color:
                          CkColors.success500.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                          color: CkColors.success500
                              .withValues(alpha: 0.3)),
                    ),
                    child: Row(
                      children: [
                        const Icon(HugeIcons.strokeRoundedChartIncrease,
                            size: 18, color: CkColors.success600),
                        const SizedBox(width: 8),
                        Text(
                          'Total facturado: \$${(_totalRevenue / 100).toStringAsFixed(2)}',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: CkColors.success600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              const Divider(height: 1),
              // List
              Expanded(
                child: _loading
                    ? const Center(child: CircularProgressIndicator())
                    : _usages.isEmpty
                        ? _buildEmpty(theme)
                        : ListView.separated(
                            controller: scrollController,
                            padding:
                                const EdgeInsets.fromLTRB(16, 12, 16, 32),
                            itemCount: _usages.length,
                            separatorBuilder: (_, i) =>
                                const SizedBox(height: 8),
                            itemBuilder: (context, i) {
                              final u = _usages[i];
                              final booking =
                                  u['bookings'] as Map<String, dynamic>?;
                              final qty =
                                  (u['quantity'] as num?)?.toDouble() ?? 1;
                              final price =
                                  (u['unit_price_cents'] as num?)?.toInt();
                              final billable = u['billable'] == true;
                              final notes =
                                  (u['notes'] as String?)?.trim();
                              final usageId =
                                  (u['id'] as num).toInt();
                              final bookingId =
                                  (u['booking_id'] as num).toInt();

                              return AppCard(
                                padding: const EdgeInsets.all(12),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: theme
                                            .colorScheme.primaryContainer,
                                        borderRadius:
                                            BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        HugeIcons.strokeRoundedCalendar01,
                                        size: 16,
                                        color: theme.colorScheme.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            'Booking #$bookingId · ${_formatDate(booking?['start_time_utc'])}',
                                            style: theme
                                                .textTheme.titleSmall
                                                ?.copyWith(
                                                    fontWeight:
                                                        FontWeight.w700),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            _clientName(booking),
                                            style: theme.textTheme.bodySmall
                                                ?.copyWith(
                                              color: theme.colorScheme
                                                  .onSurfaceVariant,
                                            ),
                                          ),
                                          const SizedBox(height: 4),
                                          Wrap(
                                            spacing: 6,
                                            children: [
                                              AppBadge.secondary(
                                                unit.isNotEmpty
                                                    ? '${qty % 1 == 0 ? qty.toInt() : qty} $unit'
                                                    : 'x${qty % 1 == 0 ? qty.toInt() : qty}',
                                              ),
                                              if (price != null)
                                                AppBadge.outline(
                                                  '\$${(price / 100).toStringAsFixed(2)}/u',
                                                ),
                                              if (price != null)
                                                AppBadge.outline(
                                                  'Total: \$${(qty * price / 100).toStringAsFixed(2)}',
                                                ),
                                              if (!billable)
                                                AppBadge.destructive(
                                                    'No facturable'),
                                            ],
                                          ),
                                          if (notes != null &&
                                              notes.isNotEmpty) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              notes,
                                              style: theme
                                                  .textTheme.bodySmall
                                                  ?.copyWith(
                                                color: theme.colorScheme
                                                    .onSurfaceVariant,
                                                fontStyle: FontStyle.italic,
                                              ),
                                              maxLines: 2,
                                              overflow:
                                                  TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    IconButton(
                                      onPressed: () async {
                                        final confirmed =
                                            await showDialog<bool>(
                                          context: context,
                                          builder: (ctx) => AlertDialog(
                                            title:
                                                const Text('Eliminar uso'),
                                            content: const Text(
                                                'Eliminar este registro?'),
                                            actions: [
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.of(ctx)
                                                        .pop(false),
                                                child: const Text(
                                                    'Cancelar'),
                                              ),
                                              TextButton(
                                                onPressed: () =>
                                                    Navigator.of(ctx)
                                                        .pop(true),
                                                child: const Text(
                                                    'Eliminar',
                                                    style: TextStyle(
                                                        color: CkColors.error500)),
                                              ),
                                            ],
                                          ),
                                        );
                                        if (confirmed == true) {
                                          await _deleteUsage(usageId);
                                        }
                                      },
                                      icon: Icon(
                                        HugeIcons.strokeRoundedDelete01,
                                        size: 18,
                                        color: theme.colorScheme.error,
                                      ),
                                      constraints: const BoxConstraints(
                                          minWidth: 32, minHeight: 32),
                                      padding: EdgeInsets.zero,
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmpty(ThemeData theme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(HugeIcons.strokeRoundedCalendar01,
                size: 48, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: 12),
            Text(
              'Sin usos registrados',
              style: theme.textTheme.titleSmall
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 6),
            Text(
              'Vincula este recurso a reservaciones\ncon el boton "Agregar".',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Add Usage Dialog
// ─────────────────────────────────────────────────────────────────────────────
class _AddUsageDialog extends StatefulWidget {
  final Map<String, dynamic> resource;
  final List<Map<String, dynamic>> bookings;
  final bool loadingBookings;
  final void Function(int bookingId, double quantity, int? unitPriceCents,
      int? unitCostCents, bool billable, String? notes) onAdd;

  const _AddUsageDialog({
    required this.resource,
    required this.bookings,
    required this.loadingBookings,
    required this.onAdd,
  });

  @override
  State<_AddUsageDialog> createState() => _AddUsageDialogState();
}

class _AddUsageDialogState extends State<_AddUsageDialog> {
  int? _selectedBookingId;
  final _quantityCtrl = TextEditingController(text: '1');
  final _priceCtrl = TextEditingController();
  final _costCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  bool _billable = true;
  bool _prefilled = false;

  @override
  void dispose() {
    _quantityCtrl.dispose();
    _priceCtrl.dispose();
    _costCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  String _bookingLabel(Map<String, dynamic> b) {
    final client = b['client'] as Map<String, dynamic>?;
    final name = client != null
        ? '${client['first_name'] ?? ''} ${client['last_name'] ?? ''}'.trim()
        : '';
    final dt = b['start_time_utc'];
    String dateStr = '';
    if (dt != null) {
      try {
        final d = DateTime.parse(dt.toString()).toLocal();
        dateStr = '${d.day}/${d.month}/${d.year}';
      } catch (_) {}
    }
    final id = b['id'];
    return '#$id${name.isNotEmpty ? ' · $name' : ''}${dateStr.isNotEmpty ? ' · $dateStr' : ''}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Pre-fill price/cost from resource defaults once
    if (!_prefilled) {
      _prefilled = true;
      final defaultPrice =
          (widget.resource['unit_price_cents'] as num?)?.toInt();
      final defaultCost =
          (widget.resource['unit_cost_cents'] as num?)?.toInt();
      if (defaultPrice != null) {
        _priceCtrl.text = (defaultPrice / 100).toStringAsFixed(2);
      }
      if (defaultCost != null) {
        _costCtrl.text = (defaultCost / 100).toStringAsFixed(2);
      }
    }

    return AlertDialog(
      title: const Text('Agregar uso'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Reservacion',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            if (widget.loadingBookings)
              const LinearProgressIndicator()
            else if (widget.bookings.isEmpty)
              Text('Sin reservaciones encontradas',
                  style: theme.textTheme.bodySmall)
            else
              DropdownButtonFormField<int>(
                initialValue: _selectedBookingId,
                hint: const Text('Seleccionar'),
                isExpanded: true,
                onChanged: (v) => setState(() => _selectedBookingId = v),
                items: widget.bookings.map((b) {
                  final id = (b['id'] as num).toInt();
                  return DropdownMenuItem(
                    value: id,
                    child: Text(
                      _bookingLabel(b),
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 13),
                    ),
                  );
                }).toList(),
              ),
            const SizedBox(height: 14),
            Text('Cantidad',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _quantityCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                hintText: '1',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            Text('Precio unitario (\$)',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _priceCtrl,
              keyboardType:
                  const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                hintText: '0.00',
                isDense: true,
                border: OutlineInputBorder(),
                prefixText: '\$',
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: Text('Facturable',
                      style: theme.textTheme.labelMedium
                          ?.copyWith(fontWeight: FontWeight.w600)),
                ),
                Switch(
                  value: _billable,
                  onChanged: (v) => setState(() => _billable = v),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text('Notas (opcional)',
                style: theme.textTheme.labelMedium
                    ?.copyWith(fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            TextFormField(
              controller: _notesCtrl,
              maxLines: 2,
              decoration: const InputDecoration(
                hintText: 'Ej: usado en instalacion...',
                isDense: true,
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _selectedBookingId == null
              ? null
              : () {
                  final qty =
                      double.tryParse(_quantityCtrl.text) ?? 1;
                  final price = _priceCtrl.text.trim().isEmpty
                      ? null
                      : ((double.tryParse(_priceCtrl.text) ?? 0) * 100)
                          .round();
                  final cost = _costCtrl.text.trim().isEmpty
                      ? null
                      : ((double.tryParse(_costCtrl.text) ?? 0) * 100)
                          .round();
                  final notes = _notesCtrl.text.trim().isEmpty
                      ? null
                      : _notesCtrl.text.trim();
                  widget.onAdd(
                    _selectedBookingId!,
                    qty,
                    price,
                    cost,
                    _billable,
                    notes,
                  );
                },
          child: const Text('Agregar'),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Resource History Sheet — Actividad + Stock
// ─────────────────────────────────────────────────────────────────────────────
class _ResourceHistorySheet extends StatefulWidget {
  final Map<String, dynamic> resource;
  final int businessId;

  const _ResourceHistorySheet({
    required this.resource,
    required this.businessId,
  });

  @override
  State<_ResourceHistorySheet> createState() => _ResourceHistorySheetState();
}

class _ResourceHistorySheetState extends State<_ResourceHistorySheet>
    with SingleTickerProviderStateMixin {
  late TabController _tabCtrl;
  List<Map<String, dynamic>> _activityLogs = [];
  List<Map<String, dynamic>> _stockMovements = [];
  bool _loadingActivity = true;
  bool _loadingStock = true;
  bool _logging = false;

  int get _resourceId => (widget.resource['id'] as num).toInt();

  bool get _tracksStock => widget.resource['track_stock'] == true;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _loadActivity();
    _loadStockMovements();
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadActivity() async {
    setState(() => _loadingActivity = true);
    try {
      final res = await Supabase.instance.client
          .from('resource_usage_logs')
          .select('*')
          .eq('resource_id', _resourceId)
          .order('created_at', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _activityLogs = List<Map<String, dynamic>>.from(res);
          _loadingActivity = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingActivity = false);
    }
  }

  Future<void> _loadStockMovements() async {
    setState(() => _loadingStock = true);
    try {
      final res = await Supabase.instance.client
          .from('resource_stock_movements')
          .select('*')
          .eq('resource_id', _resourceId)
          .order('created_at', ascending: false)
          .limit(50);
      if (mounted) {
        setState(() {
          _stockMovements = List<Map<String, dynamic>>.from(res);
          _loadingStock = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingStock = false);
    }
  }

  Future<void> _logAction(String action, {String? notes}) async {
    setState(() => _logging = true);
    try {
      await Supabase.instance.client.from('resource_usage_logs').insert({
        'business_id': widget.businessId,
        'resource_id': _resourceId,
        'action': action,
        if (notes != null && notes.isNotEmpty) 'notes': notes,
      });
      await _loadActivity();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              action == 'check_in' ? 'Check-in registrado' : 'Check-out registrado'),
          duration: const Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error500,
        ));
      }
    } finally {
      if (mounted) setState(() => _logging = false);
    }
  }

  Future<void> _adjustStock(int delta, {String? reason}) async {
    try {
      // 1. Compute new stock
      final current =
          (widget.resource['stock_quantity'] as num?)?.toInt() ?? 0;
      final newStock = current + delta;
      if (newStock < 0) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Stock insuficiente'),
            backgroundColor: CkColors.error500,
          ));
        }
        return;
      }
      // 2. Update resource stock
      await Supabase.instance.client
          .from('resources')
          .update({'stock_quantity': newStock, 'track_stock': true})
          .eq('id', _resourceId);
      // 3. Insert movement
      await Supabase.instance.client
          .from('resource_stock_movements')
          .insert({
        'business_id': widget.businessId,
        'resource_id': _resourceId,
        'delta_quantity': delta,
        if (reason != null && reason.isNotEmpty) 'reason': reason,
      });
      // 4. Update local resource map so stock shows correctly
      widget.resource['stock_quantity'] = newStock;
      widget.resource['track_stock'] = true;
      await _loadStockMovements();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(
              delta > 0 ? 'Entrada: +$delta' : 'Salida: $delta'),
          duration: const Duration(seconds: 2),
        ));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error: $e'),
          backgroundColor: CkColors.error500,
        ));
      }
    }
  }

  void _showStockAdjustDialog(bool isEntry) {
    showDialog(
      context: context,
      builder: (ctx) => _StockAdjustDialog(
        isEntry: isEntry,
        unit: (widget.resource['unit'] ?? '').toString(),
        onConfirm: (qty, reason) {
          Navigator.of(ctx).pop();
          _adjustStock(isEntry ? qty : -qty, reason: reason);
        },
      ),
    );
  }

  String _formatDate(dynamic dt) {
    if (dt == null) return '—';
    try {
      final d = DateTime.parse(dt.toString()).toLocal();
      final months = [
        'Ene','Feb','Mar','Abr','May','Jun',
        'Jul','Ago','Sep','Oct','Nov','Dic',
      ];
      final h = d.hour.toString().padLeft(2, '0');
      final m = d.minute.toString().padLeft(2, '0');
      return '${d.day} ${months[d.month - 1]} · $h:$m';
    } catch (_) {
      return dt.toString().substring(0, 10);
    }
  }

  IconData _actionIcon(String action) {
    switch (action) {
      case 'check_in': return HugeIcons.strokeRoundedLogin01;
      case 'check_out': return HugeIcons.strokeRoundedLogout01;
      case 'assign': return HugeIcons.strokeRoundedLink01;
      case 'unassign': return HugeIcons.strokeRoundedLink01;
      default: return HugeIcons.strokeRoundedTime03;
    }
  }

  Color _actionColor(String action) {
    switch (action) {
      case 'check_in': return CkColors.success500;
      case 'check_out': return CkColors.warning500;
      case 'assign': return CkColors.info500;
      case 'unassign': return CkColors.neutral500;
      default: return CkColors.secondary500;
    }
  }

  String _actionLabel(String action) {
    switch (action) {
      case 'check_in': return 'Check-in';
      case 'check_out': return 'Check-out';
      case 'assign': return 'Asignado';
      case 'unassign': return 'Desasignado';
      default: return action;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final name = (widget.resource['name'] ?? 'Recurso').toString();
    final unit = (widget.resource['unit'] ?? '').toString();

    return DraggableScrollableSheet(
      initialChildSize: 0.8,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (context, scrollController) {
        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.surface,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Handle
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(top: 12, bottom: 4),
                  child: Container(
                    width: 40, height: 4,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.outlineVariant,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
              ),
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 4, 20, 0),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(name,
                              style: theme.textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Historial de actividad',
                              style: theme.textTheme.bodySmall?.copyWith(
                                  color: theme.colorScheme.onSurfaceVariant)),
                        ],
                      ),
                    ),
                    // Stock chip
                    if (_tracksStock)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: theme.colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          'Stock: ${widget.resource['stock_quantity'] ?? 0}${unit.isNotEmpty ? ' $unit' : ''}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: theme.colorScheme.onPrimaryContainer,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              // Action buttons
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // Check-in
                    _HistActionBtn(
                      label: 'Check-in',
                      icon: HugeIcons.strokeRoundedLogin01,
                      color: CkColors.success500,
                      loading: _logging,
                      onTap: () => _logAction('check_in'),
                    ),
                    // Check-out
                    _HistActionBtn(
                      label: 'Check-out',
                      icon: HugeIcons.strokeRoundedLogout01,
                      color: CkColors.warning500,
                      loading: _logging,
                      onTap: () => _logAction('check_out'),
                    ),
                    // Stock entry
                    if (_tracksStock)
                      _HistActionBtn(
                        label: 'Entrada',
                        icon: HugeIcons.strokeRoundedAddCircle,
                        color: CkColors.info500,
                        onTap: () => _showStockAdjustDialog(true),
                      ),
                    // Stock exit
                    if (_tracksStock)
                      _HistActionBtn(
                        label: 'Salida',
                        icon: HugeIcons.strokeRoundedRemoveCircle,
                        color: CkColors.error500,
                        onTap: () => _showStockAdjustDialog(false),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              // Tabs
              TabBar(
                controller: _tabCtrl,
                labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700, fontSize: 13),
                unselectedLabelStyle:
                    const TextStyle(fontWeight: FontWeight.w500, fontSize: 13),
                indicatorSize: TabBarIndicatorSize.tab,
                tabs: const [
                  Tab(text: 'Actividad'),
                  Tab(text: 'Stock'),
                ],
              ),
              const Divider(height: 1),
              Expanded(
                child: TabBarView(
                  controller: _tabCtrl,
                  children: [
                    // ── Tab 1: Activity logs
                    _loadingActivity
                        ? const Center(child: CircularProgressIndicator())
                        : _activityLogs.isEmpty
                            ? _buildEmptyTab(theme, 'Sin actividad registrada')
                            : ListView.separated(
                                controller: scrollController,
                                padding: const EdgeInsets.fromLTRB(
                                    16, 12, 16, 32),
                                itemCount: _activityLogs.length,
                                separatorBuilder: (_, i) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, i) {
                                  final log = _activityLogs[i];
                                  final action =
                                      (log['action'] ?? 'unknown')
                                          .toString();
                                  final notes =
                                      (log['notes'] as String?)?.trim();
                                  return _LogRow(
                                    icon: _actionIcon(action),
                                    color: _actionColor(action),
                                    title: _actionLabel(action),
                                    subtitle: notes,
                                    date: _formatDate(log['created_at']),
                                  );
                                },
                              ),

                    // ── Tab 2: Stock movements
                    _loadingStock
                        ? const Center(child: CircularProgressIndicator())
                        : _stockMovements.isEmpty
                            ? _buildEmptyTab(
                                theme, 'Sin movimientos de stock')
                            : ListView.separated(
                                padding: const EdgeInsets.fromLTRB(
                                    16, 12, 16, 32),
                                itemCount: _stockMovements.length,
                                separatorBuilder: (_, i) =>
                                    const SizedBox(height: 8),
                                itemBuilder: (context, i) {
                                  final mv = _stockMovements[i];
                                  final delta =
                                      (mv['delta_quantity'] as num?)
                                              ?.toInt() ??
                                          0;
                                  final reason =
                                      (mv['reason'] as String?)?.trim();
                                  final isPositive = delta > 0;
                                  return _LogRow(
                                    icon: isPositive
                                        ? HugeIcons.strokeRoundedAddCircle
                                        : Icons
                                            .remove_circle_outline_rounded,
                                    color: isPositive
                                        ? CkColors.success500
                                        : CkColors.error500,
                                    title: isPositive
                                        ? '+$delta${unit.isNotEmpty ? ' $unit' : ''}'
                                        : '$delta${unit.isNotEmpty ? ' $unit' : ''}',
                                    subtitle: reason,
                                    date: _formatDate(mv['created_at']),
                                  );
                                },
                              ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildEmptyTab(ThemeData theme, String msg) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(HugeIcons.strokeRoundedTime03,
              size: 40, color: theme.colorScheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(msg,
              style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant)),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Log Row
// ─────────────────────────────────────────────────────────────────────────────
class _LogRow extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String? subtitle;
  final String date;

  const _LogRow({
    required this.icon,
    required this.color,
    required this.title,
    required this.date,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Container(
          width: 34, height: 34,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 16, color: color),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.w700)),
              if (subtitle != null && subtitle!.isNotEmpty)
                Text(subtitle!,
                    style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
            ],
          ),
        ),
        Text(date,
            style: theme.textTheme.bodySmall
                ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// History Action Button
// ─────────────────────────────────────────────────────────────────────────────
class _HistActionBtn extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool loading;

  const _HistActionBtn({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.loading = false,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: AnimatedOpacity(
        opacity: loading ? 0.5 : 1.0,
        duration: const Duration(milliseconds: 150),
        child: Container(
          padding:
              const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.10),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: color.withValues(alpha: 0.30)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: color),
              const SizedBox(width: 5),
              Text(label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: color,
                  )),
            ],
          ),
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Stock Adjust Dialog
// ─────────────────────────────────────────────────────────────────────────────
class _StockAdjustDialog extends StatefulWidget {
  final bool isEntry;
  final String unit;
  final void Function(int qty, String? reason) onConfirm;

  const _StockAdjustDialog({
    required this.isEntry,
    required this.unit,
    required this.onConfirm,
  });

  @override
  State<_StockAdjustDialog> createState() => _StockAdjustDialogState();
}

class _StockAdjustDialogState extends State<_StockAdjustDialog> {
  final _qtyCtrl = TextEditingController(text: '1');
  final _reasonCtrl = TextEditingController();

  @override
  void dispose() {
    _qtyCtrl.dispose();
    _reasonCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = widget.isEntry
        ? CkColors.info500
        : CkColors.error500;
    final title =
        widget.isEntry ? 'Registrar entrada' : 'Registrar salida';

    return AlertDialog(
      title: Row(
        children: [
          Icon(
            widget.isEntry
                ? HugeIcons.strokeRoundedAddCircle
                : HugeIcons.strokeRoundedRemoveCircle,
            color: color,
            size: 20,
          ),
          const SizedBox(width: 8),
          Text(title),
        ],
      ),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Cantidad${widget.unit.isNotEmpty ? ' (${widget.unit})' : ''}',
              style: theme.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextFormField(
            controller: _qtyCtrl,
            keyboardType: TextInputType.number,
            autofocus: true,
            decoration: const InputDecoration(
              hintText: '1',
              isDense: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          Text('Motivo (opcional)',
              style: theme.textTheme.labelMedium
                  ?.copyWith(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextFormField(
            controller: _reasonCtrl,
            decoration: InputDecoration(
              hintText: widget.isEntry
                  ? 'Ej: compra proveedor...'
                  : 'Ej: usado en obra...',
              isDense: true,
              border: const OutlineInputBorder(),
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: color),
          onPressed: () {
            final qty = int.tryParse(_qtyCtrl.text) ?? 1;
            if (qty <= 0) return;
            widget.onConfirm(
              qty,
              _reasonCtrl.text.trim().isEmpty
                  ? null
                  : _reasonCtrl.text.trim(),
            );
          },
          child: Text(widget.isEntry ? 'Agregar' : 'Descontar'),
        ),
      ],
    );
  }
}

class _DialOption extends StatelessWidget {
  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool disabled;

  const _DialOption({
    required this.label,
    required this.icon,
    required this.color,
    required this.onTap,
    this.disabled = false,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveColor = disabled ? CkColors.neutral500 : color;
    return GestureDetector(
      onTap: disabled ? null : onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding:
                const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.08),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Text(
              label,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: effectiveColor,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: effectiveColor,
              shape: BoxShape.circle,
              boxShadow: disabled
                  ? null
                  : [
                      BoxShadow(
                        color: effectiveColor.withValues(alpha: 0.35),
                        blurRadius: 10,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Icon(icon, color: CkColors.neutral0, size: 20),
          ),
        ],
      ),
    );
  }
}
