import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import '../providers/chat_provider.dart';
import '../providers/scheduled_messages_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Bottom sheet to schedule a reminder message to a contact at a future time.
/// The message is inserted into `scheduled_messages`; a pg_cron job dispatches
/// it into `messages` at the chosen time.
class ScheduleReminderSheet extends ConsumerStatefulWidget {
  const ScheduleReminderSheet({super.key, this.initialConversation});

  final ChatConversation? initialConversation;

  @override
  ConsumerState<ScheduleReminderSheet> createState() =>
      _ScheduleReminderSheetState();
}

class _ScheduleReminderSheetState
    extends ConsumerState<ScheduleReminderSheet> {
  ChatConversation? _conversation;
  DateTime _runAt = DateTime.now().add(const Duration(hours: 1));
  final TextEditingController _contentCtrl = TextEditingController();
  bool _submitting = false;

  static const _templates = <(String label, String content)>[
    ('Llamada en 1h', 'Hola 👋, te recuerdo que tenemos una llamada en 1 hora.'),
    ('Llamada mañana',
        'Hola 👋, te recuerdo que mañana tenemos una llamada programada.'),
    ('Reunión hoy',
        'Hola, recordatorio de nuestra reunión de hoy. ¡Nos vemos pronto!'),
    ('Follow-up',
        'Hola, te escribo para hacer seguimiento a nuestra conversación. ¿Tienes un momento?'),
  ];

  @override
  void initState() {
    super.initState();
    _conversation = widget.initialConversation;
  }

  @override
  void dispose() {
    _contentCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _runAt,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (picked == null) return;
    setState(() {
      _runAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _runAt.hour,
        _runAt.minute,
      );
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(_runAt),
    );
    if (picked == null) return;
    setState(() {
      _runAt = DateTime(
        _runAt.year,
        _runAt.month,
        _runAt.day,
        picked.hour,
        picked.minute,
      );
    });
  }

  Future<void> _pickConversation() async {
    final chats = ref.read(chatProvider).maybeWhen(
          data: (d) => d.where((c) => !c.isGroup).toList(),
          orElse: () => const <ChatConversation>[],
        );
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final picked = await showModalBottomSheet<ChatConversation>(
      context: context,
      isScrollControlled: true,
      backgroundColor: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => _ContactPicker(chats: chats, isDark: isDark),
    );
    if (picked != null && mounted) {
      setState(() => _conversation = picked);
    }
  }

  Future<void> _submit() async {
    final chat = _conversation;
    final content = _contentCtrl.text.trim();
    if (chat == null || content.isEmpty) return;

    final receiverId = (chat.contact['client_id'] as num?)?.toInt() ??
        (chat.contact['id'] as num?)?.toInt();
    if (receiverId == null || receiverId <= 0) {
      _snack('No se pudo identificar al destinatario.');
      return;
    }

    if (_runAt.isBefore(DateTime.now())) {
      _snack('Elige una fecha/hora futura.');
      return;
    }

    setState(() => _submitting = true);
    try {
      await ref.read(scheduledMessagesRepositoryProvider).schedule(
            conversationId: chat.id,
            receiver: receiverId,
            content: content,
            runAt: _runAt,
          );
      if (!mounted) return;
      Navigator.pop(context);
      _snack('Recordatorio programado para ${_formatRunAt()}');
    } catch (e) {
      debugScheduled('schedule failed: $e');
      if (!mounted) return;
      _snack('No se pudo programar: $e');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  String _formatRunAt() {
    final now = DateTime.now();
    final sameDay = _runAt.year == now.year &&
        _runAt.month == now.month &&
        _runAt.day == now.day;
    final fmt = sameDay
        ? DateFormat('HH:mm')
        : DateFormat('d MMM · HH:mm', 'es');
    return fmt.format(_runAt);
  }

  void _snack(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final subText = isDark ? CkColors.white70 : CkColors.black54;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Container(
        decoration: BoxDecoration(
          color: bg,
          borderRadius:
              const BorderRadius.vertical(top: Radius.circular(20)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: CkColors.neutral500.withValues(alpha: 0.4),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      HugeIcons.strokeRoundedNotification01,
                      color: textColor,
                    ),
                    const SizedBox(width: 10),
                    Text(
                      'Programar recordatorio',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                        color: textColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Contact
                _sectionLabel('Enviar a', subText),
                const SizedBox(height: 6),
                _contactTile(isDark, textColor, subText),
                const SizedBox(height: 16),

                // Date & time
                _sectionLabel('Cuándo', subText),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: _pickerTile(
                        icon: HugeIcons.strokeRoundedCalendar03,
                        label: DateFormat('EEE d MMM', 'es').format(_runAt),
                        onTap: _pickDate,
                        isDark: isDark,
                        textColor: textColor,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _pickerTile(
                        icon: HugeIcons.strokeRoundedClock01,
                        label: DateFormat('HH:mm').format(_runAt),
                        onTap: _pickTime,
                        isDark: isDark,
                        textColor: textColor,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Templates
                _sectionLabel('Plantillas', subText),
                const SizedBox(height: 6),
                SizedBox(
                  height: 36,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    itemCount: _templates.length,
                    separatorBuilder: (_, __) => const SizedBox(width: 8),
                    itemBuilder: (_, i) {
                      final t = _templates[i];
                      return ActionChip(
                        label: Text(t.$1),
                        labelStyle: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: textColor,
                        ),
                        backgroundColor: isDark
                            ? CkBnk.bnk1
                            : CkColors.neutral100,
                        side: BorderSide(
                          color: isDark ? CkColors.white12 : CkColors.black12,
                        ),
                        onPressed: () {
                          setState(() => _contentCtrl.text = t.$2);
                        },
                      );
                    },
                  ),
                ),
                const SizedBox(height: 12),

                // Message
                _sectionLabel('Mensaje', subText),
                const SizedBox(height: 6),
                TextField(
                  controller: _contentCtrl,
                  minLines: 3,
                  maxLines: 6,
                  maxLength: 500,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: textColor),
                  decoration: InputDecoration(
                    hintText: 'Escribe el mensaje que se enviará...',
                    hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', color: subText),
                    filled: true,
                    fillColor:
                        isDark ? CkBnk.bnk1 : CkColors.neutral100,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 10),

                // Submit
                SizedBox(
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: CkColors.info500,
                      foregroundColor: CkColors.neutral0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    onPressed: _submitting ||
                            _conversation == null ||
                            _contentCtrl.text.trim().isEmpty
                        ? null
                        : _submit,
                    child: _submitting
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: CkColors.neutral0,
                            ),
                          )
                        : Text(
                            'Programar',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _sectionLabel(String text, Color color) => Text(
        text,
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: color,
        ),
      );

  Widget _contactTile(bool isDark, Color textColor, Color subText) {
    final chat = _conversation;
    final img = chat?.displayImage;
    final hasImg = img != null && img.isNotEmpty && img.startsWith('http');
    return InkWell(
      onTap: _pickConversation,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            CircleAvatar(
              radius: 20,
              backgroundColor: CkColors.neutral700,
              backgroundImage:
                  hasImg ? CachedNetworkImageProvider(img) : null,
              child: !hasImg
                  ? Text(
                      chat == null
                          ? '?'
                          : (chat.displayName.isNotEmpty
                              ? chat.displayName[0].toUpperCase()
                              : '?'),
                      style: const TextStyle(color: CkColors.neutral0),
                    )
                  : null,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                chat?.displayName ?? 'Elegir contacto',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
              ),
            ),
            Icon(Icons.chevron_right, color: subText),
          ],
        ),
      ),
    );
  }

  Widget _pickerTile({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    required bool isDark,
    required Color textColor,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: textColor),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: textColor,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContactPicker extends StatelessWidget {
  const _ContactPicker({required this.chats, required this.isDark});
  final List<ChatConversation> chats;
  final bool isDark;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.7,
      child: Column(
        children: [
          const SizedBox(height: 10),
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: CkColors.neutral500.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text(
              'Elegir contacto',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 17,
                fontWeight: FontWeight.w600,
                color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              ),
            ),
          ),
          Expanded(
            child: chats.isEmpty
                ? Center(
                    child: Text(
                      'Sin contactos',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                    ),
                  )
                : ListView.builder(
                    itemCount: chats.length,
                    itemBuilder: (_, i) {
                      final c = chats[i];
                      final img = c.displayImage;
                      final hasImg = img != null &&
                          img.isNotEmpty &&
                          img.startsWith('http');
                      return ListTile(
                        leading: CircleAvatar(
                          radius: 22,
                          backgroundColor: CkBnk.bnk2,
                          backgroundImage:
                              hasImg ? CachedNetworkImageProvider(img) : null,
                          child: !hasImg
                              ? Text(
                                  c.displayName.isNotEmpty
                                      ? c.displayName[0].toUpperCase()
                                      : '?',
                                  style:
                                      const TextStyle(color: CkColors.neutral0),
                                )
                              : null,
                        ),
                        title: Text(
                          c.displayName,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        onTap: () => Navigator.pop(context, c),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
