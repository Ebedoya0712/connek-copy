import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientEmployeeCardWidget extends StatelessWidget {
  final Map<String, dynamic> employee;
  const ClientEmployeeCardWidget({super.key, required this.employee});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: 160,
      margin: const EdgeInsets.only(right: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [CkColors.neutral800, CkColors.neutral800]
              : [CkColors.primary50, CkColors.neutral0],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: CkBnk.bnk2,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedFlash, color: CkColors.warning500, size: 10),
                    const SizedBox(width: 2),
                    Text(
                      employee['tag'],
                      style: const TextStyle(color: CkColors.neutral0, fontSize: 8),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                decoration: BoxDecoration(
                  color: const Color(0xFF00E676),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  employee['status'],
                  style: const TextStyle(
                    color: CkColors.neutral1000,
                    fontSize: 8,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          CircleAvatar(
            backgroundImage:
                (employee['image'] != null &&
                    employee['image'].toString().startsWith('http'))
                ? NetworkImage(employee['image'])
                : const AssetImage('assets/images/placeholder_user.png')
                      as ImageProvider,
            onBackgroundImageError: (_, _) {},
            radius: 30,
          ),
          const SizedBox(height: 8),
          Text(
            employee['name'],
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontWeight: FontWeight.bold,
              fontSize: 16,
            ),
          ),
          Text(
            employee['role'],
            style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500, fontSize: 10),
          ),
          const Spacer(),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 8),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.1),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Text(
              'Entrenar',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontWeight: FontWeight.bold,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
