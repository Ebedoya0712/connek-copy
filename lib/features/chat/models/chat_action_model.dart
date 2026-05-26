/// Data model for interactive chat actions.
///
/// A [ChatActionData] is sent as JSON inside a chat message with
/// `contentType: 'chat_action'`. The widget layer parses the JSON and renders
/// the appropriate interactive UI (selection chips, action buttons, etc.).
///
/// ## JSON shapes
///
/// ### single-selection (with optional images)
/// ```json
/// {
///   "action": "single-selection",
///   "title": "¿Con quién te gustaría reservar?",
///   "options": [
///     { "label": "Carlos", "value": "carlos", "image": "https://..." },
///     { "label": "Ana",    "value": "ana",    "image": "https://..." }
///   ]
/// }
/// ```
///
/// ### one-action (pay, confirm, cancel, etc.)
/// ```json
/// {
///   "action": "one-action",
///   "title": "Resumen de tu reserva",
///   "description": "Servicio: Corte\nDía: Mañana\nHora: 11:30 AM",
///   "button": { "label": "Confirmar booking", "value": "confirm_booking" }
/// }
/// ```
///
/// ### date-picker (Material calendar)
/// ```json
/// {
///   "action": "date-picker",
///   "title": "¿Qué día te queda mejor?",
///   "available_dates": ["2026-04-29", "2026-04-30", "2026-05-02"],
///   "min_date": "2026-04-29",
///   "max_date": "2026-05-30"
/// }
/// ```
/// When the user taps a date the value sent back is the ISO `YYYY-MM-DD`.
///
/// ### multi-selection (chips with multi-pick + confirm button)
/// ```json
/// {
///   "action": "multi-selection",
///   "title": "¿En qué situación te encuentras?",
///   "description": "Puedes elegir varias.",
///   "options": [
///     { "label": "Nuevo comprador", "value": "Nuevo comprador" },
///     { "label": "Inversionista",   "value": "Inversionista" }
///   ],
///   "confirm_label": "Confirmar selección"
/// }
/// ```
/// When the user confirms, the value sent back is the comma-joined labels
/// of the picked options (e.g. `"Nuevo comprador, Inversionista"`).
///
/// ### profile-cards (rich list of people/contacts/employees)
/// ```json
/// {
///   "action": "profile-cards",
///   "title": "Te recomiendo a estos brokers",
///   "cards": [
///     {
///       "image": "https://.../gonzalo.jpg",
///       "tag": "AGENTE INMOBILIARIO",
///       "title": "Gonzalo Núñez",
///       "subtitle": "Real Estate Broker",
///       "organization": "THE AGENCY",
///       "location": "Montréal",
///       "badges": ["Compra y venta · Montréal"],
///       "primary_button":   { "label": "Ver perfil",        "value": "Ver perfil de Gonzalo" },
///       "secondary_button": { "label": "Agendar con Gonzalo", "value": "Agendar con Gonzalo" }
///     }
///   ]
/// }
/// ```
library;

import 'dart:convert';

// ─── Action types ────────────────────────────────────────────────────────────

enum ChatActionType {
  singleSelection,
  multiSelection,
  oneAction,
  datePicker,
  profileCards;

  static ChatActionType fromString(String raw) => switch (raw) {
    'single-selection' => ChatActionType.singleSelection,
    'multi-selection' => ChatActionType.multiSelection,
    'one-action' => ChatActionType.oneAction,
    'date-picker' => ChatActionType.datePicker,
    'profile-cards' => ChatActionType.profileCards,
    _ => ChatActionType.oneAction,
  };

  String toJsonString() => switch (this) {
    ChatActionType.singleSelection => 'single-selection',
    ChatActionType.multiSelection => 'multi-selection',
    ChatActionType.oneAction => 'one-action',
    ChatActionType.datePicker => 'date-picker',
    ChatActionType.profileCards => 'profile-cards',
  };
}

// ─── Option item (used in single-selection) ──────────────────────────────────

class ChatActionOption {
  final String label;
  final String value;
  final String? image;

  const ChatActionOption({
    required this.label,
    required this.value,
    this.image,
  });

  factory ChatActionOption.fromJson(Map<String, dynamic> json) {
    return ChatActionOption(
      label: json['label'] as String,
      value: json['value'] as String,
      image: json['image'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'value': value,
    if (image != null) 'image': image,
  };
}

// ─── Button item (used in one-action) ────────────────────────────────────────

class ChatActionButton {
  final String label;
  final String value;
  final String? style; // 'primary' | 'success' | 'danger'

  const ChatActionButton({
    required this.label,
    required this.value,
    this.style,
  });

  factory ChatActionButton.fromJson(Map<String, dynamic> json) {
    return ChatActionButton(
      label: json['label'] as String,
      value: json['value'] as String,
      style: json['style'] as String?,
    );
  }

  Map<String, dynamic> toJson() => {
    'label': label,
    'value': value,
    if (style != null) 'style': style,
  };
}

// ─── Profile card (used in profile-cards) ────────────────────────────────────

class ChatActionProfileCard {
  final String? image;
  final String? tag;
  final String title;
  final String? subtitle;
  final String? organization;
  final String? location;
  final List<String> badges;
  final ChatActionButton? primaryButton;
  final ChatActionButton? secondaryButton;

  const ChatActionProfileCard({
    this.image,
    this.tag,
    required this.title,
    this.subtitle,
    this.organization,
    this.location,
    this.badges = const [],
    this.primaryButton,
    this.secondaryButton,
  });

  factory ChatActionProfileCard.fromJson(Map<String, dynamic> json) {
    return ChatActionProfileCard(
      image: json['image'] as String?,
      tag: json['tag'] as String?,
      title: json['title'] as String,
      subtitle: json['subtitle'] as String?,
      organization: json['organization'] as String?,
      location: json['location'] as String?,
      badges: (json['badges'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      primaryButton: json['primary_button'] != null
          ? ChatActionButton.fromJson(
              json['primary_button'] as Map<String, dynamic>,
            )
          : null,
      secondaryButton: json['secondary_button'] != null
          ? ChatActionButton.fromJson(
              json['secondary_button'] as Map<String, dynamic>,
            )
          : null,
    );
  }

  Map<String, dynamic> toJson() => {
    if (image != null) 'image': image,
    if (tag != null) 'tag': tag,
    'title': title,
    if (subtitle != null) 'subtitle': subtitle,
    if (organization != null) 'organization': organization,
    if (location != null) 'location': location,
    if (badges.isNotEmpty) 'badges': badges,
    if (primaryButton != null) 'primary_button': primaryButton!.toJson(),
    if (secondaryButton != null) 'secondary_button': secondaryButton!.toJson(),
  };
}

// ─── Main model ──────────────────────────────────────────────────────────────

class ChatActionData {
  final ChatActionType action;
  final String? title;
  final String? description;

  /// For [ChatActionType.singleSelection]
  final List<ChatActionOption> options;

  /// For [ChatActionType.oneAction]
  final ChatActionButton? button;

  /// For [ChatActionType.datePicker] — ISO `YYYY-MM-DD` strings of the days
  /// the agent considers selectable. Days outside this set render greyed
  /// out so the client can only tap a real available day. Empty/null means
  /// "any day in the [minDate, maxDate] range is selectable".
  final List<String> availableDates;

  /// For [ChatActionType.datePicker] — earliest selectable day (ISO
  /// `YYYY-MM-DD`). Falls back to today on the widget side.
  final String? minDate;

  /// For [ChatActionType.datePicker] — latest selectable day (ISO
  /// `YYYY-MM-DD`). Falls back to ~60 days out on the widget side.
  final String? maxDate;

  /// For [ChatActionType.multiSelection] — text on the bottom confirm
  /// button. Defaults to "Confirmar selección" when null.
  final String? confirmLabel;

  /// For [ChatActionType.profileCards] — the rich cards to render.
  final List<ChatActionProfileCard> cards;

  const ChatActionData({
    required this.action,
    this.title,
    this.description,
    this.options = const [],
    this.button,
    this.availableDates = const [],
    this.minDate,
    this.maxDate,
    this.confirmLabel,
    this.cards = const [],
  });

  factory ChatActionData.fromJson(Map<String, dynamic> json) {
    final actionType = ChatActionType.fromString(json['action'] as String);

    return ChatActionData(
      action: actionType,
      title: json['title'] as String?,
      description: json['description'] as String?,
      options: (json['options'] as List<dynamic>?)
              ?.map((e) => ChatActionOption.fromJson(e as Map<String, dynamic>))
              .toList() ??
          [],
      button: json['button'] != null
          ? ChatActionButton.fromJson(json['button'] as Map<String, dynamic>)
          : null,
      availableDates: (json['available_dates'] as List<dynamic>?)
              ?.map((e) => e.toString())
              .toList() ??
          const [],
      minDate: json['min_date'] as String?,
      maxDate: json['max_date'] as String?,
      confirmLabel: json['confirm_label'] as String?,
      cards: (json['cards'] as List<dynamic>?)
              ?.map(
                (e) => ChatActionProfileCard.fromJson(
                  e as Map<String, dynamic>,
                ),
              )
              .toList() ??
          const [],
    );
  }

  /// Parse directly from the message content string (JSON).
  factory ChatActionData.fromContent(String content) {
    return ChatActionData.fromJson(
      jsonDecode(content) as Map<String, dynamic>,
    );
  }

  Map<String, dynamic> toJson() => {
    'action': action.toJsonString(),
    if (title != null) 'title': title,
    if (description != null) 'description': description,
    if (options.isNotEmpty) 'options': options.map((o) => o.toJson()).toList(),
    if (button != null) 'button': button!.toJson(),
    if (availableDates.isNotEmpty) 'available_dates': availableDates,
    if (minDate != null) 'min_date': minDate,
    if (maxDate != null) 'max_date': maxDate,
    if (confirmLabel != null) 'confirm_label': confirmLabel,
    if (cards.isNotEmpty) 'cards': cards.map((c) => c.toJson()).toList(),
  };

  String toContent() => jsonEncode(toJson());
}
