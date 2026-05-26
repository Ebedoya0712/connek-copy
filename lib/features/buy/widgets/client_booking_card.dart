import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:supabase_flutter/supabase_flutter.dart';
import '../../../../features/booking/models/booking_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientBookingCard extends StatelessWidget {
  final String title; // "Consulta de Ventas"
  final String status; // "Próxima"
  final String id; // "BK001"
  final String format; // "Llamada"
  final String date; // "27 ene 2026"
  final String time; // "10:00"
  final String duration; // "30 min"
  final double price; // Fallback price
  final BookingQuote? quote;
  final String clientName;
  final String? clientImage;
  final String agentName;
  final String? agentImage;
  const ClientBookingCard({
    super.key,
    required this.title,
    required this.status,
    required this.id,
    required this.format,
    required this.date,
    required this.time,
    required this.duration,
    required this.price,
    this.quote,
    required this.clientName,
    this.clientImage,
    required this.agentName,
    this.agentImage,
  });

  String? getResolvedUrl(String? path, String bucket) {
    if (path == null || path.isEmpty) return null;
    if (path.startsWith('http')) return path;
    return Supabase.instance.client.storage.from(bucket).getPublicUrl(path);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardColor = isDark ? CkBnk.bnk2 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subTextColor = isDark ? CkColors.neutral400 : CkColors.neutral600;
    final q = quote;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(color: CkColors.black12, blurRadius: 8, offset: Offset(0, 4)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Title + Status
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 20,
                color: Colors.blueAccent,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: textColor,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Date | Time | Price
          Row(
            children: [
              Icon(
                HugeIcons.strokeRoundedCalendar01,
                size: 16,
                color: subTextColor,
              ),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  date,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subTextColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(width: 8),
              Icon(HugeIcons.strokeRoundedTime01, size: 16, color: subTextColor),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  "$time • $duration",
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: subTextColor),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          if ((q != null && q.amountCents > 0) || price > 0) ...[
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                q != null ? q.formattedPrice : "\$${price.toStringAsFixed(2)}",
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: Colors.blueAccent,
                ),
              ),
            ),
          ],

          const SizedBox(height: 16),

          const SizedBox(height: 12),

          // Footer: Avatars
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: isDark ? CkColors.white10 : CkColors.neutral50,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                // Client
                Expanded(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundImage:
                            clientImage != null && clientImage!.isNotEmpty
                            ? NetworkImage(
                                getResolvedUrl(clientImage, 'client') ??
                                    clientImage ??
                                    '',
                              )
                            : null,
                        backgroundColor: CkColors.neutral300,
                        child: clientImage == null
                            ? const Icon(HugeIcons.strokeRoundedUser, size: 14)
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              clientName,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              "Cliente",
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                color: subTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(width: 12),

                // Agent
                Expanded(
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 12,
                        backgroundImage:
                            agentImage != null && agentImage!.isNotEmpty
                            ? NetworkImage(
                                getResolvedUrl(agentImage, 'business') ??
                                    agentImage ??
                                    '',
                              )
                            : null,
                        backgroundColor: CkColors.neutral300,
                        child: agentImage == null
                            ? const Icon(HugeIcons.strokeRoundedHeadphones, size: 14)
                            : null,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              agentName,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: textColor,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              "Agente asignado",
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 10,
                                color: subTextColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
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
