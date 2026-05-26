import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../core/theme/app_tokens.dart';
import '../../../features/auth/providers/accounts_provider.dart';
import '../../../core/network/api_client.dart';
import '../../../core/ui/componentes/widgets/app_dialog.dart';

class StaffAcceptPage extends ConsumerStatefulWidget {
  final int staffId;
  final String token;

  const StaffAcceptPage({super.key, required this.staffId, required this.token});

  @override
  ConsumerState<StaffAcceptPage> createState() => _StaffAcceptPageState();
}

class _StaffAcceptPageState extends ConsumerState<StaffAcceptPage> {
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _processInvite());
  }

  Future<void> _processInvite() async {
    final clientId = ref.read(clientIdProvider);
    if (clientId == null) {
      if (!mounted) return;
      setState(() => _loading = false);
      await showAppDialog(
        context: context,
        title: 'Not logged in',
        description: 'Please log in before accepting a staff invite.',
        icon: HugeIcons.strokeRoundedAlert01,
        cancelText: 'OK',
        cancelCallback: () => context.go('/'),
      );
      return;
    }

    try {
      final api = ref.read(apiClientProvider);
      await api.postForm(
        '/staff/${widget.staffId}/accept-invite',
        fields: {'client_id': clientId.toString()},
      );

      if (!mounted) return;
      setState(() => _loading = false);
      await showAppDialog(
        context: context,
        title: 'Invite Accepted!',
        description: 'You have successfully joined the team. You can now access the staff portal.',
        icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        cancelText: 'OK',
        cancelCallback: () => context.go('/'),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _loading = false);
      await showAppDialog(
        context: context,
        title: 'Could not accept invite',
        description: e.toString().replaceFirst('Exception: ', ''),
        icon: HugeIcons.strokeRoundedAlert01,
        destructive: true,
        cancelText: 'OK',
        cancelCallback: () => context.go('/'),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      backgroundColor: isDark ? AppColors.darkBackground : AppColors.lightBackground,
      body: const Center(
        child: CircularProgressIndicator(),
      ),
    );
  }
}
