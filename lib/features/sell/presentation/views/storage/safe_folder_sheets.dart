// ─── Safe Folder Sheets ──────────────────────────────────────────────────────
// Sheets para: crear carpeta segura, pedir password al desbloquear, cambiar
// password, confirmar eliminación.
// ─────────────────────────────────────────────────────────────────────────────

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import '../../providers/safe_storage_provider.dart';
import '../../../data/services/safe_storage_service.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

Future<SafeFolder?> showCreateSafeFolderSheet(BuildContext context, WidgetRef ref) {
  return showModalBottomSheet<SafeFolder>(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => const _CreateSafeFolderSheet(),
  );
}

Future<bool?> showUnlockSafeFolderSheet(BuildContext context, WidgetRef ref, SafeFolder folder) {
  return showModalBottomSheet<bool>(
    context: context, isScrollControlled: true, backgroundColor: Colors.transparent,
    builder: (_) => _UnlockSafeFolderSheet(folder: folder),
  );
}


// ── Create Safe Folder Sheet ─────────────────────────────────────────────────

class _CreateSafeFolderSheet extends ConsumerStatefulWidget {
  const _CreateSafeFolderSheet();
  @override
  ConsumerState<_CreateSafeFolderSheet> createState() => _CreateSafeFolderSheetState();
}

class _CreateSafeFolderSheetState extends ConsumerState<_CreateSafeFolderSheet> {
  final _nameCtrl = TextEditingController();
  final _passCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _passCtrl.dispose();
    _confirmCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameCtrl.text.trim();
    final pass = _passCtrl.text;
    final confirm = _confirmCtrl.text;
    if (name.isEmpty) return setState(() => _error = 'El nombre es requerido');
    if (pass.length < 4) return setState(() => _error = 'Contraseña mínimo 4 caracteres');
    if (pass != confirm) return setState(() => _error = 'Las contraseñas no coinciden');

    setState(() { _loading = true; _error = null; });
    try {
      final folder = await ref.read(safeStorageActionsProvider).create(
        name: name.toLowerCase().replaceAll(' ', '_'),
        displayName: name,
        password: pass,
      );
      if (mounted) Navigator.pop(context, folder);
    } catch (e) {
      setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final card = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final txt = isDark ? CkColors.neutral200 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final border = isDark ? CkBnk.bnk1 : CkColors.neutral200;
    const accent = CkColors.error500;

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Row(children: [
            Container(padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: accent.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(12)),
              child: const Icon(HugeIcons.strokeRoundedSecurityLock, color: accent)),
            const SizedBox(width: 12),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Crear Carpeta Segura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w800, color: txt)),
              Text('Protegida con contraseña', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub)),
            ])),
          ]),
          const SizedBox(height: 20),
          _input(_nameCtrl, 'Nombre de la carpeta (ej: Legal, Confidencial)', card, border, txt, sub),
          const SizedBox(height: 10),
          _input(_passCtrl, 'Contraseña', card, border, txt, sub,
              obscure: _obscure, suffix: IconButton(
                icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: sub, size: 18),
                onPressed: () => setState(() => _obscure = !_obscure),
              )),
          const SizedBox(height: 10),
          _input(_confirmCtrl, 'Confirmar contraseña', card, border, txt, sub, obscure: _obscure),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: accent)),
          ],
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, height: 50, child: FilledButton(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(backgroundColor: accent,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: _loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: CkColors.neutral0, strokeWidth: 2))
                : Text('Crear carpeta', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
          )),
        ]),
      ),
    );
  }

  Widget _input(TextEditingController c, String hint, Color card, Color border, Color txt, Color sub,
      {bool obscure = false, Widget? suffix}) {
    return Container(
      decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
      child: TextField(
        controller: c,
        obscureText: obscure,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: txt),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: sub),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
          suffixIcon: suffix,
        ),
      ),
    );
  }
}

// ── Unlock Safe Folder Sheet ─────────────────────────────────────────────────

class _UnlockSafeFolderSheet extends ConsumerStatefulWidget {
  final SafeFolder folder;
  const _UnlockSafeFolderSheet({required this.folder});
  @override
  ConsumerState<_UnlockSafeFolderSheet> createState() => _UnlockSafeFolderSheetState();
}

class _UnlockSafeFolderSheetState extends ConsumerState<_UnlockSafeFolderSheet> {
  final _passCtrl = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  @override
  void dispose() {
    _passCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_passCtrl.text.isEmpty) return;
    setState(() { _loading = true; _error = null; });
    try {
      await ref.read(safeStorageActionsProvider).unlock(widget.folder.id, _passCtrl.text);
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      setState(() { _error = '$e'; _loading = false; });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final card = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final txt = isDark ? CkColors.neutral200 : CkColors.neutral800;
    final sub = isDark ? CkColors.neutral400 : CkColors.neutral500;
    final border = isDark ? CkBnk.bnk1 : CkColors.neutral200;
    final color = _parseColor(widget.folder.color);

    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
        decoration: BoxDecoration(color: bg, borderRadius: const BorderRadius.vertical(top: Radius.circular(24))),
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Center(child: Container(width: 40, height: 4,
              decoration: BoxDecoration(color: border, borderRadius: BorderRadius.circular(2)))),
          const SizedBox(height: 16),
          Container(padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), shape: BoxShape.circle),
            child: Icon(HugeIcons.strokeRoundedSecurityLock, color: color, size: 32)),
          const SizedBox(height: 12),
          Text(widget.folder.displayName, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w800, color: txt)),
          const SizedBox(height: 4),
          Text('Ingresa la contraseña para desbloquear',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: sub)),
          const SizedBox(height: 20),
          Container(
            decoration: BoxDecoration(color: card, borderRadius: BorderRadius.circular(12), border: Border.all(color: border)),
            child: TextField(
              controller: _passCtrl,
              obscureText: _obscure,
              autofocus: true,
              onSubmitted: (_) => _submit(),
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: txt),
              decoration: InputDecoration(
                hintText: 'Contraseña',
                hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: sub),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                suffixIcon: IconButton(
                  icon: Icon(_obscure ? Icons.visibility_rounded : Icons.visibility_off_rounded, color: sub, size: 18),
                  onPressed: () => setState(() => _obscure = !_obscure),
                ),
              ),
            ),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.error500)),
          ],
          const SizedBox(height: 20),
          SizedBox(width: double.infinity, height: 50, child: FilledButton(
            onPressed: _loading ? null : _submit,
            style: FilledButton.styleFrom(backgroundColor: color,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14))),
            child: _loading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(color: CkColors.neutral0, strokeWidth: 2))
                : Text('Desbloquear', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
          )),
        ]),
      ),
    );
  }
}

Color _parseColor(String hex) {
  try {
    final clean = hex.replaceAll('#', '');
    return Color(int.parse('FF$clean', radix: 16));
  } catch (_) {
    return CkColors.error500;
  }
}
