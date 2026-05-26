import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:connek_frontend/features/settings/providers/profile_provider.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/layout.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class LoginDropdownButton extends ConsumerWidget {
  const LoginDropdownButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder<AuthState>(
      // Drop tokenRefreshed events — they cause a brief race where
      // snapshot.data?.session is null while the SDK rotates the
      // JWT, flashing the avatar to "Guest". See auth_provider.dart
      // for the full reasoning.
      stream: Supabase.instance.client.auth.onAuthStateChange.where((s) {
        final e = s.event;
        return e == AuthChangeEvent.initialSession ||
            e == AuthChangeEvent.signedIn ||
            e == AuthChangeEvent.signedOut ||
            e == AuthChangeEvent.userUpdated ||
            e == AuthChangeEvent.passwordRecovery;
      }),
      builder: (context, snapshot) {
        final session =
            snapshot.data?.session ??
            Supabase.instance.client.auth.currentSession;
        final bool isLoggedIn = session != null;

        final profileState = ref.watch(profileProvider);
        final user = profileState.value;

        return InkWell(
          onTap: () => showProfileBottomSheet(context, '/'),
          borderRadius: BorderRadius.circular(24),
          child: Container(
            padding: const EdgeInsets.all(2), // Border width
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: isLoggedIn
                  ? const LinearGradient(
                      colors: [
                        CkColors.info500,
                        CkColors.info300,
                      ], // Blue gradient for Auth
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    )
                  : const LinearGradient(
                      colors: [
                        CkColors.neutral800,
                        CkColors.neutral800,
                      ], // Grey gradient for Guest
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
            ),
            child: Container(
              // width: 40, // Removed to fill parent
              // height: 40, // Removed to fill parent
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.neutral1000.withValues(alpha: 0.4), // Inner bg
                image:
                    (isLoggedIn &&
                        user?.photoId != null &&
                        user!.photoId!.isNotEmpty)
                    ? DecorationImage(
                        image: CachedNetworkImageProvider(user.photoId!),
                        fit: BoxFit.cover,
                      )
                    : null,
              ),
              child:
                  (isLoggedIn &&
                      user?.photoId != null &&
                      user!.photoId!.isNotEmpty)
                  ? null // Image is in decoration
                  : Center(
                      child: Icon(
                        isLoggedIn ? HugeIcons.strokeRoundedUser : HugeIcons.strokeRoundedUser,
                        color: CkColors.neutral0,
                        size: 28, // Increased from 24
                      ),
                    ),
            ),
          ),
        );
      },
    );
  }
}
