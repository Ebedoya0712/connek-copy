import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:animate_do/animate_do.dart';
import 'package:intl/intl.dart';
import '../../../chat/presentation/providers/marketing_provider.dart';
import '../../../chat/services/marketing_ai_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class MarketingPage extends ConsumerWidget {
  const MarketingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final marketingState = ref.watch(marketingConversationProvider);
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    // Filter creatives from messages
    final creatives = marketingState.messages.where((m) {
      final content = m['content'] as String;
      return content.contains('[[VIDEO_RESULT:') ||
          content.contains('[[IMAGE_RESULT:');
    }).toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        title: Text(
          'Marketing Hub',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.bold),
        ),
        backgroundColor: Colors.transparent,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(HugeIcons.strokeRoundedTime03),
            onPressed: () => context.push('/marketing-chat'),
          ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            FadeInDown(child: _buildAdvisorCard(context)),
            const SizedBox(height: 32),
            FadeInUp(
              delay: const Duration(milliseconds: 200),
              child: Text(
                'Herramientas Rápidas',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ),
            const SizedBox(height: 16),
            FadeInUp(
              delay: const Duration(milliseconds: 300),
              child: Row(
                children: [
                  _buildToolCard(
                    context,
                    'Generar Imagen',
                    HugeIcons.strokeRoundedImage01,
                    CkColors.warning500,
                    () => context.push('/marketing-chat'),
                  ),
                  const SizedBox(width: 16),
                  _buildToolCard(
                    context,
                    'Generar Vídeo',
                    HugeIcons.strokeRoundedVideo01,
                    CkColors.secondary500,
                    () => context.push('/marketing-chat'),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 32),
            FadeInUp(
              delay: const Duration(milliseconds: 400),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Creatividades Recientes',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                    ),
                  ),
                  if (creatives.isNotEmpty)
                    TextButton(
                      onPressed: () => context.push('/marketing-chat'),
                      child: const Text('Ver todo'),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            if (creatives.isEmpty)
              FadeInUp(
                delay: const Duration(milliseconds: 500),
                child: _buildEmptyCreatives(context, isDark),
              )
            else
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  crossAxisSpacing: 16,
                  mainAxisSpacing: 16,
                  childAspectRatio: 0.8,
                ),
                itemCount: creatives.length,
                itemBuilder: (context, index) {
                  final creative = creatives[index];
                  return FadeInUp(
                    delay: Duration(milliseconds: 500 + (index * 100)),
                    child: _buildCreativeCard(context, creative, isDark),
                  );
                },
              ),
          ],
          ),
        ),
      ),
    );
  }

  Widget _buildAdvisorCard(BuildContext context) {
    final profile = MarketingAIService.getMarketingProfile();
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isDark
              ? [CkColors.neutral800, CkColors.neutral900]
              : [CkColors.neutral100, CkColors.neutral0],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: isDark ? CkColors.white12 : CkColors.black12),
        boxShadow: [
          if (!isDark)
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: 0.05),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(
            radius: 35,
            backgroundImage: NetworkImage(profile['image']),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Tyrion Advisor',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                Text(
                  'Tu estratega de marketing IA',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14,
                    color: isDark ? CkColors.white70 : CkColors.black54,
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton(
                  onPressed: () => context.push('/marketing-chat'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CkColors.info500,
                    foregroundColor: CkColors.neutral0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                    elevation: 0,
                  ),
                  child: const Text('Hablar con Tyrion'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildToolCard(
    BuildContext context,
    String title,
    IconData icon,
    Color color,
    VoidCallback onTap,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
          decoration: BoxDecoration(
            color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.1),
            ),
          ),
          child: Column(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Icon(icon, color: color, size: 28),
              ),
              const SizedBox(height: 12),
              Text(
                title,
                textAlign: TextAlign.center,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyCreatives(BuildContext context, bool isDark) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.1)
              : CkColors.neutral1000.withValues(alpha: 0.1),
          style: BorderStyle.solid,
        ),
      ),
      child: Column(
        children: [
          Icon(
            HugeIcons.strokeRoundedSparkles,
            size: 48,
            color: isDark ? CkColors.white24 : CkColors.neutral1000.withValues(alpha: 0.24),
          ),
          const SizedBox(height: 16),
          Text(
            'Aún no tienes creatividades',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: isDark ? CkColors.white70 : CkColors.black54,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Habla con Tyrion para generar vídeos e imágenes para tu negocio.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: isDark ? CkColors.white38 : CkColors.black38,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCreativeCard(BuildContext context, Map creative, bool isDark) {
    final content = creative['content'] as String;
    final isVideo = content.contains('[[VIDEO_RESULT:');
    final timestamp = creative['timestamp'] as DateTime;

    // Extract URL
    final urlMatch = RegExp(
      r'\[\[(VIDEO|IMAGE)_RESULT:\s*(.*?)\]\]',
    ).firstMatch(content);
    final url = urlMatch?.group(2)?.trim() ?? '';

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark ? CkColors.white10 : CkColors.neutral1000.withValues(alpha: 0.1),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (isVideo)
                    Container(
                      color: CkColors.black87,
                      child: const Center(
                        child: Icon(
                          HugeIcons.strokeRoundedPlayCircle,
                          color: CkColors.neutral0,
                          size: 40,
                        ),
                      ),
                    )
                  else
                    Image.network(url, fit: BoxFit.cover),
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.black54,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        isVideo ? HugeIcons.strokeRoundedVideo01 : HugeIcons.strokeRoundedImage01,
                        color: CkColors.neutral0,
                        size: 14,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  isVideo ? 'Vídeo Generado' : 'Imagen Generada',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  DateFormat('dd MMM, HH:mm').format(timestamp),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 10,
                    color: isDark ? CkColors.white38 : CkColors.black38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ignore: unused_element
  void _showComingSoon(BuildContext context) {
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;

    messenger.showSnackBar(
      const SnackBar(
        content: Text(
          'Herramienta avanzada próximamente. ¡Usa el chat de Tyrion por ahora!',
        ),
      ),
    );
  }
}
