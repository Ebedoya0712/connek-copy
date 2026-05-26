part of '../../business_public_profile_page.dart';

// ── Owner FAB container — tracks tab changes independently ───────────────────
class _OwnerFabContainer extends StatefulWidget {
  final TabController tabController;
  final int businessId;
  const _OwnerFabContainer({required this.tabController, required this.businessId});

  @override
  State<_OwnerFabContainer> createState() => _OwnerFabContainerState();
}

class _OwnerFabContainerState extends State<_OwnerFabContainer> {
  late int _tabIndex;

  @override
  void initState() {
    super.initState();
    _tabIndex = widget.tabController.index;
    widget.tabController.addListener(_onTabChange);
  }

  void _onTabChange() {
    final i = widget.tabController.index;
    if (i != _tabIndex) setState(() => _tabIndex = i);
  }

  @override
  void dispose() {
    widget.tabController.removeListener(_onTabChange);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_tabIndex == 3) return const SizedBox.shrink();
    return _OwnerCreateFab(tabIndex: _tabIndex, businessId: widget.businessId);
  }
}

// ── Owner create FAB ──────────────────────────────────────────────────────────
class _OwnerCreateFab extends StatelessWidget {
  final int tabIndex;
  final int businessId;

  const _OwnerCreateFab({required this.tabIndex, required this.businessId});

  static const _labels = ['Crear Servicio', 'Agregar Fotos', 'Crear Evento'];
  static const _icons = [
    HugeIcons.strokeRoundedAdd01,
    HugeIcons.strokeRoundedImageAdd01,
    HugeIcons.strokeRoundedCalendar01,
  ];

  void _handleTap(BuildContext context) {
    switch (tabIndex) {
      case 0:
        Navigator.push(
          context,
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => const BusinessServiceSheet(),
          ),
        );
      case 1:
        Navigator.push(
          context,
          MaterialPageRoute(
            fullscreenDialog: true,
            builder: (_) => const BusinessSheetCreatePortfolio(),
          ),
        );
      case 2:
        showCreateEventSheet(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = _labels[tabIndex];
    final icon  = _icons[tabIndex];

    return GestureDetector(
      onTap: () => _handleTap(context),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.primary500, CkColors.primary700],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(50),
          boxShadow: [
            BoxShadow(
              color: CkColors.primary500.withValues(alpha: 0.4),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, color: CkColors.neutral0, size: 18),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                color: CkColors.neutral0,
                fontWeight: FontWeight.w600,
                fontSize: 14,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
