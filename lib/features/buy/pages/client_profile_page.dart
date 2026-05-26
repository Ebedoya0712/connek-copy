import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/models/user_model.dart';
import 'package:connek_frontend/features/auth/providers/accounts_provider.dart';
import 'package:connek_frontend/features/auth/providers/user_mode_provider.dart';
import 'package:connek_frontend/features/chat/presentation/providers/chat_provider.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/features/settings/widgets/edit_client_profile_sheet.dart';
import 'package:connek_frontend/features/social/models/contact_model.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/details/profile_hero.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Public fetch of any client by id, for the "view someone else's profile" mode.
final clientPublicProfileProvider =
    FutureProvider.family<ContactDetails?, int>((ref, id) async {
  final supabase = Supabase.instance.client;
  final res = await supabase
      .from('client')
      .select(
        'id, first_name, last_name, profile_url, banner_url, has_business, verified_identity, about_me',
      )
      .eq('id', id)
      .maybeSingle();
  if (res == null) return null;
  return ContactDetails.fromJson(Map<String, dynamic>.from(res));
});

/// Profile page for a CLIENT. Two modes:
///   - mine = true  → auto-vista, datos vienen de profileProvider, edita.
///   - mine = false → vista pública por id, hidratada con clientPublicProfileProvider.
class ClientProfilePage extends ConsumerWidget {
  final int? clientId;
  final bool mine;

  const ClientProfilePage({super.key, this.clientId, this.mine = false});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;

    if (mine) {
      return _MineView(bg: bg);
    }
    if (clientId == null) {
      return _ErrorScaffold(bg: bg, message: 'clientId requerido');
    }
    return _PublicView(clientId: clientId!, bg: bg);
  }
}

class _MineView extends ConsumerWidget {
  final Color bg;
  const _MineView({required this.bg});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profileAsync = ref.watch(profileProvider);
    return Scaffold(
      backgroundColor: bg,
      body: profileAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (profile) {
          if (profile == null) {
            return _ErrorScaffold(bg: bg, message: 'Sin perfil', embedded: true);
          }
          return _ProfileLayout(
            bannerUrl: profile.bannerUrl,
            avatarUrl: profile.photoId,
            name: _displayName(profile),
            subtitle: profile.email,
            aboutMe: profile.aboutMe ?? '',
            verified: false,
            onBack: () => context.pop(),
            primaryCta: DsProfileCta(
              icon: HugeIcons.strokeRoundedEdit01,
              label: 'Editar',
              onTap: () => _openEditSheet(context),
            ),
          );
        },
      ),
    );
  }

  String _displayName(UserProfile p) {
    final full = '${p.firstName} ${p.lastName}'.trim();
    return full.isEmpty ? p.email : full;
  }

  void _openEditSheet(BuildContext context) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const EditClientProfileSheet(),
    );
  }
}

class _PublicView extends ConsumerWidget {
  final int clientId;
  final Color bg;
  const _PublicView({required this.clientId, required this.bg});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final async = ref.watch(clientPublicProfileProvider(clientId));
    final isBusinessMode = ref.watch(userModeProvider);

    return Scaffold(
      backgroundColor: bg,
      body: async.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (contact) {
          if (contact == null) {
            return _ErrorScaffold(
              bg: bg,
              message: 'Cliente no encontrado',
              embedded: true,
            );
          }
          return _ProfileLayout(
            bannerUrl: contact.bannerUrl,
            avatarUrl: contact.profileUrl,
            name: contact.fullName.isEmpty ? 'Usuario' : contact.fullName,
            subtitle: contact.hasBusiness ? 'Tiene negocio' : null,
            aboutMe: contact.aboutMe ?? '',
            verified: contact.verifiedIdentity,
            onBack: () => context.pop(),
            primaryCta: isBusinessMode
                ? DsProfileCta(
                    icon: HugeIcons.strokeRoundedChatting01,
                    label: 'Mensaje',
                    onTap: () => _openChat(context, ref, contact),
                  )
                : null,
          );
        },
      ),
    );
  }

  Future<void> _openChat(
    BuildContext context,
    WidgetRef ref,
    ContactDetails contact,
  ) async {
    final myBusinessId = ref.read(activeBusinessProvider)?.id;
    if (myBusinessId == null) return;

    try {
      final chatId = await ref.read(chatProvider.notifier).createConversation(
            clientId: contact.id,
            businessId: myBusinessId,
          );
      if (chatId != null && context.mounted) {
        context.push('/chats/$chatId');
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error iniciando chat: $e'),
            backgroundColor: CkColors.error500,
          ),
        );
      }
    }
  }
}

/// Layout completo del client profile: back button flotante top-left +
/// `DsProfileHero` pegado al techo + bloque "Sobre mí". Compartido entre
/// `_MineView` y `_PublicView`.
class _ProfileLayout extends StatelessWidget {
  final String? bannerUrl;
  final String? avatarUrl;
  final String name;
  final String? subtitle;
  final String aboutMe;
  final bool verified;
  final VoidCallback onBack;
  final DsProfileCta? primaryCta;

  const _ProfileLayout({
    required this.name,
    required this.aboutMe,
    required this.verified,
    required this.onBack,
    this.bannerUrl,
    this.avatarUrl,
    this.subtitle,
    this.primaryCta,
  });

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Hero pegado al techo del scaffold.
              DsProfileHero(
                name: name,
                subtitle: subtitle,
                avatarUrl: avatarUrl,
                bannerUrl: bannerUrl,
                verified: verified,
                primaryCta: primaryCta,
              ),
              const SizedBox(height: 16),
              if (aboutMe.trim().isNotEmpty) _AboutBlock(text: aboutMe),
              const SizedBox(height: 24),
            ],
          ),
        ),
        // Back button flotante top-left (circular, igual al Figma).
        Positioned(
          top: MediaQuery.paddingOf(context).top + 8,
          left: 12,
          child: _BackPill(onTap: onBack),
        ),
      ],
    );
  }
}

class _BackPill extends StatelessWidget {
  final VoidCallback onTap;
  const _BackPill({required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: CkColors.neutral1000.withValues(alpha: 0.30),
        ),
        child: const Icon(
          HugeIcons.strokeRoundedArrowLeft01,
          size: 22,
          color: CkColors.neutral0,
        ),
      ),
    );
  }
}

class _AboutBlock extends StatelessWidget {
  final String text;
  const _AboutBlock({required this.text});

  @override
  Widget build(BuildContext context) {
    if (text.trim().isEmpty) return const SizedBox.shrink();
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: isDark
              ? CkColors.neutral0.withValues(alpha: 0.07)
              : CkColors.neutral1000.withValues(alpha: 0.06),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Sobre mí',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            text,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              height: 1.5,
              color: isDark
                  ? CkColors.neutral0.withValues(alpha: 0.75)
                  : CkColors.neutral1000.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }
}

class _ErrorScaffold extends StatelessWidget {
  final Color bg;
  final String message;
  final bool embedded;
  const _ErrorScaffold({
    required this.bg,
    required this.message,
    this.embedded = false,
  });

  @override
  Widget build(BuildContext context) {
    final body = Center(child: Text(message));
    if (embedded) return body;
    return Scaffold(backgroundColor: bg, body: body);
  }
}
