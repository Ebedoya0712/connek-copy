import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:go_router/go_router.dart';
import '../../models/ai_assistant_model.dart';
import '../../services/ai_assistants_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class AIAssistantsPage extends StatelessWidget {
  const AIAssistantsPage({super.key});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final allAIs = AIAssistantsService.getAllAIAssistants();

    return Scaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      appBar: AppBar(
        backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        elevation: 0,
        title: Text(
          'Asistentes IA',
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
        ),
        leading: IconButton(
          icon: Icon(
            HugeIcons.strokeRoundedArrowLeft01,
            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
          ),
          onPressed: () => context.pop(),
        ),
      ),
      body: SafeArea(
        child: ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: allAIs.length,
          itemBuilder: (context, index) {
            final ai = allAIs[index];
            return _buildAICard(context, ai, isDark);
          },
        ),
      ),
    );
  }

  Widget _buildAICard(BuildContext context, AIAssistantModel ai, bool isDark) {
    final isComingSoon = ai.metadata?['status'] == 'coming_soon';

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Color(ai.primaryColor).withValues(alpha: isComingSoon ? 0.3 : 0.8),
            Color(
              ai.metadata?['color_secondary'] ?? ai.primaryColor,
            ).withValues(alpha: isComingSoon ? 0.2 : 0.6),
          ],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: [
          BoxShadow(
            color: Color(ai.primaryColor).withValues(alpha: 0.3),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(16),
          onTap: isComingSoon
              ? null
              : () {
                  if (ai.type == 'greg') {
                    context.push('/greg-chat');
                  } else if (ai.type == 'marketing') {
                    context.push('/marketing-chat');
                  } else {
                    _showAIDetails(context, ai, isDark);
                  }
                },
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header with avatar and status
                Row(
                  children: [
                    // Avatar
                    _buildAvatar(ai, isComingSoon),
                    const SizedBox(width: 16),
                    // Name and subtitle
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  ai.name,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 20,
                                    fontWeight: FontWeight.bold,
                                    color: CkColors.neutral0,
                                  ),
                                ),
                              ),
                              if (isComingSoon)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: CkColors.neutral0.withValues(alpha: 0.2),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    'Próximamente',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: CkColors.neutral0,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            ai.metadata?['subtitle'] ?? ai.description,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: CkColors.neutral0.withValues(alpha: 0.9),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                // Description
                Text(
                  ai.description,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 15,
                    color: CkColors.neutral0.withValues(alpha: 0.95),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 16),
                // Capabilities
                Text(
                  'Capacidades:',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: CkColors.neutral0,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: ai.capabilities.take(4).map((capability) {
                    return Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.neutral0.withValues(alpha: 0.2),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        capability,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral0,
                        ),
                      ),
                    );
                  }).toList(),
                ),
                if (ai.capabilities.length > 4) ...[
                  const SizedBox(height: 8),
                  Text(
                    '+${ai.capabilities.length - 4} más',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 12,
                      color: CkColors.neutral0.withValues(alpha: 0.7),
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                ],
                // Model info
                if (ai.metadata?['model'] != null) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        HugeIcons.strokeRoundedBrain01,
                        size: 16,
                        color: CkColors.neutral0.withValues(alpha: 0.7),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Modelo: ${ai.metadata!['model']}',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral0.withValues(alpha: 0.7),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAvatar(AIAssistantModel ai, bool isComingSoon) {
    if (ai.image != null) {
      return Container(
        width: 60,
        height: 60,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.3), width: 2),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(30),
          child: Image.asset(
            ai.image!,
            fit: BoxFit.cover,
            errorBuilder: (context, error, stackTrace) {
              return _buildIconAvatar(ai, isComingSoon);
            },
          ),
        ),
      );
    }
    return _buildIconAvatar(ai, isComingSoon);
  }

  Widget _buildIconAvatar(AIAssistantModel ai, bool isComingSoon) {
    return Container(
      width: 60,
      height: 60,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: CkColors.neutral0.withValues(alpha: isComingSoon ? 0.1 : 0.2),
      ),
      child: Icon(_getIconData(ai.iconName), color: CkColors.neutral0, size: 32),
    );
  }

  IconData _getIconData(String iconName) {
    switch (iconName) {
      case 'smart_toy':
        return HugeIcons.strokeRoundedRobot01;
      case 'visibility':
        return HugeIcons.strokeRoundedEye;
      case 'analytics':
        return HugeIcons.strokeRoundedAnalytics01;
      case 'psychology':
        return HugeIcons.strokeRoundedBrain01;
      default:
        return HugeIcons.strokeRoundedRobot01;
    }
  }

  void _showAIDetails(BuildContext context, AIAssistantModel ai, bool isDark) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => Container(
        height: MediaQuery.of(context).size.height * 0.7,
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: Column(
          children: [
            // Handle
            Container(
              margin: const EdgeInsets.only(top: 12),
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            // Content
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Avatar and name
                    Row(
                      children: [
                        _buildAvatar(ai, false),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                ai.name,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                                ),
                              ),
                              Text(
                                ai.metadata?['subtitle'] ?? '',
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  color: isDark
                                      ? CkColors.white70
                                      : CkColors.black54,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 24),
                    // Description
                    Text(
                      'Descripción',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      ai.description,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 15,
                        color: isDark ? CkColors.white70 : CkColors.black87,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 24),
                    // All capabilities
                    Text(
                      'Todas las Capacidades',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                      ),
                    ),
                    const SizedBox(height: 12),
                    ...ai.capabilities.map(
                      (capability) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedCheckmarkCircle01,
                              size: 20,
                              color: Color(ai.primaryColor),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                capability,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 14,
                                  color: isDark
                                      ? CkColors.white70
                                      : CkColors.black87,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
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
