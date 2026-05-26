import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:cached_network_image/cached_network_image.dart';

import 'package:connek_frontend/features/sell/presentation/views/sales/create_event_dialog.dart';
import '../../../../../discover/discover_page.dart' show createDiscoverPost;
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// BusinessEventsSection — vertical list of full-width event management cards
// ─────────────────────────────────────────────────────────────────────────────

class BusinessEventsSection extends StatelessWidget {
  final List<dynamic> events;
  final bool isDark;

  const BusinessEventsSection({
    super.key,
    required this.events,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    if (events.isEmpty) {
      return _EventsEmptyState(isDark: isDark);
    }

    return ListView.separated(
      physics: const NeverScrollableScrollPhysics(),
      shrinkWrap: true,
      itemCount: events.length,
      separatorBuilder: (_, _) => const SizedBox(height: 14),
      itemBuilder: (context, index) {
        return _EventManagementCard(
          event: events[index],
          isDark: isDark,
        );
      },
    );
  }
}

// Kept for backward compatibility with any imports
class BusinessEventCarousel extends StatelessWidget {
  final List<dynamic> events;
  final int currentIndex;
  final Function(int) onPageChanged;
  final bool isDesktop;

  const BusinessEventCarousel({
    super.key,
    required this.events,
    required this.currentIndex,
    required this.onPageChanged,
    required this.isDesktop,
  });

  @override
  Widget build(BuildContext context) {
    return BusinessEventsSection(
      events: events,
      isDark: Theme.of(context).brightness == Brightness.dark,
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Empty State
// ─────────────────────────────────────────────────────────────────────────────

class _EventsEmptyState extends StatelessWidget {
  final bool isDark;
  const _EventsEmptyState({required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.06)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [CkColors.warning500, CkColors.error500],
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: const Icon(
              HugeIcons.strokeRoundedCalendar01,
              color: CkColors.neutral0,
              size: 28,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'No events yet',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white70 : CkColors.neutral800,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Create an event or promotion to attract more clients.',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Event Management Card
// ─────────────────────────────────────────────────────────────────────────────

class _EventManagementCard extends StatelessWidget {
  final Map<String, dynamic> event;
  final bool isDark;

  const _EventManagementCard({
    required this.event,
    required this.isDark,
  });

  static const _kMonths = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
  ];

  @override
  Widget build(BuildContext context) {
    final image = event['image'] as String?;
    final name = event['title'] ?? event['name'] ?? 'Event';
    final description = event['description'] as String?;
    final isPromo = event['is_promo'] == true || event['isPromo'] == true;
    final promoText = event['promo_text'] as String?;
    final dateRaw = event['start_date'] ?? event['event_date'];
    final date =
        dateRaw != null ? DateTime.tryParse(dateRaw.toString()) : null;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.08)
              : CkColors.neutral1000.withValues(alpha: 0.07),
        ),
        boxShadow: isDark
            ? []
            : [
                BoxShadow(
                  color: CkColors.neutral1000.withValues(alpha: 0.05),
                  blurRadius: 14,
                  offset: const Offset(0, 4),
                ),
              ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Image Area ────────────────────────────────────────────────────
          _EventImageBanner(
            image: image,
            isPromo: isPromo,
            promoText: promoText,
            date: date,
            months: _kMonths,
          ),

          // ── Content Area ─────────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Info column
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: isDark
                              ? CkColors.neutral0
                              : CkColors.neutral800,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (description != null &&
                          description.trim().isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          description,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: CkColors.neutral500,
                            height: 1.4,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                // Publicitar button
                _PublicitarButton(event: event, isDark: isDark),
                const SizedBox(width: 8),
                // Edit button
                GestureDetector(
                  onTap: () => showCreateEventSheet(
                    context,
                    eventData: event,
                  ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                        horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.07)
                          : CkColors.neutral1000.withValues(alpha: 0.05),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: isDark
                            ? CkColors.neutral0.withValues(alpha: 0.1)
                            : CkColors.neutral1000.withValues(alpha: 0.08),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedEdit01,
                          size: 13,
                          color: isDark ? CkColors.white70 : CkColors.black54,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Editar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.white70 : CkColors.black54,
                          ),
                        ),
                      ],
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
}

// ─────────────────────────────────────────────────────────────────────────────
// Event Image Banner with gradient overlay + badges
// ─────────────────────────────────────────────────────────────────────────────

class _EventImageBanner extends StatelessWidget {
  final String? image;
  final bool isPromo;
  final String? promoText;
  final DateTime? date;
  final List<String> months;

  const _EventImageBanner({
    required this.image,
    required this.isPromo,
    required this.promoText,
    required this.date,
    required this.months,
  });

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 150,
      width: double.infinity,
      child: Stack(
        fit: StackFit.expand,
        children: [
          // Background image or gradient placeholder
          if (image != null)
            CachedNetworkImage(
              imageUrl: image!,
              fit: BoxFit.cover,
              errorWidget: (_, _,  _) => _PlaceholderBg(),
            )
          else
            _PlaceholderBg(),

          // Dark gradient overlay (bottom)
          Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  Colors.transparent,
                  CkColors.neutral1000.withValues(alpha: 0.55),
                ],
              ),
            ),
          ),

          // Promo badge (top-left)
          if (isPromo)
            Positioned(
              top: 12,
              left: 12,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [CkColors.error500, CkColors.warning500],
                  ),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  promoText?.isNotEmpty == true
                      ? promoText!.toUpperCase()
                      : 'PROMO',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
            ),

          // Date badge (top-right)
          if (date != null)
            Positioned(
              top: 12,
              right: 12,
              child: Container(
                padding: const EdgeInsets.symmetric(
                    horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: CkColors.neutral1000.withValues(alpha: 0.48),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: CkColors.neutral0.withValues(alpha: 0.2),
                  ),
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      months[date!.month - 1].toUpperCase(),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.white70,
                        fontSize: 9,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.8,
                      ),
                    ),
                    Text(
                      '${date!.day}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        height: 1.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Publicitar button — publishes the event to the Discover feed
// ─────────────────────────────────────────────────────────────────────────────

class _PublicitarButton extends StatefulWidget {
  final Map<String, dynamic> event;
  final bool isDark;
  const _PublicitarButton({required this.event, required this.isDark});

  @override
  State<_PublicitarButton> createState() => _PublicitarButtonState();
}

class _PublicitarButtonState extends State<_PublicitarButton> {
  bool _done = false;
  bool _loading = false;

  Future<void> _publicitar() async {
    setState(() => _loading = true);
    try {
      final bizId = (widget.event['business_id'] as num?)?.toInt();
      final eventId = (widget.event['id'] as num?)?.toInt();
      final imgUrl = widget.event['image']?.toString();
      await createDiscoverPost(
        type: 'event',
        title: widget.event['title'] ?? widget.event['name'] ?? 'Evento',
        description: widget.event['description']?.toString(),
        imageUrl: imgUrl,
        businessId: bizId,
        referenceId: eventId,
      );
      if (mounted) setState(() { _done = true; _loading = false; });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Evento publicado en Discover'),
          backgroundColor: CkColors.success500),
      );
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: (_done || _loading) ? null : _publicitar,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          gradient: _done
              ? null
              : const LinearGradient(
                  colors: [CkColors.primary500, CkColors.primary700]),
          color: _done ? CkColors.success500.withOpacity(0.15) : null,
          borderRadius: BorderRadius.circular(10),
        ),
        child: _loading
            ? const SizedBox(width: 14, height: 14,
                child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0))
            : Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _done ? Icons.check_rounded : HugeIcons.strokeRoundedMegaphone01,
                    size: 13,
                    color: _done ? CkColors.success500 : CkColors.neutral0,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    _done ? 'Publicado' : 'Publicitar',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: _done ? CkColors.success500 : CkColors.neutral0,
                    ),
                  ),
                ],
              ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// Gradient placeholder when no image is available
// ─────────────────────────────────────────────────────────────────────────────

class _PlaceholderBg extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [CkColors.primary500, CkColors.primary700],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: const Center(
        child: Icon(
          HugeIcons.strokeRoundedCalendar01,
          color: CkColors.white38,
          size: 48,
        ),
      ),
    );
  }
}
