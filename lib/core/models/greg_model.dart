import 'dart:convert';

class GregModel {
  final int id;
  final int businessId; // Added back
  final String? instructions;
  // Not used, shoudl remove soon
  final String cancellations;
  final bool allowRescheduling;
  final bool cancellationMotive;
  final List<String> procedures;
  final String? postBookingProcedures;
  final String privacyPolicy;
  final String paymentPolicy;
  final List<String> acceptedPaymentMethods;
  final bool requirePaymentProof;
  final String refundPolicy;
  final String? refundPolicyDetails;
  final int escalationTimeMinutes;
  final List<String> cancellationDocuments;
  final List<String> blacklist; // Added back
  final List<Map<String, String>> excludedPhones;
  final List<Map<String, String>> library;
  final String conversationTone;
  final bool notifications;
  final bool active;

  // Added missing fields from backend
  final String saveInformation;
  final bool askForConsent;
  final String? informationNotToShare;
  final List<Map<String, String>>? customPolicies;
  // Subscriptions
  final String? nextBillingDate; // New field from backend
  final bool subscriptionActive;
  final String? subscriptionPlan;
  final double subscriptionPrice;
  final String subscriptionCurrency;
  final bool cancelAtPeriodEnd;
  final String? subscriptionCancelsOn;

  // Interactive UI configuration — read by connek-agents fetch_greg_gate
  // every turn and injected into the system prompt to bias chat_action use.
  // See migration 20260508_greg_interactive_ui.sql.
  //   * interactiveUiMode: 'aggressive' | 'balanced' | 'text_only'
  //   * defaultQuickReplies: pre-built chip groups (configured in admin web)
  //   * agentHandoffCards: profile-card defs for human escalation
  // The mobile UI exposes only the mode toggle; the JSON arrays are managed
  // from connek-admin so we keep them as raw lists here.
  final String interactiveUiMode;
  final List<dynamic> defaultQuickReplies;
  final List<dynamic> agentHandoffCards;

  // Per-workflow toggles. Default to true so legacy rows (pre-migration
  // 20260509) keep their previous always-on behavior. PURCHASES is not
  // toggleable in this iteration — payment routing stays hardcoded ON.
  final bool enableBookingsFlow;
  final bool enableInvoicesFlow;
  final bool enableQualifyingFlow;

  // Per-business string overrides for the user-facing copy hardcoded in
  // Greg's workflow prompts. Schema documented in migration
  // 20260510_greg_workflow_copy.sql. Empty/missing keys fall back to
  // the literal default in prompts.py — non-breaking for existing
  // businesses that haven't customized copy.
  final Map<String, dynamic> workflowCopy;

  GregModel({
    required this.id,
    this.businessId = 0,
    this.cancellations = '',
    this.allowRescheduling = false,
    this.cancellationMotive = false,
    this.procedures = const [],
    this.instructions = '',
    this.postBookingProcedures,
    this.privacyPolicy = '',
    this.paymentPolicy = '',
    this.acceptedPaymentMethods = const [],
    this.requirePaymentProof = false,
    this.refundPolicy = '',
    this.refundPolicyDetails,
    this.escalationTimeMinutes = 0,
    this.cancellationDocuments = const [],
    this.blacklist = const [],
    this.excludedPhones = const [],
    this.library = const [],
    this.conversationTone = 'friendly',
    this.notifications = true,
    this.active = true,
    this.saveInformation = 'nothing',
    this.askForConsent = false,
    this.informationNotToShare,
    this.customPolicies,
    this.nextBillingDate,
    this.subscriptionActive = false,
    this.subscriptionPlan,
    this.subscriptionPrice = 0.0,
    this.subscriptionCurrency = 'USD',
    this.cancelAtPeriodEnd = false,
    this.subscriptionCancelsOn,
    this.interactiveUiMode = 'balanced',
    this.defaultQuickReplies = const [],
    this.agentHandoffCards = const [],
    this.enableBookingsFlow = true,
    this.enableInvoicesFlow = true,
    this.enableQualifyingFlow = true,
    this.workflowCopy = const {},
  });

  static List<T> _parseList<T>(
    dynamic jsonValue, [
    T Function(dynamic)? mapper,
  ]) {
    if (jsonValue == null) return [];
    List<dynamic> list;
    if (jsonValue is String) {
      try {
        final decoded = json.decode(jsonValue);
        if (decoded is List) {
          list = decoded;
        } else {
          return [];
        }
      } catch (e) {
        return [];
      }
    } else if (jsonValue is List) {
      list = jsonValue;
    } else {
      return [];
    }

    if (mapper != null) {
      return list.map((e) => mapper(e)).toList();
    }
    return list.cast<T>();
  }

  factory GregModel.fromJson(Map<String, dynamic> map) {
    // Debug print to verify backend response
    // debugPrint('🔍 GregModel JSON RAW: $map');
    // debugPrint(
    //   '🔍 GregModel SubActiveRaw: ${map['subscription_active']} (Type: ${map['subscription_active'].runtimeType})',
    // );

    return GregModel(
      id: map['id'] as int? ?? 0,
      businessId: map['business_id'] as int? ?? 0,
      cancellations:
          map['cancellations'] as String? ??
          map['cancellation_policy'] as String? ??
          '',
      allowRescheduling: map['allow_rescheduling'] as bool? ?? false,
      cancellationMotive: map['cancellation_motive'] as bool? ?? false,
      procedures: _parseList<String>(map['procedures'], (e) => e.toString()),
      instructions: map['instructions'] as String?,
      postBookingProcedures: map['post_booking_procedures'] as String?,
      privacyPolicy: map['privacy_policy'] as String? ?? '',
      paymentPolicy: map['payment_policy'] as String? ?? '',
      acceptedPaymentMethods: _parseList<String>(
        map['accepted_payment_methods'],
        (e) => e.toString(),
      ),
      requirePaymentProof: map['require_payment_proof'] as bool? ?? false,
      refundPolicy: map['refund_policy'] as String? ?? '',
      refundPolicyDetails: map['refund_policy_details'] as String?,
      escalationTimeMinutes: map['escalation_time_minutes'] as int? ?? 0,
      cancellationDocuments: _parseList<String>(
        map['cancellation_documents'],
        (e) => e.toString(),
      ),
      blacklist: _parseList<String>(
        map['blacklist'] ?? map['black_list'],
        (e) => e.toString(),
      ),
      excludedPhones: _parseList<Map<String, String>>(map['excluded_phones'], (
        e,
      ) {
        if (e is Map) {
          return e.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
        return {};
      }),
      library: _parseList<Map<String, String>>(map['library'], (e) {
        if (e is Map) {
          return e.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
        return {};
      }),
      conversationTone: map['conversation_tone'] as String? ?? 'friendly',
      notifications: map['notifications'] as bool? ?? true,
      active: map['active'] as bool? ?? true,
      saveInformation: map['save_information'] as String? ?? 'nothing',
      askForConsent: map['ask_for_consent'] as bool? ?? false,
      informationNotToShare: map['information_not_to_share'] as String?,
      customPolicies: _parseList<Map<String, String>>(map['custom_policies'], (
        e,
      ) {
        if (e is Map) {
          return e.map((k, v) => MapEntry(k.toString(), v.toString()));
        }
        return {};
      }),
      nextBillingDate: map['next_billing_date'] as String?,
      subscriptionActive: map['subscription_active'] as bool? ?? false,
      subscriptionPlan: map['subscription_plan'] as String?,
      subscriptionPrice: (map['subscription_price'] as num? ?? 0.0).toDouble(),
      subscriptionCurrency: map['subscription_currency'] as String? ?? 'USD',
      cancelAtPeriodEnd: map['cancel_at_period_end'] as bool? ?? false,
      subscriptionCancelsOn: map['subscription_cancels_on'] as String?,
      // Reuses the same lenient list parser used for blacklist/library.
      // Old DB rows without the column return null → defaults to 'balanced'
      // and empty arrays, matching the migration default.
      interactiveUiMode:
          map['interactive_ui_mode'] as String? ?? 'balanced',
      defaultQuickReplies: _parseList<dynamic>(map['default_quick_replies']),
      agentHandoffCards: _parseList<dynamic>(map['agent_handoff_cards']),
      enableBookingsFlow: map['enable_bookings_flow'] as bool? ?? true,
      enableInvoicesFlow: map['enable_invoices_flow'] as bool? ?? true,
      enableQualifyingFlow: map['enable_qualifying_flow'] as bool? ?? true,
      workflowCopy: _parseMap(map['workflow_copy']),
    );
  }

  /// Tolerant parse for JSONB columns: Supabase returns them already-decoded
  /// as a string-keyed dynamic map, but a malformed row could deliver a
  /// string instead. Defaults to empty so a bad row doesn't break the page.
  static Map<String, dynamic> _parseMap(dynamic raw) {
    if (raw == null) return {};
    if (raw is Map) return Map<String, dynamic>.from(raw);
    if (raw is String) {
      try {
        final decoded = json.decode(raw);
        if (decoded is Map) return Map<String, dynamic>.from(decoded);
      } catch (_) {}
    }
    return {};
  }

  Map<String, dynamic> toJson() {
    return {
      'cancellations': cancellations,
      'business_id': businessId,
      'allow_rescheduling': allowRescheduling,
      'cancellation_motive': cancellationMotive,
      'procedures': procedures,
      'instructions': instructions,
      'post_booking_procedures': postBookingProcedures,
      'privacy_policy': privacyPolicy,
      'payment_policy': paymentPolicy,
      'accepted_payment_methods': acceptedPaymentMethods,
      'require_payment_proof': requirePaymentProof,
      'refund_policy': refundPolicy,
      'refund_policy_details': refundPolicyDetails,
      'escalation_time_minutes': escalationTimeMinutes,
      'cancellation_documents': cancellationDocuments,
      'blacklist': blacklist,
      'excluded_phones': excludedPhones,
      'library': library,
      'conversation_tone': conversationTone,
      'notifications': notifications,
      'active': active,
      'save_information': saveInformation,
      'ask_for_consent': askForConsent,
      'information_not_to_share': informationNotToShare,
      'custom_policies': customPolicies,
      'next_billing_date': nextBillingDate,
      'subscription_active': subscriptionActive,
      'subscription_plan': subscriptionPlan,
      'subscription_price': subscriptionPrice,
      'subscription_currency': subscriptionCurrency,
      'cancel_at_period_end': cancelAtPeriodEnd,
      'subscription_cancels_on': subscriptionCancelsOn,
      'interactive_ui_mode': interactiveUiMode,
      'default_quick_replies': defaultQuickReplies,
      'agent_handoff_cards': agentHandoffCards,
      'enable_bookings_flow': enableBookingsFlow,
      'enable_invoices_flow': enableInvoicesFlow,
      'enable_qualifying_flow': enableQualifyingFlow,
      'workflow_copy': workflowCopy,
    };
  }

  GregModel copyWith({
    int? businessId,
    String? cancellations,
    bool? allowRescheduling,
    bool? cancellationMotive,
    List<String>? procedures,
    String? instructions,
    String? postBookingProcedures,
    String? privacyPolicy,
    String? paymentPolicy,
    List<String>? acceptedPaymentMethods,
    bool? requirePaymentProof,
    String? refundPolicy,
    String? refundPolicyDetails,
    int? escalationTimeMinutes,
    List<String>? cancellationDocuments,
    List<String>? blacklist,
    List<Map<String, String>?>? excludedPhones,
    List<Map<String, String>?>? library,
    String? conversationTone,
    bool? notifications,
    bool? active,
    String? saveInformation,
    bool? askForConsent,
    String? informationNotToShare,
    List<Map<String, String>>? customPolicies,
    String? nextBillingDate,
    bool? subscriptionActive,
    String? subscriptionPlan,
    double? subscriptionPrice,
    String? subscriptionCurrency,
    bool? cancelAtPeriodEnd,
    String? subscriptionCancelsOn,
    String? interactiveUiMode,
    List<dynamic>? defaultQuickReplies,
    List<dynamic>? agentHandoffCards,
    bool? enableBookingsFlow,
    bool? enableInvoicesFlow,
    bool? enableQualifyingFlow,
    Map<String, dynamic>? workflowCopy,
  }) {
    return GregModel(
      id: id,
      businessId: businessId ?? this.businessId,
      cancellations: cancellations ?? this.cancellations,
      allowRescheduling: allowRescheduling ?? this.allowRescheduling,
      cancellationMotive: cancellationMotive ?? this.cancellationMotive,
      procedures: procedures ?? this.procedures,
      instructions: instructions ?? this.instructions,
      postBookingProcedures:
          postBookingProcedures ?? this.postBookingProcedures,
      privacyPolicy: privacyPolicy ?? this.privacyPolicy,
      paymentPolicy: paymentPolicy ?? this.paymentPolicy,
      acceptedPaymentMethods:
          acceptedPaymentMethods ?? this.acceptedPaymentMethods,
      requirePaymentProof: requirePaymentProof ?? this.requirePaymentProof,
      refundPolicy: refundPolicy ?? this.refundPolicy,
      refundPolicyDetails: refundPolicyDetails ?? this.refundPolicyDetails,
      escalationTimeMinutes:
          escalationTimeMinutes ?? this.escalationTimeMinutes,
      cancellationDocuments:
          cancellationDocuments ?? this.cancellationDocuments,
      blacklist: blacklist ?? this.blacklist,
      excludedPhones:
          excludedPhones?.map((e) => e ?? {}).toList() ?? this.excludedPhones,
      library: library?.map((e) => e ?? {}).toList() ?? this.library,
      conversationTone: conversationTone ?? this.conversationTone,
      notifications: notifications ?? this.notifications,
      active: active ?? this.active,
      saveInformation: saveInformation ?? this.saveInformation,
      askForConsent: askForConsent ?? this.askForConsent,
      informationNotToShare:
          informationNotToShare ?? this.informationNotToShare,
      customPolicies: customPolicies ?? this.customPolicies,
      nextBillingDate: nextBillingDate ?? this.nextBillingDate,
      subscriptionActive: subscriptionActive ?? this.subscriptionActive,
      subscriptionPlan: subscriptionPlan ?? this.subscriptionPlan,
      subscriptionPrice: subscriptionPrice ?? this.subscriptionPrice,
      subscriptionCurrency: subscriptionCurrency ?? this.subscriptionCurrency,
      cancelAtPeriodEnd: cancelAtPeriodEnd ?? this.cancelAtPeriodEnd,
      subscriptionCancelsOn:
          subscriptionCancelsOn ?? this.subscriptionCancelsOn,
      interactiveUiMode: interactiveUiMode ?? this.interactiveUiMode,
      defaultQuickReplies: defaultQuickReplies ?? this.defaultQuickReplies,
      agentHandoffCards: agentHandoffCards ?? this.agentHandoffCards,
      enableBookingsFlow: enableBookingsFlow ?? this.enableBookingsFlow,
      enableInvoicesFlow: enableInvoicesFlow ?? this.enableInvoicesFlow,
      enableQualifyingFlow: enableQualifyingFlow ?? this.enableQualifyingFlow,
      workflowCopy: workflowCopy ?? this.workflowCopy,
    );
  }
}
