import 'package:flutter/material.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:cached_network_image/cached_network_image.dart';

import 'package:connek_frontend/core/theme/app_tokens.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/features/chat/models/chat_action_model.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Interactive chat-action bubble rendered inside the message list.
///
/// Supports five action types:
/// - **single-selection** — horizontal/grid of tappable chips (with optional photos)
/// - **multi-selection** — chips with multi-pick + bottom confirm button
/// - **one-action** — a card with a single CTA button (confirm, pay, cancel…)
/// - **date-picker** — Material calendar with whitelisted days
/// - **profile-cards** — vertical list of rich cards (people / contacts / employees)
///   each with optional photo, tag, title, subtitle, organization, location,
///   badges and up to two action buttons.
///
/// When the user taps an option/button the widget:
/// 1. Shows a confirmation dialog via [showAppDialog].
/// 2. Calls [onActionSelected] so the parent can persist the choice.
class ChatActionBubble extends StatefulWidget {
  /// Raw JSON string from the chat message content.
  final String content;

  /// Whether this message was sent by the current user.
  final bool isMe;

  /// Translations map for i18n.
  final Map<String, String> t;

  /// Callback fired after the user confirms an action.
  /// Receives the selected [value] string (option value or button value).
  final ValueChanged<String>? onActionSelected;

  const ChatActionBubble({
    super.key,
    required this.content,
    required this.isMe,
    this.t = const {},
    this.onActionSelected,
  });

  @override
  State<ChatActionBubble> createState() => _ChatActionBubbleState();
}

class _ChatActionBubbleState extends State<ChatActionBubble> {
  late ChatActionData _data;
  String? _selectedValue;
  // Multi-selection state — labels of options the user has toggled on.
  final Set<String> _multiSelected = {};
  bool _parseError = false;

  @override
  void initState() {
    super.initState();
    _parseContent();
  }

  @override
  void didUpdateWidget(covariant ChatActionBubble oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.content != widget.content) _parseContent();
  }

  void _parseContent() {
    try {
      _data = ChatActionData.fromContent(widget.content);
      _parseError = false;
    } catch (_) {
      _parseError = true;
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_parseError) {
      return _ErrorCard(
        isMe: widget.isMe,
        errorText: widget.t['chat_action_error'],
      );
    }

    final isDark = Theme.of(context).brightness == Brightness.dark;

    // Single/multi-selection render WITHOUT a card wrapper: just the
    // question as plain message text and the chips floating freely below.
    // Reasoning: in a chat, a chip group surrounded by a card looks like
    // a foreign UI panel. The owner asked for "pills flotantes que se
    // sientan parte del chat" — same behavior as iMessage Smart Reply or
    // WhatsApp Business quick replies.
    //
    // Date-picker, one-action and profile-cards keep the card wrapper —
    // those are dense widgets that NEED the visual grouping (calendar
    // grid, CTA button, list of cards) to read as a single unit.
    final isFlat = _data.action == ChatActionType.singleSelection ||
        _data.action == ChatActionType.multiSelection;

    if (isFlat) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (_data.title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
              child: Text(
                _data.title!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textMd,
                  fontWeight: AppTypography.medium,
                  height: AppTypography.leadingRelaxed,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                ),
              ),
            ),
          if (_data.description != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(2, 0, 2, 4),
              child: Text(
                _data.description!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.regular,
                  color: isDark
                      ? CkColors.neutral400
                      : CkColors.neutral500,
                  height: AppTypography.leadingRelaxed,
                ),
              ),
            ),
          const SizedBox(height: 6),
          if (_data.action == ChatActionType.singleSelection)
            _buildSingleSelection(isDark)
          else
            _buildMultiSelection(isDark),
        ],
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(
          color: isDark ? CkColors.neutral700 : CkColors.neutral200,
          width: 1.2,
        ),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.08),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // ── Title ──────────────────────────────────────────────────────
          if (_data.title != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
              child: Row(
                children: [
                  Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        colors: [CkColors.primary500, CkColors.primary700],
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedCursor01,
                      color: CkColors.neutral0,
                      size: 15,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _data.title!,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textMd,
                        fontWeight: AppTypography.semibold,
                        color: isDark ? CkColors.neutral0 : CkColors.neutral900,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // ── Description ────────────────────────────────────────────────
          if (_data.description != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: Text(
                _data.description!,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.regular,
                  color: isDark
                      ? CkColors.neutral400
                      : CkColors.neutral500,
                  height: AppTypography.leadingRelaxed,
                ),
              ),
            ),

          const SizedBox(height: 12),

          // ── Body (depends on action type) ──────────────────────────────
          switch (_data.action) {
            ChatActionType.singleSelection => _buildSingleSelection(isDark),
            ChatActionType.multiSelection => _buildMultiSelection(isDark),
            ChatActionType.oneAction => _buildOneAction(isDark),
            ChatActionType.datePicker => _buildDatePicker(isDark),
            ChatActionType.profileCards => _buildProfileCards(isDark),
          },

          const SizedBox(height: 12),
        ],
      ),
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // SINGLE SELECTION
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildSingleSelection(bool isDark) {
    final hasImages = _data.options.any((o) => o.image != null);

    if (hasImages) {
      return _buildImageSelection(isDark);
    }
    return _buildChipSelection(isDark);
  }

  /// Selection with avatar images — horizontal scrollable row.
  Widget _buildImageSelection(bool isDark) {
    return SizedBox(
      height: 96,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        itemCount: _data.options.length,
        separatorBuilder: (_, _) => const SizedBox(width: 12),
        itemBuilder: (context, i) {
          final opt = _data.options[i];
          final selected = _selectedValue == opt.value;

          return GestureDetector(
            onTap: () => _onOptionTap(opt),
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              width: 80,
              decoration: BoxDecoration(
                color: selected
                    ? CkColors.info600.withValues(alpha: 0.1)
                    : (isDark
                          ? CkBnk.bnk2
                          : CkColors.neutral100),
                borderRadius: BorderRadius.circular(AppRadius.md),
                border: Border.all(
                  color: selected
                      ? CkColors.info600
                      : (isDark
                            ? CkColors.neutral700
                            : CkColors.neutral200),
                  width: selected ? 2 : 1,
                ),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  // Avatar
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: selected
                            ? CkColors.info600
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                    child: ClipOval(
                      child: opt.image != null
                          ? CachedNetworkImage(
                              imageUrl: opt.image!,
                              fit: BoxFit.cover,
                              placeholder: (_, _) => _AvatarPlaceholder(
                                label: opt.label,
                                isDark: isDark,
                              ),
                              errorWidget: (_, _, _) => _AvatarPlaceholder(
                                label: opt.label,
                                isDark: isDark,
                              ),
                            )
                          : _AvatarPlaceholder(
                              label: opt.label,
                              isDark: isDark,
                            ),
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    opt.label,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: selected
                          ? AppTypography.semibold
                          : AppTypography.medium,
                      color: selected
                          ? CkColors.info600
                          : (isDark ? CkColors.white70 : CkColors.neutral600),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  /// Selection without images — wrapped chips.
  Widget _buildChipSelection(bool isDark) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _data.options.map((opt) {
          final selected = _selectedValue == opt.value;
          return GestureDetector(
            onTap: () => _onOptionTap(opt),
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: selected
                    ? CkColors.info600
                    : (isDark
                          ? CkBnk.bnk2
                          : CkColors.neutral100),
                borderRadius: BorderRadius.circular(AppRadius.full),
                border: Border.all(
                  color: selected
                      ? CkColors.info600
                      : (isDark
                            ? CkColors.neutral700
                            : CkColors.neutral200),
                ),
              ),
              child: Text(
                opt.label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: AppTypography.textSm,
                  fontWeight: AppTypography.medium,
                  color: selected
                      ? CkColors.neutral0
                      : (isDark ? CkColors.white70 : CkColors.neutral600),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  void _onOptionTap(ChatActionOption opt) {
    setState(() => _selectedValue = opt.value);

    final t = widget.t;
    showAppDialog(
      context: context,
      title: opt.label,
      description:
          '${t['chat_action_selected'] ?? 'You selected:'} ${opt.label}',
      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      accentColor: CkColors.info600,
      okCallback: () {
        // Send the human-readable LABEL back, not the encoded `value`.
        // Greg knows which option this maps to via conversation context
        // (he sent the chips in the previous turn). Sending the label
        // means the chat history shows "Plomería" instead of
        // "service:299" — much cleaner UX. The trade-off is Greg has to
        // disambiguate from context if labels collide, which works fine
        // with Claude Opus.
        widget.onActionSelected?.call(opt.label);
      },
      cancelCallback: () {
        setState(() => _selectedValue = null);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // MULTI SELECTION (chips with multi-pick + bottom confirm button)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildMultiSelection(bool isDark) {
    final confirmLabel = _data.confirmLabel ?? 'Confirmar selección';
    final canConfirm = _multiSelected.isNotEmpty;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: _data.options.map((opt) {
              final selected = _multiSelected.contains(opt.label);
              return GestureDetector(
                onTap: () => _onMultiToggle(opt),
                child: AnimatedContainer(
                  duration: AppDurations.fast,
                  curve: AppCurves.standard,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: selected
                        ? CkColors.info600.withValues(alpha: 0.12)
                        : (isDark
                              ? CkBnk.bnk2
                              : CkColors.neutral100),
                    borderRadius: BorderRadius.circular(AppRadius.full),
                    border: Border.all(
                      color: selected
                          ? CkColors.info600
                          : (isDark
                                ? CkColors.neutral700
                                : CkColors.neutral200),
                      width: selected ? 1.5 : 1,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        selected
                            ? HugeIcons.strokeRoundedCheckmarkCircle02
                            : HugeIcons.strokeRoundedAdd01,
                        size: 14,
                        color: selected
                            ? CkColors.info600
                            : (isDark
                                  ? CkColors.white70
                                  : CkColors.neutral600),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        opt.label,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textSm,
                          fontWeight: AppTypography.medium,
                          color: selected
                              ? CkColors.info600
                              : (isDark
                                    ? CkColors.white70
                                    : CkColors.neutral600),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          GestureDetector(
            onTap: canConfirm ? _onMultiConfirm : null,
            child: AnimatedContainer(
              duration: AppDurations.fast,
              curve: AppCurves.standard,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                gradient: canConfirm
                    ? const LinearGradient(
                        colors: [CkColors.info600, CkColors.info700],
                      )
                    : null,
                color: canConfirm
                    ? null
                    : (isDark
                          ? CkBnk.bnk2
                          : CkColors.neutral100),
                borderRadius: BorderRadius.circular(AppRadius.lg),
                border: canConfirm
                    ? null
                    : Border.all(
                        color: isDark
                            ? CkColors.neutral700
                            : CkColors.neutral200,
                      ),
                boxShadow: canConfirm
                    ? [
                        BoxShadow(
                          color: const Color(
                            0xFF2563EB,
                          ).withValues(alpha: 0.3),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ]
                    : null,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    HugeIcons.strokeRoundedCheckmarkCircle01,
                    color: canConfirm
                        ? CkColors.neutral0
                        : (isDark
                              ? CkColors.neutral600
                              : CkColors.neutral400),
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    confirmLabel,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: AppTypography.textMd,
                      fontWeight: AppTypography.semibold,
                      color: canConfirm
                          ? CkColors.neutral0
                          : (isDark
                                ? CkColors.neutral600
                                : CkColors.neutral400),
                      letterSpacing: AppTypography.trackingWide,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onMultiToggle(ChatActionOption opt) {
    setState(() {
      if (_multiSelected.contains(opt.label)) {
        _multiSelected.remove(opt.label);
      } else {
        _multiSelected.add(opt.label);
      }
    });
  }

  void _onMultiConfirm() {
    if (_multiSelected.isEmpty) return;
    final picked = _multiSelected.toList();
    final joined = picked.join(', ');
    final t = widget.t;

    showAppDialog(
      context: context,
      title: t['confirm'] ?? 'Confirmar',
      description:
          '${t['chat_action_selected'] ?? 'You selected:'} $joined',
      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      accentColor: CkColors.info600,
      okCallback: () {
        // Send the comma-joined labels back. Greg parses by comma in the
        // next turn — same label-over-value reasoning as single-selection.
        widget.onActionSelected?.call(joined);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // ONE ACTION
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildOneAction(bool isDark) {
    final btn = _data.button;
    if (btn == null) return const SizedBox.shrink();

    final btnColor = switch (btn.style) {
      'success' => CkColors.success500,
      'danger' => CkColors.error500,
      _ => CkColors.info600,
    };

    final btnIcon = switch (btn.style) {
      'success' => HugeIcons.strokeRoundedCheckmarkCircle01,
      'danger' => HugeIcons.strokeRoundedCancel01,
      _ => HugeIcons.strokeRoundedCheckmarkCircle01,
    };

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: SizedBox(
        width: double.infinity,
        child: GestureDetector(
          onTap: () => _onActionTap(btn),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppCurves.standard,
            padding: const EdgeInsets.symmetric(vertical: 14),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [btnColor, btnColor.withValues(alpha: 0.85)],
              ),
              borderRadius: BorderRadius.circular(AppRadius.lg),
              boxShadow: [
                BoxShadow(
                  color: btnColor.withValues(alpha: 0.3),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(btnIcon, color: CkColors.neutral0, size: 18),
                const SizedBox(width: 8),
                Text(
                  btn.label,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: AppTypography.textMd,
                    fontWeight: AppTypography.semibold,
                    color: CkColors.neutral0,
                    letterSpacing: AppTypography.trackingWide,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _onActionTap(ChatActionButton btn) {
    final isDestructive = btn.style == 'danger';
    final t = widget.t;
    final btnColor = switch (btn.style) {
      'success' => CkColors.success500,
      'danger' => CkColors.error500,
      _ => CkColors.info600,
    };

    showAppDialog(
      context: context,
      title: btn.label,
      description:
          _data.description ??
          t['chat_action_continue'] ??
          'Do you want to continue?',
      icon: isDestructive
          ? HugeIcons.strokeRoundedAlert01
          : HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      destructive: isDestructive,
      accentColor: btnColor,
      okCallback: () {
        // Same label-over-value reasoning as `_onOptionTap`. Buttons
        // typically already use a human-readable label (e.g. "Confirmar
        // reserva") so this is mostly a safety belt for consistency.
        widget.onActionSelected?.call(btn.label);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // DATE PICKER (Material calendar — greys out non-`available_dates`)
  // ═══════════════════════════════════════════════════════════════════════════

  /// Whitelist set built from `available_dates` for fast O(1) lookup in the
  /// `selectableDayPredicate`. When the agent didn't whitelist anything,
  /// every day in the [minDate, maxDate] window is selectable.
  Set<DateTime>? _availableDateSet() {
    if (_data.availableDates.isEmpty) return null;
    final out = <DateTime>{};
    for (final raw in _data.availableDates) {
      final d = DateTime.tryParse(raw);
      if (d != null) {
        // Normalise to date-only to avoid TZ comparisons biting us when
        // the predicate runs against `DateTime(year, month, day)` values.
        out.add(DateTime(d.year, d.month, d.day));
      }
    }
    return out;
  }

  Widget _buildDatePicker(bool isDark) {
    final today = DateTime.now();
    final todayDate = DateTime(today.year, today.month, today.day);
    final firstDate = DateTime.tryParse(_data.minDate ?? '') ?? todayDate;
    final lastDate = DateTime.tryParse(_data.maxDate ?? '') ??
        todayDate.add(const Duration(days: 60));
    final whitelist = _availableDateSet();

    // Pick a sensible initial day: first whitelisted day if any, else
    // firstDate. Otherwise CalendarDatePicker throws when initialDate isn't
    // selectable (e.g. today is outside the available_dates).
    DateTime initial = firstDate;
    if (whitelist != null && whitelist.isNotEmpty) {
      final sorted = whitelist.toList()..sort();
      initial = sorted.firstWhere(
        (d) => !d.isBefore(firstDate) && !d.isAfter(lastDate),
        orElse: () => sorted.first,
      );
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8),
      child: Theme(
        // CalendarDatePicker takes its colour cues from the ambient theme.
        // We override just the colorScheme.primary so the selected day chip
        // matches the rest of the chat_action UI (indigo) instead of the
        // app's global accent.
        data: Theme.of(context).copyWith(
          colorScheme: Theme.of(context).colorScheme.copyWith(
                primary: CkColors.primary500,
                onPrimary: CkColors.neutral0,
              ),
        ),
        // Fixed dimensions are required because the parent ChatMessageRow
        // wraps bubble content in `IntrinsicWidth`, and CalendarDatePicker
        // contains an internal GridView (a viewport) — viewports throw on
        // intrinsic-dimension queries. 320×340 matches Material's standard
        // calendar size and fits inside the bubble's 420 maxWidth.
        child: SizedBox(
          width: 320,
          height: 340,
          child: CalendarDatePicker(
            initialDate: initial,
            firstDate: firstDate,
            lastDate: lastDate,
            selectableDayPredicate: whitelist == null
                ? null
                : (d) => whitelist.contains(DateTime(d.year, d.month, d.day)),
            onDateChanged: _onDateTap,
          ),
        ),
      ),
    );
  }

  void _onDateTap(DateTime picked) {
    // Format ISO `YYYY-MM-DD` — what the agent gets back next turn.
    final iso = '${picked.year.toString().padLeft(4, '0')}-'
        '${picked.month.toString().padLeft(2, '0')}-'
        '${picked.day.toString().padLeft(2, '0')}';
    final t = widget.t;

    // Human-friendly label for the confirm dialog.
    const months = [
      'enero', 'febrero', 'marzo', 'abril', 'mayo', 'junio',
      'julio', 'agosto', 'septiembre', 'octubre', 'noviembre', 'diciembre',
    ];
    final label = '${picked.day} de ${months[picked.month - 1]}';

    setState(() => _selectedValue = iso);
    showAppDialog(
      context: context,
      title: label,
      description:
          '${t['chat_action_selected'] ?? 'You selected:'} $label',
      icon: HugeIcons.strokeRoundedCalendar03,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      accentColor: CkColors.primary500,
      okCallback: () {
        widget.onActionSelected?.call(iso);
      },
      cancelCallback: () {
        setState(() => _selectedValue = null);
      },
    );
  }

  // ═══════════════════════════════════════════════════════════════════════════
  // PROFILE CARDS (vertical list of rich cards — people / contacts / employees)
  // ═══════════════════════════════════════════════════════════════════════════

  Widget _buildProfileCards(bool isDark) {
    if (_data.cards.isEmpty) return const SizedBox.shrink();

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        children: [
          for (int i = 0; i < _data.cards.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            _buildSingleProfileCard(_data.cards[i], isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildSingleProfileCard(ChatActionProfileCard card, bool isDark) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
        borderRadius: BorderRadius.circular(AppRadius.lg),
        border: Border.all(
          color: isDark
              ? CkBnk.bnk2
              : CkColors.neutral200,
        ),
      ),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Photo ────────────────────────────────────────────────
              Container(
                width: 64,
                height: 80,
                decoration: BoxDecoration(
                  color: isDark
                      ? CkBnk.bnk2
                      : CkColors.neutral100,
                  borderRadius: BorderRadius.circular(AppRadius.md),
                ),
                clipBehavior: Clip.antiAlias,
                child: card.image != null
                    ? CachedNetworkImage(
                        imageUrl: card.image!,
                        fit: BoxFit.cover,
                        placeholder: (_, _) =>
                            _AvatarPlaceholder(label: card.title, isDark: isDark),
                        errorWidget: (_, _, _) =>
                            _AvatarPlaceholder(label: card.title, isDark: isDark),
                      )
                    : _AvatarPlaceholder(label: card.title, isDark: isDark),
              ),
              const SizedBox(width: 12),
              // ── Header info ──────────────────────────────────────────
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (card.tag != null) ...[
                      Text(
                        card.tag!,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 10,
                          fontWeight: AppTypography.semibold,
                          letterSpacing: 0.6,
                          color: CkColors.primary500,
                        ),
                      ),
                      const SizedBox(height: 4),
                    ],
                    Text(
                      card.title,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textMd,
                        fontWeight: AppTypography.semibold,
                        color: isDark
                            ? CkColors.neutral0
                            : CkColors.neutral900,
                      ),
                    ),
                    if (card.subtitle != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          card.subtitle!,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: AppTypography.textSm,
                            color: isDark
                                ? CkColors.neutral400
                                : CkColors.neutral500,
                          ),
                        ),
                      ),
                    if (card.organization != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          card.organization!,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: AppTypography.textSm,
                            fontWeight: AppTypography.semibold,
                            color: CkColors.primary500,
                          ),
                        ),
                      ),
                    if (card.location != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Row(
                          children: [
                            Icon(
                              HugeIcons.strokeRoundedLocation01,
                              size: 12,
                              color: isDark
                                  ? CkColors.neutral400
                                  : CkColors.neutral500,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                card.location!,
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: AppTypography.textXs,
                                  color: isDark
                                      ? CkColors.neutral400
                                      : CkColors.neutral500,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          if (card.badges.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: card.badges
                  .map(
                    (b) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.primary500.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(AppRadius.full),
                      ),
                      child: Text(
                        b,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textXs,
                          fontWeight: AppTypography.medium,
                          color: CkColors.primary500,
                        ),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ],
          if (card.primaryButton != null || card.secondaryButton != null) ...[
            const SizedBox(height: 12),
            Row(
              children: [
                if (card.primaryButton != null)
                  Expanded(
                    child: _CardButton(
                      btn: card.primaryButton!,
                      isPrimary: true,
                      isDark: isDark,
                      onTap: () => _onCardButtonTap(card, card.primaryButton!),
                    ),
                  ),
                if (card.primaryButton != null && card.secondaryButton != null)
                  const SizedBox(width: 8),
                if (card.secondaryButton != null)
                  Expanded(
                    child: _CardButton(
                      btn: card.secondaryButton!,
                      isPrimary: false,
                      isDark: isDark,
                      onTap: () => _onCardButtonTap(card, card.secondaryButton!),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _onCardButtonTap(
    ChatActionProfileCard card,
    ChatActionButton btn,
  ) {
    final t = widget.t;
    final btnColor = switch (btn.style) {
      'success' => CkColors.success500,
      'danger' => CkColors.error500,
      _ => CkColors.info600,
    };

    showAppDialog(
      context: context,
      title: btn.label,
      description: '${t['chat_action_selected'] ?? 'You selected:'} ${btn.label} — ${card.title}',
      icon: HugeIcons.strokeRoundedCheckmarkCircle01,
      okText: t['confirm'] ?? 'Confirm',
      cancelText: t['cancel'] ?? 'Cancel',
      accentColor: btnColor,
      okCallback: () {
        // Send the button's value back. Convention: encode the card's
        // identity in the value (e.g. "Agendar con Gonzalo") so greg has
        // enough context to act on the next turn without needing to
        // disambiguate from a list of identical labels.
        widget.onActionSelected?.call(btn.value);
      },
    );
  }
}

// ─── Helper widgets ──────────────────────────────────────────────────────────

class _AvatarPlaceholder extends StatelessWidget {
  final String label;
  final bool isDark;

  const _AvatarPlaceholder({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      color: isDark ? CkColors.neutral700 : CkColors.neutral200,
      alignment: Alignment.center,
      child: Text(
        label.isNotEmpty ? label[0].toUpperCase() : '?',
        style: TextStyle(fontFamily: 'GoogleSansFlex', 
          fontSize: 18,
          fontWeight: AppTypography.semibold,
          color: isDark ? CkColors.white70 : CkColors.neutral600,
        ),
      ),
    );
  }
}

class _ErrorCard extends StatelessWidget {
  final bool isMe;
  final String? errorText;

  const _ErrorCard({required this.isMe, this.errorText});

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk1 : CkColors.neutral100,
        borderRadius: BorderRadius.circular(AppRadius.md),
        border: Border.all(color: CkColors.error400.withValues(alpha: 0.4)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            HugeIcons.strokeRoundedAlert01,
            size: 16,
            color: CkColors.error400,
          ),
          const SizedBox(width: 8),
          Text(
            errorText ?? 'Could not load action',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: AppTypography.textSm,
              color: CkColors.error400,
            ),
          ),
        ],
      ),
    );
  }
}

class _CardButton extends StatelessWidget {
  final ChatActionButton btn;
  final bool isPrimary;
  final bool isDark;
  final VoidCallback onTap;

  const _CardButton({
    required this.btn,
    required this.isPrimary,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final accent = switch (btn.style) {
      'success' => CkColors.success500,
      'danger' => CkColors.error500,
      _ => CkColors.info600,
    };

    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: isPrimary
              ? null
              : (isDark
                    ? CkBnk.bnk2
                    : CkColors.neutral100),
          gradient: isPrimary
              ? LinearGradient(colors: [accent, accent.withValues(alpha: 0.85)])
              : null,
          borderRadius: BorderRadius.circular(AppRadius.md),
          border: isPrimary
              ? null
              : Border.all(
                  color: isDark
                      ? CkColors.neutral700
                      : CkColors.neutral200,
                ),
        ),
        alignment: Alignment.center,
        child: Text(
          btn.label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: AppTypography.textSm,
            fontWeight: AppTypography.semibold,
            color: isPrimary
                ? CkColors.neutral0
                : (isDark ? CkColors.neutral0 : CkColors.neutral900),
          ),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
    );
  }
}
