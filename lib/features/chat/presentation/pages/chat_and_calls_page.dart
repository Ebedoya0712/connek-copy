import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/models/accounts_model.dart';
import '../../../../features/auth/providers/accounts_provider.dart';
import '../../../../core/ui/componentes/widgets/notification_bell.dart';
import 'chat_chats_page.dart';
import '../../../call/presentation/pages/call_history_page.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ChatAndCallsPage extends ConsumerStatefulWidget {
  const ChatAndCallsPage({super.key});

  @override
  ConsumerState<ChatAndCallsPage> createState() => _ChatAndCallsPageState();
}

class _ChatAndCallsPageState extends ConsumerState<ChatAndCallsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabCtrl;
  // Tracks how far the user has scrolled the inner list. The title shrinks
  // proportionally as it grows, so once we cross [_kShrinkDistance] pixels
  // it has shed [_kShrinkAmount] from its base size.
  double _scrollOffset = 0;
  static const double _kShrinkDistance = 80;
  static const double _kShrinkAmount = 20;
  static const double _kBaseTitleSize = 40;

  @override
  void initState() {
    super.initState();
    _tabCtrl = TabController(length: 2, vsync: this);
    _tabCtrl.addListener(() {
      if (!_tabCtrl.indexIsChanging) setState(() {});
    });
  }

  @override
  void dispose() {
    _tabCtrl.dispose();
    super.dispose();
  }

  double get _titleSize {
    final t = (_scrollOffset / _kShrinkDistance).clamp(0.0, 1.0);
    return _kBaseTitleSize - _kShrinkAmount * t;
  }

  bool _onScroll(ScrollNotification n) {
    if (n.depth != 0) return false; // only the outermost scroll
    final off = n.metrics.pixels.clamp(0.0, _kShrinkDistance);
    if ((off - _scrollOffset).abs() < 0.5) return false;
    setState(() => _scrollOffset = off);
    return false;
  }

  /// Atrás robusto: pop si hay stack, si no, navega al home según modo.
  void _handleBack(BuildContext context, WidgetRef ref) {
    if (context.canPop()) {
      context.pop();
      return;
    }
    final account = ref.read(activeAccountProvider);
    if (account is EmployeeActiveAccount) {
      context.go('/employee');
    } else if (account is BusinessActiveAccount) {
      context.go('/business');
    } else {
      context.go('/client/overview');
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final idx = _tabCtrl.index;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;

    return Material(
      color: bg,
      // Wrap the header in a SafeArea so the title + back arrow sit below
      // the status bar / Dynamic Island. We only want the top inset; the
      // bottom of the page is handled by the global navigation bar.
      child: SafeArea(
        top: true,
        bottom: false,
        child: Column(
          children: [
            // ── Header: back + title + segment ────────────────────────
            // 46 = 6 base + 40 extra requested so the title sits well clear
            // of the notch / Dynamic Island.
            Padding(
              padding: const EdgeInsets.fromLTRB(6, 46, 14, 4),
              child: Row(
                children: [
                  // Back
                  GestureDetector(
                    onTap: () => _handleBack(context, ref),
                    child: Padding(
                      padding: const EdgeInsets.all(8),
                      child: Icon(
                        HugeIcons.strokeRoundedArrowLeft01,
                        size: 20,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                  ),
                  const SizedBox(width: 2),
                  // The title gets bigger on initial render (40) and shrinks
                  // smoothly to 20 as the user scrolls the list — a soft
                  // "collapsing" header without committing to a SliverAppBar.
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 200),
                    child: AnimatedDefaultTextStyle(
                      key: ValueKey(idx),
                      duration: const Duration(milliseconds: 180),
                      curve: Curves.easeOut,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: _titleSize,
                        fontWeight: FontWeight.w800,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                        height: 1.0,
                      ),
                      child: Text(idx == 0 ? 'Chats' : 'Llamadas'),
                    ),
                  ),
                  const Spacer(),
                  const NotificationBell(size: 26),
                  const SizedBox(width: 6),
                  // Segment pills
                  _MiniSegment(
                    selected: idx,
                    isDark: isDark,
                    onChanged: (i) => _tabCtrl.animateTo(i),
                  ),
                ],
              ),
            ),

            // ── Content ───────────────────────────────────────────────
            Expanded(
              child: NotificationListener<ScrollNotification>(
                onNotification: _onScroll,
                child: TabBarView(
                  controller: _tabCtrl,
                  children: const [
                    ChatChats(isEmbedded: true),
                    CallHistoryPage(isEmbedded: true),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Mini iOS segment — compact, same line as title
// ─────────────────────────────────────────────────────────────────────────────

class _MiniSegment extends StatelessWidget {
  final int selected;
  final bool isDark;
  final ValueChanged<int> onChanged;

  const _MiniSegment({
    required this.selected,
    required this.isDark,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final activeColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final inactiveColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.45)
        : CkColors.black45;

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _seg(
          0,
          HugeIcons.strokeRoundedMessage01,
          selected == 0,
          activeColor,
          inactiveColor,
        ),
        const SizedBox(width: 6),
        _seg(
          1,
          HugeIcons.strokeRoundedCall,
          selected == 1,
          activeColor,
          inactiveColor,
        ),
      ],
    );
  }

  Widget _seg(
    int i,
    IconData icon,
    bool active,
    Color activeC,
    Color inactiveC,
  ) {
    return GestureDetector(
      onTap: () => onChanged(i),
      behavior: HitTestBehavior.opaque,
      child: SizedBox(
        width: 42,
        height: 42,
        child: Center(
          child: Icon(
            icon,
            size: 26,
            color: active ? activeC : inactiveC,
          ),
        ),
      ),
    );
  }
}
