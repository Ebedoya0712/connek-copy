import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';


import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../core/network/api_client.dart';

import '../../auth/widgets/auth_success_overlay.dart'; // For feedback
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class SettingsView extends ConsumerStatefulWidget {
  const SettingsView({super.key});

  @override
  ConsumerState<SettingsView> createState() => _SettingsViewState();
}

class _SettingsViewState extends ConsumerState<SettingsView> {
  SupabaseClient get _supabase => Supabase.instance.client;
  bool _isLoading = false;

  // --- Helpers ---

  Future<void> _updateMetadata(String key, dynamic value) async {
    try {
      await _supabase.auth.updateUser(UserAttributes(data: {key: value}));
      // UI updates automatically via StreamBuilder
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Error updating setting: $e')));
      }
    }
  }

  Future<void> _updatePhone() async {
    final controller = TextEditingController(
      text: _supabase.auth.currentUser?.phone ?? '',
    );
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Update Phone Number'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(labelText: 'New Phone Number'),
          keyboardType: TextInputType.phone,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              if (controller.text.trim().isEmpty) return;

              try {
                setState(() => _isLoading = true);
                await _supabase.auth.updateUser(
                  UserAttributes(phone: controller.text.trim()),
                );
                if (context.mounted) {
                  await showAuthSuccessDialog(
                    context,
                    message: 'Phone updated!',
                    isLogin: true,
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              } finally {
                if (mounted) setState(() => _isLoading = false);
              }
            },
            child: const Text('Update'),
          ),
        ],
      ),
    );
  }

  Future<void> _changePassword() async {
    final passwordController = TextEditingController();
    await showDialog(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Change Password'),
        content: TextField(
          controller: passwordController,
          decoration: const InputDecoration(labelText: 'New Password'),
          obscureText: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () async {
              Navigator.pop(context);
              if (passwordController.text.length < 6) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Password too short')),
                );
                return;
              }

              try {
                setState(() => _isLoading = true);
                await _supabase.auth.updateUser(
                  UserAttributes(password: passwordController.text),
                );
                if (context.mounted) {
                  await showAuthSuccessDialog(
                    context,
                    message: 'Password changed successfully!',
                    isLogin: true,
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text('Error: $e')));
                }
              } finally {
                if (mounted) setState(() => _isLoading = false);
              }
            },
            child: const Text('Change'),
          ),
        ],
      ),
    );
  }

  Future<void> _deleteAccount() async {
    final session = _supabase.auth.currentSession;
    if (session == null) {
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(const SnackBar(content: Text('You must be logged in.')));
      return;
    }

    try {
      setState(() => _isLoading = true);
      final api = ref.read(apiClientProvider);
      final res = await api.delete('/clients/me');

      final success = res is Map && res['success'] == true;
      if (!success) {
        final msg = (res is Map)
            ? (res['error'] ?? res['message'] ?? 'Failed to delete account')
            : 'Failed to delete account';
        throw Exception(msg);
      }

      await _supabase.auth.signOut();

      if (!mounted) return;
      await showAuthSuccessDialog(
        context,
        message: 'Account deleted successfully.',
        isLogin: true,
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(SnackBar(content: Text('Error deleting account: $e')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Theme Constants
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subTextColor = isDark ? CkColors.neutral400! : CkColors.neutral600;

    return StreamBuilder<AuthState>(
      stream: _supabase.auth.onAuthStateChange,
      builder: (context, snapshot) {
        final session = snapshot.data?.session;
        final user = session?.user;
        final metadata = user?.userMetadata ?? {};

        // Derived State
        final bool pushNotifications = metadata['push_notifications'] ?? true;
        final bool reminders = metadata['reminders'] ?? true;
        final bool messages = metadata['messages'] ?? true;
        final bool emailNotifications = metadata['email_notifications'] ?? true;
        final bool news = metadata['news'] ?? false;
        final bool activity = metadata['activity'] ?? true;
        final bool reports = metadata['reports'] ?? false;

        return Align(
          alignment: Alignment.topCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppBreakpoints.laptop),
            child: SingleChildScrollView(
              // Padding: Top=190 (Header), Bottom=100 (NavBar), Sides=20
              padding: const EdgeInsets.fromLTRB(20, 190, 20, 100),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (_isLoading) const LinearProgressIndicator(minHeight: 2),

                  Padding(
                    padding: const EdgeInsets.only(bottom: 20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Settings',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 24,
                            fontWeight: FontWeight.bold,
                            color: textColor,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Adjust your settings',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: subTextColor,
                          ),
                        ),
                      ],
                    ),
                  ),

                  // --- Language ---
                  _buildSectionHeader(
                    'Language',
                    'Region settings',
                    textColor,
                    subTextColor,
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Language',
                    icon: HugeIcons.strokeRoundedGlobe,
                    onTap: () {}, // Future: Language Picker
                    trailing: Text(
                      'English',
                      style: TextStyle(color: subTextColor),
                    ),
                  ),

                  const SizedBox(height: 24),

                  // --- Auth ---
                  _buildSectionHeader(
                    'Auth',
                    'Security & Access',
                    textColor,
                    subTextColor,
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Phone Number',
                    icon: HugeIcons.strokeRoundedCall,
                    onTap: _updatePhone,
                    trailing: user?.phone != null
                        ? Text(
                            user!.phone!,
                            style: TextStyle(color: subTextColor, fontSize: 12),
                          )
                        : null,
                  ),
                  _buildSettingItem(
                    context,
                    label: '2FA',
                    icon: HugeIcons.strokeRoundedShield01,
                    onTap: () => ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text("Coming Soon")),
                    ),
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Change password',
                    icon: HugeIcons.strokeRoundedLock,
                    onTap: _changePassword,
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Active sessions',
                    icon: HugeIcons.strokeRoundedDeviceAccess,
                    onTap: () {},
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Login methods',
                    icon: HugeIcons.strokeRoundedLogin01,
                    onTap: () {
                      // Show providers
                      final providers =
                          user?.appMetadata['providers'] as List? ?? [];
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text("Linked: ${providers.join(', ')}"),
                        ),
                      );
                    },
                  ),

                  const SizedBox(height: 24),

                  // --- Notifications ---
                  _buildSectionHeader(
                    'Notifications',
                    'Preferences',
                    textColor,
                    subTextColor,
                  ),
                  _buildSwitchItem(
                    'Push notifications',
                    pushNotifications,
                    (v) => _updateMetadata('push_notifications', v),
                  ),
                  _buildSwitchItem(
                    'Reminders',
                    reminders,
                    (v) => _updateMetadata('reminders', v),
                  ),
                  _buildSwitchItem(
                    'Messages',
                    messages,
                    (v) => _updateMetadata('messages', v),
                  ),
                  _buildSwitchItem(
                    'Email notifications',
                    emailNotifications,
                    (v) => _updateMetadata('email_notifications', v),
                  ),
                  _buildSwitchItem(
                    'News',
                    news,
                    (v) => _updateMetadata('news', v),
                  ),
                  _buildSwitchItem(
                    'Activity',
                    activity,
                    (v) => _updateMetadata('activity', v),
                  ),
                  _buildSwitchItem(
                    'Reports',
                    reports,
                    (v) => _updateMetadata('reports', v),
                  ),

                  const SizedBox(height: 24),

                  // --- General ---
                  _buildSectionHeader(
                    'General settings',
                    'App Preferences',
                    textColor,
                    subTextColor,
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Location',
                    icon: HugeIcons.strokeRoundedLocation01,
                    onTap: () {},
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Units formats (\$, hours)',
                    icon: HugeIcons.strokeRoundedMoney01,
                    onTap: () {},
                  ),

                  const SizedBox(height: 24),

                  // --- Privacy ---
                  _buildSectionHeader(
                    'Privacy',
                    'Data Control',
                    textColor,
                    subTextColor,
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Shared data',
                    icon: HugeIcons.strokeRoundedShare01,
                    onTap: () {},
                  ),
                  _buildSettingItem(
                    context,
                    label: 'Deactivate account',
                    icon: HugeIcons.strokeRoundedDelete01,
                    isDestructive: true,
                    onTap: _deleteAccount,
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSectionHeader(
    String title,
    String subtitle,
    Color titleColor,
    Color subColor,
  ) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: titleColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: subColor),
          ),
        ],
      ),
    );
  }

  Widget _buildSettingItem(
    BuildContext context, {
    required String label,
    IconData? icon,
    required VoidCallback onTap,
    Widget? trailing,
    bool isDestructive = false,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = isDestructive
        ? Colors.redAccent
        : (isDark ? CkColors.neutral0 : CkColors.neutral800);

    return InkWell(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        height: 50,
        decoration: BoxDecoration(
          border: Border(
            bottom: BorderSide(
              color: isDark ? CkColors.white12 : CkColors.neutral200!,
            ),
          ),
        ),
        child: Row(
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 20,
                color: isDestructive ? Colors.redAccent : CkColors.neutral500,
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: color,
                ),
              ),
            ),
            if (trailing != null)
              trailing
            else
              Icon(HugeIcons.strokeRoundedArrowRight01, size: 18, color: CkColors.neutral500),
          ],
        ),
      ),
    );
  }

  Widget _buildSwitchItem(
    String label,
    bool value,
    ValueChanged<bool> onChanged,
  ) {
    return Container(
      width: double.infinity,
      height: 50,
      decoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: Theme.of(context).brightness == Brightness.dark
                ? CkColors.white12
                : CkColors.neutral200!,
          ),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Switch.adaptive(
            value: value,
            onChanged: onChanged,
            activeThumbColor: CkColors.info400,
          ),
        ],
      ),
    );
  }
}
