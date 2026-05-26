import 'package:flutter/material.dart';

import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// A reusable bottom-sheet shell with:
///  - Rounded top corners, drag handle
///  - Optional image header (only rendered when [imageUrl] is provided)
///  - Scrollable body content
///  - Fixed bottom action bar with top shadow
///
/// Uses [DraggableScrollableSheet] so the sheet always positions correctly
/// within the available navigator space — no overlap with app bars or status
/// bars, regardless of whether the caller passes useSafeArea / useRootNavigator.
class DetailsSheet extends StatelessWidget {
  final String? imageUrl;
  final Widget body;
  final Widget bottomActions;

  const DetailsSheet({
    super.key,
    this.imageUrl,
    required this.body,
    required this.bottomActions,
  });

  @override
  Widget build(BuildContext context) {
    final hasImage = imageUrl != null && imageUrl!.isNotEmpty;

    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: hasImage ? 0.92 : 0.85,
      maxChildSize: 0.95,
      minChildSize: 0.4,
      builder: (context, scrollController) {
        final theme = ShadTheme.of(context);

        return Container(
          decoration: BoxDecoration(
            color: theme.colorScheme.background,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(30)),
          ),
          child: Column(
            children: [
              // Scrollable content — image now goes edge-to-edge at the top
              Expanded(
                child: hasImage
                    ? _buildWithImage(theme, scrollController)
                    : _buildWithoutImage(scrollController),
              ),

              // Bottom action bar
              Container(
                padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
                decoration: BoxDecoration(
                  color: theme.colorScheme.background,
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, -5),
                    ),
                  ],
                  border: Border(
                    top: BorderSide(color: theme.colorScheme.border),
                  ),
                ),
                child: bottomActions,
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildWithImage(
      ShadThemeData theme, ScrollController scrollController) {
    return CustomScrollView(
      controller: scrollController,
      slivers: [
        SliverAppBar(
          expandedHeight: 250,
          automaticallyImplyLeading: false,
          backgroundColor: theme.colorScheme.background,
          flexibleSpace: FlexibleSpaceBar(
            background: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(30),
              ),
              child: Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) {
                  return Container(color: CkColors.neutral200);
                },
              ),
            ),
          ),
        ),
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: body,
          ),
        ),
      ],
    );
  }

  Widget _buildWithoutImage(ScrollController scrollController) {
    return SingleChildScrollView(
      controller: scrollController,
      padding: const EdgeInsets.all(24),
      child: body,
    );
  }
}

/// A small badge pill reusable across detail sheets.
class DetailsBadge extends StatelessWidget {
  final String label;
  final Color color;

  const DetailsBadge({
    super.key,
    required this.label,
    this.color = CkColors.primary500,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.5)),
      ),
      child: Text(
        label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}
