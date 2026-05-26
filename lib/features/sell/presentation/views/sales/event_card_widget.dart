import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'create_event_dialog.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class EventCardWidget extends ConsumerWidget {
  final Map<String, dynamic> event;

  const EventCardWidget({super.key, required this.event});

  Future<void> _deleteEvent(BuildContext context, WidgetRef ref) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Eliminar Evento'),
        content: const Text(
          '¿Estás seguro de que deseas eliminar este evento?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Eliminar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );

    if (confirmed == true) {
      final businessId = event['business_id'];
      final eventId = event['id'];
      final success = await ref
          .read(businessRepositoryProvider)
          .deleteEvent(eventId, businessId);
      if (success) {
        ref.invalidate(businessProvider);
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Evento eliminado')));
        }
      }
    }
  }

  void _editEvent(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => CreateEventDialog(eventData: event),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final title = event['title'] ?? 'Evento';
    final description = event['description'] ?? '';
    final image =
        event['image'] ??
        'https://images.unsplash.com/photo-1544161515-4ab6ce6db874?ixlib=rb-4.0.3';
    final promoText = event['promo_text'] ?? 'PROMOCIÓN';

    return Container(
      width: double.infinity,
      height: 200,
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        image: DecorationImage(image: NetworkImage(image), fit: BoxFit.cover),
      ),
      child: Stack(
        children: [
          // Detail Badge
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: CkColors.info500,
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Row(
                children: [
                  Icon(HugeIcons.strokeRoundedTimer01, color: CkColors.neutral0, size: 12),
                  SizedBox(width: 4),
                  Text(
                    'Ver detalles',
                    style: TextStyle(
                      color: CkColors.neutral0,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          // Actions Menu
          Positioned(
            top: 8,
            right: 8,
            child: Container(
              decoration: BoxDecoration(
                color: CkColors.neutral1000.withValues(alpha: 0.4),
                shape: BoxShape.circle,
              ),
              child: PopupMenuButton<String>(
                icon: const Icon(HugeIcons.strokeRoundedMoreVertical, color: CkColors.neutral0),
                onSelected: (value) {
                  if (value == 'edit') {
                    _editEvent(context);
                  } else if (value == 'delete') {
                    _deleteEvent(context, ref);
                  }
                },
                itemBuilder: (context) => [
                  const PopupMenuItem(value: 'edit', child: Text('Editar')),
                  const PopupMenuItem(
                    value: 'delete',
                    child: Text(
                      'Eliminar',
                      style: TextStyle(color: CkColors.error500),
                    ),
                  ),
                ],
              ),
            ),
          ),

          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  colors: [CkColors.black87, Colors.transparent],
                  begin: Alignment.bottomCenter,
                  end: Alignment.topCenter,
                ),
                borderRadius: BorderRadius.vertical(
                  bottom: Radius.circular(20),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    promoText.toUpperCase(),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.white70,
                      fontSize: 10,
                    ),
                  ),
                  Text(
                    title,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  if (description.isNotEmpty)
                    Text(
                      description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.white70,
                        fontSize: 12,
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
