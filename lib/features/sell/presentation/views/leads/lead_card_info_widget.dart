import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:connek_frontend/features/leads/models/lead_model.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/pages/lead_details_page.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_bottom_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LeadCardInfoWidget extends ConsumerWidget {
  final Lead lead;
  const LeadCardInfoWidget({super.key, required this.lead});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Find service
    final businessData = ref.watch(businessProvider).asData?.value;
    Map<String, dynamic>? service;
    if (businessData != null) {
      try {
        service = businessData.services.firstWhere(
          (s) => s['id'] == lead.serviceId,
          orElse: () => {},
        );
        if (service.isEmpty) service = null;
      } catch (_) {}
    }

    final name = '${lead.clientFirstName} ${lead.clientLastName}'.trim();
    final role = 'Cliente';
    // Logic for amount
    final amount = (lead.requestBudgetMax ?? 0) / 100.0;

    final rawImage = lead.clientImageUrl;
    final image = (rawImage != null && rawImage.isNotEmpty && !rawImage.startsWith('http'))
        ? 'https://bzndcfewyihbytjpitil.supabase.co/storage/v1/object/public/${lead.isOboBusiness ? 'business' : 'client'}/${lead.clientId}/$rawImage'
        : rawImage;
    final status = lead.status;
    final description = lead.requestDescription.isNotEmpty
        ? lead.requestDescription
        : 'Solicitud de servicio...';

    // Time logic - very simple for now, using a helper or just checking date
    final diff = DateTime.now().difference(lead.createdAt);
    String timeStr = 'Reciente';
    if (diff.inDays > 0) {
      timeStr = '${diff.inDays}d';
    } else if (diff.inHours > 0) {
      timeStr = '${diff.inHours}h';
    } else {
      timeStr = '${diff.inMinutes}m';
    }

    Color statusColor;
    Color statusBgColor;
    // Map backend status to UI colors
    switch (status) {
      case 'completed':
      case 'converted': // Assuming 'converted' might be used
        statusColor = CkColors.info500;
        statusBgColor = CkColors.primary50;
        break;
      case 'cancelled':
      case 'declined':
        statusColor = CkColors.error400;
        statusBgColor = CkColors.error50;
        break;
      case 'pending':
      default:
        statusColor = CkColors.warning500;
        statusBgColor = CkColors.warning50;
        break;
    }

    // Friendly status text
    String statusText = status;
    if (status == 'pending') statusText = 'Pendiente';
    if (status == 'completed') statusText = 'Completado';
    if (status == 'cancelled') statusText = 'Cancelado';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).cardColor,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.neutral200!,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CachedNetworkImage(
                imageUrl: image ?? '',
                imageBuilder: (context, imageProvider) =>
                    CircleAvatar(backgroundImage: imageProvider, radius: 24),
                placeholder: (context, url) => const CircleAvatar(
                  radius: 24,
                  backgroundColor: CkColors.neutral500,
                ),
                errorWidget: (context, url, error) => CircleAvatar(
                  radius: 24,
                  backgroundColor: CkColors.neutral1000,
                  child: Text(
                    name.isNotEmpty ? name[0].toUpperCase() : '?',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 10),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      role,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral500,
                        fontSize: 10,
                      ),
                    ),
                    Text(
                      name.isNotEmpty ? name : 'Unknown',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral800,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                onPressed: () {
                  showAppBottomSheet(
                    context: context,
                    child: LeadDetailsPage(lead: lead, service: service, inSheet: true),
                  );
                },
                icon: const Icon(
                  HugeIcons.strokeRoundedEye,
                  color: CkColors.neutral500,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            description,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 12,
              color: isDark ? CkColors.white70 : CkColors.black87,
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedTime01, size: 14, color: CkColors.neutral500),
                  const SizedBox(width: 4),
                  Text(
                    timeStr,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: CkColors.success900,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      '\$${amount.toStringAsFixed(2)}',
                      style: const TextStyle(
                        color: CkColors.neutral0,
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: statusBgColor,
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusText,
                      style: TextStyle(
                        color: statusColor,
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}
