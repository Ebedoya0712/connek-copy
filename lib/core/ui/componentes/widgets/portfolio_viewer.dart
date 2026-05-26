import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/core/models/portfolio_project.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class PortfolioViewer extends ConsumerStatefulWidget {
  final List<PortfolioProject> projects;
  final int initialIndex;
  final String Function(String) resolveUrl;
  final int? businessId;
  final String? businessName;

  const PortfolioViewer({
    super.key,
    required this.projects,
    required this.resolveUrl,
    this.initialIndex = 0,
    this.businessId,
    this.businessName,
  });

  static void show(
    BuildContext context, {
    required List<PortfolioProject> projects,
    required String Function(String) resolveUrl,
    int initialIndex = 0,
    int? businessId,
    String? businessName,
  }) {
    Navigator.of(context).push(PageRouteBuilder(
      opaque: true,
      pageBuilder: (_, __, ___) => PortfolioViewer(
        projects: projects,
        resolveUrl: resolveUrl,
        initialIndex: initialIndex,
        businessId: businessId,
        businessName: businessName,
      ),
      transitionsBuilder: (_, anim, __, child) =>
          FadeTransition(opacity: anim, child: child),
      transitionDuration: const Duration(milliseconds: 200),
    ));
  }

  @override
  ConsumerState<PortfolioViewer> createState() => _PortfolioViewerState();
}

class _PortfolioViewerState extends ConsumerState<PortfolioViewer> {
  late PageController _verticalCtrl;
  late List<PageController> _horizontalCtrls;
  late List<int> _mediaIndices;
  int _currentProject = 0;
  bool _contacting = false;

  @override
  void initState() {
    super.initState();
    _currentProject = widget.initialIndex;
    _verticalCtrl = PageController(initialPage: widget.initialIndex);
    _horizontalCtrls =
        List.generate(widget.projects.length, (_) => PageController());
    _mediaIndices = List.filled(widget.projects.length, 0);
  }

  @override
  void dispose() {
    _verticalCtrl.dispose();
    for (final c in _horizontalCtrls) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _contact() async {
    final bizId = widget.businessId;
    if (bizId == null) return;

    setState(() => _contacting = true);
    try {
      final accounts = ref.read(accountsProvider).valueOrNull;
      final myClientId = accounts?.clientId;
      if (myClientId == null) {
        setState(() => _contacting = false);
        return;
      }

      final row = await Supabase.instance.client
          .from('business')
          .select('owner_client_id, name')
          .eq('id', bizId)
          .single();

      final ownerClientId =
          (row['owner_client_id'] as num?)?.toInt() ?? myClientId;
      final bizName =
          widget.businessName ?? row['name']?.toString() ?? '';

      final convId =
          await ref.read(chatProvider.notifier).getOrCreateConversation(
                client1: myClientId,
                client2: ownerClientId,
                business1: accounts?.businessId,
                business2: bizId,
              );

      if (convId != null && mounted) {
        Navigator.pop(context);
        context.push('/chats/$convId', extra: bizName);
      }
    } catch (_) {
    } finally {
      if (mounted) setState(() => _contacting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      body: Stack(
        children: [
          PageView.builder(
            controller: _verticalCtrl,
            scrollDirection: Axis.vertical,
            itemCount: widget.projects.length,
            onPageChanged: (i) => setState(() => _currentProject = i),
            itemBuilder: (context, projectIndex) {
              final project = widget.projects[projectIndex];
              return Stack(
                children: [
                  PageView.builder(
                    controller: _horizontalCtrls[projectIndex],
                    itemCount: project.media.length,
                    onPageChanged: (i) =>
                        setState(() => _mediaIndices[projectIndex] = i),
                    itemBuilder: (context, mediaIndex) {
                      final url =
                          widget.resolveUrl(project.media[mediaIndex]);
                      return InteractiveViewer(
                        minScale: 0.5,
                        maxScale: 5.0,
                        child: CachedNetworkImage(
                          imageUrl: url,
                          fit: BoxFit.contain,
                          placeholder: (_, _) => const Center(
                            child: CircularProgressIndicator(
                              color: CkColors.white54,
                              strokeWidth: 2,
                            ),
                          ),
                          errorWidget: (_, _, _) => const Center(
                            child: Icon(
                              HugeIcons.strokeRoundedImageNotFound01,
                              color: CkColors.white54,
                              size: 48,
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    child: _buildBottomOverlay(project, projectIndex),
                  ),
                ],
              );
            },
          ),
          // Top bar
          Positioned(
            top: MediaQuery.of(context).padding.top + 8,
            left: 12,
            right: 12,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                GestureDetector(
                  onTap: () => Navigator.pop(context),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: const BoxDecoration(
                      color: CkColors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedArrowLeft01,
                      color: CkColors.neutral0,
                      size: 20,
                    ),
                  ),
                ),
                if (widget.projects.length > 1)
                  Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 5),
                    decoration: BoxDecoration(
                      color: CkColors.black54,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '${_currentProject + 1} / ${widget.projects.length}',
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomOverlay(PortfolioProject project, int projectIndex) {
    final mediaCount = project.media.length;
    final currentMedia = _mediaIndices[projectIndex];
    final hasTitle = project.title?.isNotEmpty ?? false;
    final hasDesc = project.description?.isNotEmpty ?? false;
    final showContact = widget.businessId != null;

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [CkColors.black87, Colors.transparent],
          stops: [0.0, 0.85],
        ),
      ),
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 32,
        bottom: MediaQuery.of(context).padding.bottom + 16,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (mediaCount > 1)
            Center(
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: List.generate(
                  mediaCount,
                  (i) => AnimatedContainer(
                    duration: const Duration(milliseconds: 200),
                    margin: const EdgeInsets.symmetric(horizontal: 3),
                    width: i == currentMedia ? 20 : 6,
                    height: 6,
                    decoration: BoxDecoration(
                      color: i == currentMedia
                          ? CkColors.neutral0
                          : CkColors.white38,
                      borderRadius: BorderRadius.circular(3),
                    ),
                  ),
                ),
              ),
            ),
          if (hasTitle || hasDesc) const SizedBox(height: 12),
          if (hasTitle)
            Text(
              project.title!,
              style: const TextStyle(
                color: CkColors.neutral0,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
          if (hasDesc) ...[
            const SizedBox(height: 4),
            Text(
              project.description!,
              style: const TextStyle(
                color: CkColors.white70,
                fontSize: 14,
                height: 1.4,
              ),
            ),
          ],
          if (showContact) ...[
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _contacting ? null : _contact,
                icon: _contacting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: CkColors.neutral0),
                      )
                    : const Icon(HugeIcons.strokeRoundedMessage01,
                        size: 18),
                label: Text(_contacting ? 'Conectando...' : 'Contactar'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  textStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 15,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
