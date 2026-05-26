import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';

import 'providers.dart';
import 'shared_widgets.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessEventsTab extends ConsumerWidget {
  final int businessId;
  const BusinessEventsTab({super.key, required this.businessId});

  String _formatEventDate(dynamic dateRaw) {
    if (dateRaw == null) return '';
    try {
      final dt = DateTime.parse(dateRaw.toString()).toLocal();
      const months = [
        'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
        'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec',
      ];
      return '${dt.day} ${months[dt.month - 1]} ${dt.year}  •  '
          '${dt.hour.toString().padLeft(2, '0')}:'
          '${dt.minute.toString().padLeft(2, '0')}';
    } catch (_) {
      return dateRaw.toString();
    }
  }

  String _formatDay(dynamic dateRaw) {
    if (dateRaw == null) return '—';
    try {
      return DateTime.parse(dateRaw.toString()).toLocal().day.toString();
    } catch (_) {
      return '—';
    }
  }

  String _formatMonth(dynamic dateRaw) {
    if (dateRaw == null) return '';
    try {
      const months = [
        'JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN',
        'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC',
      ];
      return months[DateTime.parse(dateRaw.toString()).toLocal().month - 1];
    } catch (_) {
      return '';
    }
  }

  void _showEventDetail(BuildContext context, Map<String, dynamic> event, Map<String, String> t) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        final imageRaw =
            event['image'] ?? event['banner_image'] ?? event['profile_image'];
        String? imageUrl;
        if (imageRaw != null && imageRaw.toString().isNotEmpty) {
          imageUrl = imageRaw.toString().startsWith('http')
              ? imageRaw.toString()
              : Supabase.instance.client.storage
                  .from('business')
                  .getPublicUrl(imageRaw.toString());
        }
        final title      = event['title']?.toString() ?? (t['events_tab_default_title'] ?? 'Event');
        final desc       = event['description']?.toString() ?? '';
        final dateStr    = _formatEventDate(
            event['start_date'] ?? event['date'] ?? event['event_date']);
        final location   = event['location']?.toString() ??
            event['address']?.toString() ??
            '';
        final priceCents = (event['price_cents'] as num?)?.toDouble();
        final priceStr   = priceCents != null && priceCents > 0
            ? '\$${(priceCents / 100).toStringAsFixed(2)}'
            : (t['events_tab_free'] ?? 'Free');

        return Container(
          height: MediaQuery.of(ctx).size.height * 0.75,
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius:
                const BorderRadius.vertical(top: Radius.circular(28)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: CkColors.neutral300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              if (imageUrl != null)
                Expanded(
                  flex: 2,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(16),
                      child: CachedNetworkImage(
                        imageUrl: imageUrl,
                        width: double.infinity,
                        fit: BoxFit.cover,
                        errorWidget: (_, _,  _) =>
                            Container(color: CkColors.neutral200),
                      ),
                    ),
                  ),
                ),
              Expanded(
                flex: 3,
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 22, fontWeight: FontWeight.bold),
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: kBpIndigo.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                  color: kBpIndigo.withValues(alpha: 0.2)),
                            ),
                            child: Text(
                              priceStr,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  color: kBpIndigo,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 14),
                            ),
                          ),
                        ],
                      ),
                      if (dateStr.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Row(children: [
                          const Icon(HugeIcons.strokeRoundedCalendar01,
                              size: 15, color: CkColors.neutral500),
                          const SizedBox(width: 8),
                          Text(dateStr,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 13, color: CkColors.neutral500)),
                        ]),
                      ],
                      if (location.isNotEmpty) ...[
                        const SizedBox(height: 6),
                        Row(children: [
                          const Icon(HugeIcons.strokeRoundedLocation01,
                              size: 15, color: CkColors.neutral500),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(location,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 13, color: CkColors.neutral500)),
                          ),
                        ]),
                      ],
                      if (desc.isNotEmpty) ...[
                        const SizedBox(height: 16),
                        Text(t['events_tab_description'] ?? 'Description',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 16, fontWeight: FontWeight.bold)),
                        const SizedBox(height: 8),
                        Text(
                          desc,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            height: 1.5,
                            color: isDark
                                ? CkColors.neutral0.withValues(alpha: 0.75)
                                : CkColors.neutral1000.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: BpGradientButton(
                  label: t['events_tab_close'] ?? 'Close',
                  onTap: () => Navigator.pop(ctx),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    final eventsAsync = ref.watch(publicEventsProvider(businessId));
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return eventsAsync.when(
      data: (events) {
        if (events.isEmpty) {
          return BpEmptyState(
            icon: HugeIcons.strokeRoundedCalendar01,
            message: t['events_tab_empty'] ?? 'No upcoming events',
          );
        }
        return ListView.builder(
          physics: const ClampingScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
          itemCount: events.length,
          itemBuilder: (context, index) {
            final event   = events[index];
            final title   = event['title']?.toString() ?? (t['events_tab_default_title'] ?? 'Event');
            final desc    = event['description']?.toString() ?? '';
            final dateRaw =
                event['start_date'] ?? event['date'] ?? event['event_date'];
            final day   = _formatDay(dateRaw);
            final month = _formatMonth(dateRaw);

            return GestureDetector(
              onTap: () => _showEventDetail(context, event, t),
              child: Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isDark
                        ? CkColors.neutral0.withValues(alpha: 0.06)
                        : CkColors.neutral1000.withValues(alpha: 0.06),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: CkColors.neutral1000.withValues(alpha: 0.05),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      padding: const EdgeInsets.symmetric(
                          vertical: 10, horizontal: 4),
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            kBpIndigo.withValues(alpha: 0.12),
                            kBpViolet.withValues(alpha: 0.08),
                          ],
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                        ),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                            color: kBpIndigo.withValues(alpha: 0.2)),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            day,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: kBpIndigo,
                            ),
                          ),
                          Text(
                            month,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: kBpViolet,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: isDark ? CkColors.neutral0 : CkColors.black87,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (desc.isNotEmpty) ...[
                            const SizedBox(height: 4),
                            Text(
                              desc,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                color: isDark
                                    ? CkColors.neutral0.withValues(alpha: 0.5)
                                    : CkColors.black45,
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ],
                      ),
                    ),
                    Icon(
                      HugeIcons.strokeRoundedArrowRight01,
                      color: isDark
                          ? CkColors.neutral0.withValues(alpha: 0.3)
                          : CkColors.neutral1000.withValues(alpha: 0.2),
                      size: 20,
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('Error: $e')),
    );
  }
}
