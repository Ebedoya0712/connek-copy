import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Handles the `https://connek.app/join/{token}` deep link.
/// Calls the `join_group_by_token` RPC (defined in migration
/// `20260424_group_chats.sql`), which inserts the current auth user into
/// `group_members` and returns the conversation id so we can open the chat.
class JoinGroupPage extends ConsumerStatefulWidget {
  final String token;
  const JoinGroupPage({super.key, required this.token});

  @override
  ConsumerState<JoinGroupPage> createState() => _JoinGroupPageState();
}

class _JoinGroupPageState extends ConsumerState<JoinGroupPage> {
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _join());
  }

  Future<void> _join() async {
    final supabase = Supabase.instance.client;

    if (supabase.auth.currentUser == null) {
      setState(() {
        _loading = false;
        _error = 'Debes iniciar sesión primero para unirte al grupo.';
      });
      return;
    }

    try {
      final result = await supabase.rpc(
        'join_group_by_token',
        params: {'p_token': widget.token},
      );
      // RPC returns a bigint (the conversation id).
      final convId = (result is num) ? result.toInt() : int.tryParse('$result');
      if (convId == null) {
        throw Exception('Respuesta inválida del servidor');
      }
      if (!mounted) return;
      context.go('/chats/$convId');
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return DsSafeScaffold(
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Center(
          child: _loading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    Text(
                      'Uniéndote al grupo…',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: isDark ? CkColors.white70 : CkColors.black87,
                      ),
                    ),
                  ],
                )
              : DsEmptyState.withAction(
                  icon: HugeIcons.strokeRoundedAlert01,
                  text: 'No se pudo unir al grupo',
                  hint: _error ?? '',
                  actionLabel: 'Ir al inicio',
                  onAction: () => context.go('/'),
                ),
        ),
      ),
    );
  }
}
