import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/theme/locale_provider.dart';
import '../../../features/auth/providers/user_mode_provider.dart';
import '../../../core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/job_details_sheet.dart';
import 'package:connek_frontend/features/buy/presentation/sheets/make_offer_sheet.dart';
import '../models/job_request_search_item.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Invoice-style card for a job request:
///   ┌─────────────┬─────────────────────────────┐
///   │             │                       $1.2K │   ← price top-right
///   │   AVATAR    │  Title bold                 │
///   │   (left)    │  by · client name           │
///   │             │  description, max 2 lines…  │
///   ├─────────────┴─────────────────────────────┤
///   │  📅 hace 2 días     [Enviar Propuesta]    │
///   └─────────────────────────────────────────────┘
class SearchResultJobCard extends ConsumerWidget {
  final JobRequestSearchItem job;

  const SearchResultJobCard({super.key, required this.job});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isBusiness = ref.watch(userModeProvider);
    final t = ref.watch(translationProvider).value ?? {};

    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedColor = textColor.withValues(alpha: 0.55);
    final borderColor = isDark
        ? CkColors.neutral0.withValues(alpha: 0.08)
        : CkColors.neutral1000.withValues(alpha: 0.08);
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final accent = CkColors.info500;

    final title = job.title.trim().isEmpty ? 'Trabajo' : job.title.trim();
    final author = job.displayName;
    final imgUrl = job.displayImage;
    final hasImg = imgUrl != null && imgUrl.trim().isNotEmpty;
    final priceLabel = _budgetLabel(job.budgetMinCents, job.budgetMaxCents);
    final ago = _timeAgo(job.createdAt);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: cardBg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () {
          showModalBottomSheet(
            context: context,
            isScrollControlled: true,
            useSafeArea: true,
            backgroundColor: Colors.transparent,
            builder: (_) => JobDetailsSheet(job: job),
          );
        },
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // ── Row: avatar (left) + content (right) ──────────────
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar — square thumbnail at the LEFT (opposite of the
                    // GoogleResultCard which puts it on the right). Same
                    // 90×90 footprint so the row reads consistent across
                    // the search feed.
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: SizedBox(
                        width: 90,
                        height: 90,
                        child: hasImg
                            ? CachedNetworkImage(
                                imageUrl: imgUrl,
                                fit: BoxFit.cover,
                                placeholder: (_, _) => Container(
                                  color: CkColors.neutral300,
                                ),
                                errorWidget: (_, _, _) => _avatarFallback(
                                  author,
                                  accent,
                                  textColor,
                                ),
                              )
                            : _avatarFallback(author, accent, textColor),
                      ),
                    ),
                    const SizedBox(width: 12),

                    // Right column: price (top-right), title, author, desc.
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Price chip pinned to the top-right of the row.
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  title,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: textColor,
                                    fontSize: 15,
                                    fontWeight: FontWeight.w700,
                                    height: 1.2,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              // Price as plain bold text — no chip / no
                              // background, like a price label on a real
                              // invoice. Slight gradient via ShaderMask so
                              // it pops without feeling like a badge.
                              ShaderMask(
                                shaderCallback: (bounds) =>
                                    const LinearGradient(
                                  colors: [
                                    CkColors.info500,
                                    CkColors.primary500,
                                  ],
                                ).createShader(bounds),
                                child: Text(
                                  priceLabel,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: CkColors.neutral0,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: -0.3,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          // Author row
                          Row(
                            children: [
                              Icon(
                                job.isOnBehalfOfBusiness
                                    ? HugeIcons.strokeRoundedBuilding01
                                    : HugeIcons.strokeRoundedUser,
                                size: 12,
                                color: mutedColor,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  author,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    color: mutedColor,
                                    fontSize: 12,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (job.description.trim().isNotEmpty) ...[
                            const SizedBox(height: 6),
                            Text(
                              job.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                color: textColor.withValues(alpha: 0.78),
                                fontSize: 12.5,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // ── Footer: "hace X" + "Enviar Propuesta" (business only)
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    HugeIcons.strokeRoundedClock01,
                    size: 13,
                    color: mutedColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    ago,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: mutedColor,
                      fontSize: 11.5,
                    ),
                  ),
                  const Spacer(),
                  if (isBusiness)
                    GestureDetector(
                      onTap: () => _onMakeOffer(context, ref, t),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 7,
                        ),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [
                              CkColors.info500,
                              CkColors.info600,
                            ],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          t['job_action_proposal'] ?? 'Enviar propuesta',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: CkColors.neutral0,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _onMakeOffer(BuildContext context, WidgetRef ref, Map t) {
    final activeBusiness = ref.read(activeBusinessProvider);
    if (activeBusiness == null) {
      showAppDialog(
        context: context,
        title: t['offer_no_business_title'] ?? 'Business Required',
        description: t['offer_no_business_desc'] ??
            'You need an active business account to make an offer.',
        icon: HugeIcons.strokeRoundedStore01,
      );
      return;
    }
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MakeOfferSheet(job: job),
    );
  }

  Widget _avatarFallback(String name, Color accent, Color textColor) {
    final initial = (name.isEmpty ? '?' : name[0]).toUpperCase();
    return Container(
      color: accent.withValues(alpha: 0.15),
      alignment: Alignment.center,
      child: Text(
        initial,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          color: accent,
          fontSize: 28,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  String _budgetLabel(int? minCents, int? maxCents) {
    String money(int cents) {
      // Compact $1.2K / $12K / $1.2M for high budgets, plain $X otherwise.
      final amount = cents / 100;
      if (amount >= 1000000) {
        return '\$${(amount / 1000000).toStringAsFixed(1)}M';
      }
      if (amount >= 1000) {
        return '\$${(amount / 1000).toStringAsFixed(amount % 1000 == 0 ? 0 : 1)}K';
      }
      return '\$${amount.toStringAsFixed(0)}';
    }

    if (minCents == null && maxCents == null) return 'Sin precio';
    if (minCents != null && maxCents != null && minCents != maxCents) {
      return '${money(minCents)}–${money(maxCents)}';
    }
    return money(maxCents ?? minCents!);
  }

  String _timeAgo(DateTime dt) {
    final now = DateTime.now();
    final diff = now.difference(dt);
    if (diff.inMinutes < 1) return 'Ahora';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    if (diff.inDays < 7) return 'hace ${diff.inDays} d';
    return DateFormat('d MMM', 'es').format(dt);
  }
}
