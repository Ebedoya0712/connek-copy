import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'models/contact_model.dart';
import '../../core/theme/locale_provider.dart';
import '../../features/auth/providers/accounts_provider.dart';
import '../../features/auth/providers/user_mode_provider.dart';
import '../chat/presentation/providers/chat_provider.dart';
import '../../features/settings/providers/profile_provider.dart';
import '../../core/ui/ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

final _contactByIdProvider = FutureProvider.family<ContactDetails?, int>((
  ref,
  id,
) async {
  final supabase = Supabase.instance.client;

  // 1) Try client table
  final clientRes = await supabase
      .from('client')
      .select(
        'id, first_name, last_name, profile_url, banner_url, has_business, verified_identity, about_me',
      )
      .eq('id', id)
      .maybeSingle();

  if (clientRes != null) {
    return ContactDetails.fromJson(Map<String, dynamic>.from(clientRes));
  }

  // 2) Fallback: business table (map name into firstName)
  final bizRes = await supabase
      .from('business')
      .select('id, name, profile_image')
      .eq('id', id)
      .maybeSingle();

  if (bizRes != null) {
    final map = Map<String, dynamic>.from(bizRes);
    return ContactDetails(
      id: map['id'] as int,
      firstName: (map['name'] as String?) ?? '',
      lastName: '',
      profileUrl: map['profile_image'] as String?,
      bannerUrl: null,
      hasBusiness: true,
      verifiedIdentity: false,
      aboutMe: null,
    );
  }

  return null;
});

class UserProfilePage extends ConsumerWidget {
  // Accepts either a full contact model or just basic info if fetching
  final ContactDetails? contact;
  final int?
  userId; // Backup to fetch if contact is null (todo: implement fetch)

  const UserProfilePage({super.key, this.contact, this.userId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};

    final unknownUser = t['profile_unknown_user'] ?? 'Unknown User';
    final nameParts = unknownUser.split(' ');

    if (contact == null && userId != null) {
      final fetchedAsync = ref.watch(_contactByIdProvider(userId!));
      return fetchedAsync.when(
        data: (fetched) {
          final displayContact =
              fetched ??
              ContactDetails(
                id: userId ?? 0,
                firstName: nameParts.isNotEmpty ? nameParts[0] : 'User',
                lastName: nameParts.length > 1 ? nameParts[1] : 'Unknown',
                hasBusiness: false,
                verifiedIdentity: false,
              );
          return _buildScaffold(context, ref, displayContact, isDark, t);
        },
        loading: () => Scaffold(
          backgroundColor: Theme.of(context).scaffoldBackgroundColor,
          body: const SafeArea(
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
        error: (err, _) {
          final displayContact = ContactDetails(
            id: userId ?? 0,
            firstName: nameParts.isNotEmpty ? nameParts[0] : 'User',
            lastName: nameParts.length > 1 ? nameParts[1] : 'Unknown',
            hasBusiness: false,
            verifiedIdentity: false,
          );
          return _buildScaffold(context, ref, displayContact, isDark, t);
        },
      );
    }

    final displayContact =
        contact ??
        ContactDetails(
          id: userId ?? 0,
          firstName: nameParts.isNotEmpty ? nameParts[0] : 'User',
          lastName: nameParts.length > 1 ? nameParts[1] : 'Unknown',
          hasBusiness: false,
          verifiedIdentity: false,
        );

    return _buildScaffold(context, ref, displayContact, isDark, t);
  }

  Widget _buildScaffold(
    BuildContext context,
    WidgetRef ref,
    ContactDetails displayContact,
    bool isDark,
    Map<String, dynamic> t,
  ) {
    return Scaffold(
      body: SafeArea(
        top: false,
        child: Stack(
          children: [
            // 1. Fixed Header Image (Behind everything)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              height: 300,
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (displayContact.bannerUrl != null)
                    CachedNetworkImage(
                      imageUrl: displayContact.bannerUrl!,
                      fit: BoxFit.cover,
                      errorWidget: (context, url, error) => Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [
                              CkColors.info800,
                              CkColors.secondary800,
                            ],
                          ),
                        ),
                      ),
                    )
                  else
                    Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [
                            CkColors.info800,
                            CkColors.secondary800,
                          ],
                        ),
                      ),
                    ),
                  Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [CkColors.black54, Colors.transparent],
                        stops: [0.0, 0.5],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // 2. Scrollable Content
            CustomScrollView(
              slivers: [
                // Transparent Spacer to show image
                // Transparent Spacer to show image
                const SliverToBoxAdapter(child: SizedBox(height: 226)),
                SliverToBoxAdapter(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Theme.of(context).scaffoldBackgroundColor,
                      borderRadius: const BorderRadius.vertical(
                        top: Radius.circular(24),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Stack: Avatar (popped out) + Info
                        Stack(
                          clipBehavior: Clip.none,
                          alignment: Alignment.topLeft,
                          children: [
                            // Info Row (Aligned relative to Avatar space)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                              child: Row(
                                children: [
                                  const SizedBox(
                                    width: 100,
                                  ), // Spacer for Avatar (90 + margin)
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Flexible(
                                              child: Text(
                                                displayContact.fullName,
                                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                  fontSize: 22,
                                                  fontWeight: FontWeight.bold,
                                                ),
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                              ),
                                            ),
                                            if (displayContact
                                                .verifiedIdentity) ...[
                                              const SizedBox(width: 8),
                                              const Icon(
                                                HugeIcons.strokeRoundedCheckmarkBadge01,
                                                color: CkColors.info500,
                                                size: 20,
                                              ),
                                            ],
                                          ],
                                        ),
                                        if (displayContact.hasBusiness)
                                          Container(
                                            margin: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 8,
                                              vertical: 2,
                                            ),
                                            decoration: BoxDecoration(
                                              color: CkColors.success500.withValues(
                                                alpha: 0.1,
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              t['profile_pro_business'] ??
                                                  'Pro Business',
                                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                fontSize: 12,
                                                color: CkColors.success500,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                          )
                                        else
                                          Container(
                                            margin: const EdgeInsets.only(
                                              top: 4,
                                            ),
                                            child: const ClientBadge(),
                                          ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            // Avatar: Positioned to pop out
                            Positioned(
                              top: -50,
                              left: 24,
                              child: GestureDetector(
                                onTap: () {
                                  if (displayContact.profileUrl != null) {
                                    showDialog(
                                      context: context,
                                      builder: (_) => _FullScreenImage(
                                        imageUrl: displayContact.profileUrl!,
                                      ),
                                    );
                                  }
                                },
                                child: Container(
                                  width: 90,
                                  height: 90,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Theme.of(
                                        context,
                                      ).scaffoldBackgroundColor,
                                      width: 4,
                                    ),
                                    color: Theme.of(
                                      context,
                                    ).scaffoldBackgroundColor,
                                    boxShadow: [
                                      BoxShadow(
                                        color: CkColors.neutral1000.withValues(
                                          alpha: 0.1,
                                        ),
                                        blurRadius: 8,
                                        offset: const Offset(0, 4),
                                      ),
                                    ],
                                  ),
                                  child: Container(
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      color: CkColors.neutral200,
                                    ),
                                    padding: const EdgeInsets.all(2.5),
                                    child: displayContact.profileUrl != null
                                        ? CachedNetworkImage(
                                            imageUrl:
                                                displayContact.profileUrl!,
                                            imageBuilder:
                                                (context, imageProvider) =>
                                                    CircleAvatar(
                                                      backgroundImage:
                                                          imageProvider,
                                                      radius: 40,
                                                    ),
                                            placeholder: (context, url) =>
                                                const CircleAvatar(
                                                  radius: 40,
                                                  backgroundColor: CkColors.neutral500,
                                                  child:
                                                      CircularProgressIndicator(
                                                        strokeWidth: 2,
                                                        color: CkColors.neutral0,
                                                      ),
                                                ),
                                            errorWidget:
                                                (context, url, error) =>
                                                    CircleAvatar(
                                                      radius: 40,
                                                      backgroundColor:
                                                          CkColors.neutral200,
                                                      child: Text(
                                                        displayContact.firstName
                                                            .substring(0, 1),
                                                        style: const TextStyle(
                                                          fontSize: 30,
                                                        ),
                                                      ),
                                                    ),
                                          )
                                        : CircleAvatar(
                                            radius: 40,
                                            backgroundColor: CkColors.neutral200,
                                            child: Text(
                                              displayContact.firstName
                                                  .substring(0, 1),
                                              style: const TextStyle(
                                                fontSize: 30,
                                              ),
                                            ),
                                          ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),

                        // Main Content Body
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16.0,
                            vertical: 24.0,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              // About Section
                              DsSectionHeader(
                                text: t['profile_section_about'] ?? 'Sobre mí',
                                horizontalPadding: 0,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                displayContact.aboutMe ??
                                    (t['profile_no_description'] ??
                                        'Sin descripción.'),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 15,
                                  color: isDark
                                      ? CkColors.white70
                                      : CkColors.black87,
                                  height: 1.5,
                                ),
                              ),
                              const SizedBox(height: 32),

                              // Actions - Improved Design
                              Row(
                                children: [
                                  // Message Button
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        gradient: const LinearGradient(
                                          colors: [
                                            CkColors.info500,
                                            CkColors.info800,
                                          ],
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF4285F4,
                                            ).withValues(alpha: 0.3),
                                            blurRadius: 8,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          onTap: () async {
                                            final profile = ref
                                                .read(profileProvider)
                                                .value;
                                            if (profile == null) return;

                                            final isBusinessMode = ref.read(
                                              userModeProvider,
                                            );
                                            final myId = isBusinessMode
                                                ? ref.read(activeBusinessProvider)?.id
                                                : profile.id;

                                            if (myId == null) {
                                              ScaffoldMessenger.of(
                                                context,
                                              ).showSnackBar(
                                                const SnackBar(
                                                  content: Text(
                                                    'Error: No ID found for current mode',
                                                  ),
                                                  backgroundColor: CkColors.error500,
                                                ),
                                              );
                                              return;
                                            }

                                            try {
                                              final chatId = await ref
                                                  .read(chatProvider.notifier)
                                                  .createConversation(
                                                    clientId: isBusinessMode
                                                        ? displayContact.id
                                                        : myId,
                                                    businessId: isBusinessMode
                                                        ? myId
                                                        : displayContact.id,
                                                  );

                                              if (chatId != null &&
                                                  context.mounted) {
                                                context.push('/chats/$chatId');
                                              }
                                            } catch (e) {
                                              if (context.mounted) {
                                                ScaffoldMessenger.of(
                                                  context,
                                                ).showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      'Error starting chat: $e',
                                                    ),
                                                    backgroundColor: CkColors.error500,
                                                  ),
                                                );
                                              }
                                            }
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 14,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                const Icon(
                                                  HugeIcons.strokeRoundedMessage01,
                                                  color: CkColors.neutral0,
                                                ),
                                                const SizedBox(width: 8),
                                                Text(
                                                  t['profile_action_message'] ??
                                                      'Mensaje',
                                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                    color: CkColors.neutral0,
                                                    fontWeight: FontWeight.bold,
                                                    fontSize: 16,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 16),
                                  // Add Contact Button
                                  Expanded(
                                    child: Container(
                                      decoration: BoxDecoration(
                                        borderRadius: BorderRadius.circular(12),
                                        gradient: const LinearGradient(
                                          colors: [
                                            CkColors.success500,
                                            CkColors.success700,
                                          ], // Green Gradient
                                          begin: Alignment.topLeft,
                                          end: Alignment.bottomRight,
                                        ),
                                        boxShadow: [
                                          BoxShadow(
                                            color: const Color(
                                              0xFF00C853,
                                            ).withValues(alpha: 0.3),
                                            blurRadius: 8,
                                            offset: const Offset(0, 4),
                                          ),
                                        ],
                                      ),
                                      child: Material(
                                        color: Colors.transparent,
                                        child: InkWell(
                                          borderRadius: BorderRadius.circular(
                                            12,
                                          ),
                                          onTap: () {
                                            ScaffoldMessenger.of(
                                              context,
                                            ).showSnackBar(
                                              SnackBar(
                                                content: Text(
                                                  'Solicitud enviada a ${displayContact.firstName}',
                                                ),
                                                backgroundColor: CkColors.success500,
                                              ),
                                            );
                                          },
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              vertical: 14,
                                            ),
                                            child: Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment.center,
                                              children: [
                                                const Icon(
                                                  HugeIcons.strokeRoundedUserAdd01,
                                                  color: CkColors.neutral0,
                                                ),
                                                const SizedBox(width: 8),
                                                Expanded(
                                                  child: Text(
                                                    t['profile_action_add_contact'] ??
                                                        'Añadir',
                                                    textAlign: TextAlign.center,
                                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                                      color: CkColors.neutral0,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      fontSize: 16,
                                                    ),
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 100), // Bottom padding
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            // 3. Floating Action Buttons (Back)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: AppBar(
                backgroundColor: Colors.transparent,
                elevation: 0,
                leading: CircleAvatar(
                  backgroundColor: CkColors.black26,
                  child: IconButton(
                    icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, color: CkColors.neutral0),
                    onPressed: () => context.pop(),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullScreenImage extends StatelessWidget {
  final String imageUrl;
  const _FullScreenImage({required this.imageUrl});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: CkColors.neutral1000,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        iconTheme: const IconThemeData(color: CkColors.neutral0),
      ),
      body: SafeArea(
        child: Center(
          child: InteractiveViewer(
            child: CachedNetworkImage(imageUrl: imageUrl),
          ),
        ),
      ),
    );
  }
}
