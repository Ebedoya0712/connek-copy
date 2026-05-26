import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/theme/locale_provider.dart';

class OnboardingPage extends ConsumerWidget {
  const OnboardingPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isLoggedIn = Supabase.instance.client.auth.currentSession != null;
    final t = ref.watch(translationProvider).valueOrNull ?? const {};

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(t['onboarding_welcome'] ?? 'Welcome'),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                t['onboarding_heading'] ?? 'How would you like to start?',
                style: theme.textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(
                t['onboarding_subtitle'] ??
                    'You can enter as a client or set up your business.',
                style: theme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 20),
              FilledButton(
                onPressed: isLoggedIn
                    ? () => context.go('/client/overview')
                    : () => context.go('/login'),
                child: Text(
                  t['onboarding_continue_client'] ?? 'Continue as a client',
                ),
              ),
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: isLoggedIn
                    ? () => context.go('/business/create/step1')
                    : null,
                child: Text(
                  t['onboarding_setup_business'] ?? 'Set up my business',
                ),
              ),
              const Spacer(),
              if (!isLoggedIn)
                Text(
                  t['onboarding_login_note'] ??
                      'Note: you must sign in to continue.',
                  style: theme.textTheme.bodySmall,
                  textAlign: TextAlign.center,
                ),
            ],
          ),
        ),
      ),
    );
  }
}
