import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../../../core/theme/locale_provider.dart';
import 'greg_components.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

/// Tab inside the Greg settings page that lets the business owner choose
/// how aggressively Greg uses interactive UI (chips, date-pickers,
/// profile-cards) versus plain text in the chat.
///
/// The mode is read by connek-agents `fetch_greg_gate` once per turn and
/// injected into the system prompt's `## INTERACTIVE UI MODE` section. We
/// keep the UI minimal — the JSON arrays of presets (default_quick_replies
/// and agent_handoff_cards) are managed from the connek-admin web panel,
/// not from mobile.
class GregInteractiveUiTab extends ConsumerWidget {
  final String mode;
  final ValueChanged<String> onChanged;

  // Per-workflow toggles. The business owner decides whether Greg can
  // drive bookings / invoices / qualifying for them. Off → the workflow
  // is omitted from the system prompt server-side, so Greg responds with
  // a clean apology if a client asks for that flow. Purchases is not
  // toggleable in this iteration (payment routing stays hardcoded ON).
  final bool bookingsEnabled;
  final bool invoicesEnabled;
  final bool qualifyingEnabled;
  final ValueChanged<bool> onBookingsChanged;
  final ValueChanged<bool> onInvoicesChanged;
  final ValueChanged<bool> onQualifyingChanged;

  // Per-business copy overrides. The map shape is documented in
  // migration 20260510_greg_workflow_copy.sql. Empty strings = use the
  // hardcoded default in prompts.py.
  final Map<String, dynamic> workflowCopy;
  final ValueChanged<Map<String, dynamic>> onWorkflowCopyChanged;

  const GregInteractiveUiTab({
    super.key,
    required this.mode,
    required this.onChanged,
    required this.bookingsEnabled,
    required this.invoicesEnabled,
    required this.qualifyingEnabled,
    required this.onBookingsChanged,
    required this.onInvoicesChanged,
    required this.onQualifyingChanged,
    required this.workflowCopy,
    required this.onWorkflowCopyChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).value ?? {};

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        GregCard(
          title: t['greg_ui_title'] ?? 'Selects automáticos',
          icon: HugeIcons.strokeRoundedDashboardSquare01,
          children: [
            Text(
              t['greg_ui_desc'] ??
                  'Greg puede responder con botones, chips y selectores en lugar de texto. '
                      'Mientras más agresivo el modo, menos tendrá que escribir el cliente.',
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.5),
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            GregSegmented<String>(
              options: const ['aggressive', 'balanced', 'text_only'],
              labels: [
                t['greg_ui_mode_aggressive'] ?? 'Agresivo',
                t['greg_ui_mode_balanced'] ?? 'Balanceado',
                t['greg_ui_mode_text_only'] ?? 'Solo texto',
              ],
              selected: _validMode(mode),
              onChanged: onChanged,
            ),
            const SizedBox(height: 16),
            _ModeDescription(mode: _validMode(mode)),
          ],
        ),
        const SizedBox(height: 12),
        _WorkflowCopyCard(
          workflowCopy: workflowCopy,
          onChanged: onWorkflowCopyChanged,
        ),
        const SizedBox(height: 12),
        GregCard(
          title: t['greg_flows_title'] ?? '¿Qué puede hacer Greg?',
          icon: HugeIcons.strokeRoundedToggleOn,
          children: [
            Text(
              t['greg_flows_desc'] ??
                  'Activa o desactiva cada flujo. Cuando un flujo está apagado, Greg '
                      'responderá que ese trámite no se hace por aquí y sugerirá contactar '
                      'al negocio. La función de pagos siempre está disponible.',
              style: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.5),
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 16),
            GregSwitchRow(
              title: t['greg_flow_bookings_title'] ?? 'Reservas',
              subtitle: t['greg_flow_bookings_subtitle'] ??
                  'Greg puede crear reservas: elegir servicio, fecha, hora y confirmar.',
              value: bookingsEnabled,
              loading: false,
              onChanged: onBookingsChanged,
            ),
            const SizedBox(height: 8),
            GregSwitchRow(
              title: t['greg_flow_invoices_title'] ?? 'Facturas',
              subtitle: t['greg_flow_invoices_subtitle'] ??
                  'Greg puede generar facturas de bookings completados y enviar el PDF.',
              value: invoicesEnabled,
              loading: false,
              onChanged: onInvoicesChanged,
            ),
            const SizedBox(height: 8),
            GregSwitchRow(
              title: t['greg_flow_qualifying_title'] ?? 'Calificación de clientes',
              subtitle: t['greg_flow_qualifying_subtitle'] ??
                  'En cada conversación nueva, Greg pregunta intent y necesidades '
                      'antes de pasar al flujo correcto.',
              value: qualifyingEnabled,
              loading: false,
              onChanged: onQualifyingChanged,
            ),
          ],
        ),
      ],
    );
  }

  /// Defensive: if the backend ever returns a value outside the enum
  /// (e.g. a malformed row from a manual SQL edit), fall back to balanced
  /// so the segmented control doesn't throw "selected not in options".
  String _validMode(String raw) {
    const allowed = {'aggressive', 'balanced', 'text_only'};
    return allowed.contains(raw) ? raw : 'balanced';
  }
}

class _ModeDescription extends ConsumerWidget {
  final String mode;
  const _ModeDescription({required this.mode});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final t = ref.watch(translationProvider).value ?? {};

    final (title, body) = switch (mode) {
      'aggressive' => (
        t['greg_ui_aggressive_title'] ?? 'Agresivo',
        t['greg_ui_aggressive_body'] ??
            'Cada vez que la próxima respuesta sea una opción finita (servicio, '
                'fecha, hora, empleado, sí/no), Greg la pedirá con chips o un calendario, '
                'no con texto. Solo escribe en texto cuando el cliente debe darle datos '
                'libres (nombre, correo, teléfono).',
      ),
      'text_only' => (
        t['greg_ui_text_only_title'] ?? 'Solo texto',
        t['greg_ui_text_only_body'] ??
            'Greg nunca usa chips ni botones. Cada pregunta se hace en texto plano. '
                'Útil cuando el cliente está en un canal sin UI rica (WhatsApp).',
      ),
      _ => (
        t['greg_ui_balanced_title'] ?? 'Balanceado',
        t['greg_ui_balanced_body'] ??
            'Greg usa chips para los casos obvios (servicios, horarios, perfiles de '
                'agente). Para el resto responde en texto plano. Es el modo por defecto.',
      ),
    };

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: CkColors.white12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              color: CkColors.neutral0,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.65),
              fontSize: 12,
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }
}

/// Editor for the user-facing copy strings Greg uses inside chat_action
/// widgets. Shape mirrors the JSONB column documented in migration
/// 20260510_greg_workflow_copy.sql:
///
///   { booking:    { confirm_button: str },
///     purchase:   { confirm_button: str },
///     invoice:    { confirm_button: str },
///     qualifying: { intent_question: str,
///                   intent_labels: { booking, purchase, invoice, info } } }
///
/// We expose seven text fields. Empty fields are stored as missing keys
/// so the prompt falls back to the literal default (no override emitted).
/// Stateful so the TextEditingControllers survive rebuilds when the
/// parent tab swaps card order.
class _WorkflowCopyCard extends ConsumerStatefulWidget {
  final Map<String, dynamic> workflowCopy;
  final ValueChanged<Map<String, dynamic>> onChanged;

  const _WorkflowCopyCard({
    required this.workflowCopy,
    required this.onChanged,
  });

  @override
  ConsumerState<_WorkflowCopyCard> createState() => _WorkflowCopyCardState();
}

class _WorkflowCopyCardState extends ConsumerState<_WorkflowCopyCard> {
  late final TextEditingController _bookingServiceTitle;
  late final TextEditingController _bookingDateTitle;
  late final TextEditingController _bookingBtn;
  // Boolean: when false, Greg drops the price suffix from service chips.
  late bool _showServicePrice;
  late final TextEditingController _purchaseProductTitle;
  late final TextEditingController _purchaseQtyTitle;
  late final TextEditingController _purchasePaymentTitle;
  late final TextEditingController _purchaseBtn;
  late final TextEditingController _invoiceBookingTitle;
  late final TextEditingController _invoiceBtn;
  late final TextEditingController _qualifyingQuestion;
  late final TextEditingController _qualifierQuestion;
  late final TextEditingController _intentBookingLabel;
  late final TextEditingController _intentPurchaseLabel;
  late final TextEditingController _intentInvoiceLabel;
  late final TextEditingController _intentInfoLabel;

  @override
  void initState() {
    super.initState();
    final wc = widget.workflowCopy;
    String readField(String section, String key) {
      final s = wc[section];
      if (s is Map) {
        final v = s[key];
        if (v is String) return v;
      }
      return '';
    }

    String readNested(String key) {
      final q = wc['qualifying'];
      if (q is Map) {
        final labels = q['intent_labels'];
        if (labels is Map) {
          final v = labels[key];
          if (v is String) return v;
        }
      }
      return '';
    }

    _bookingServiceTitle = TextEditingController(
      text: readField('booking', 'service_pick_title'),
    );
    _bookingDateTitle = TextEditingController(
      text: readField('booking', 'date_picker_title'),
    );
    _bookingBtn = TextEditingController(text: readField('booking', 'confirm_button'));
    // show_service_price defaults to true when missing — matches the
    // current behavior where Greg always lists prices on chips.
    final bookingSection = widget.workflowCopy['booking'];
    final rawShowPrice = bookingSection is Map ? bookingSection['show_service_price'] : null;
    _showServicePrice = rawShowPrice is bool ? rawShowPrice : true;

    _purchaseProductTitle = TextEditingController(
      text: readField('purchase', 'product_pick_title'),
    );
    _purchaseQtyTitle = TextEditingController(
      text: readField('purchase', 'qty_pick_title'),
    );
    _purchasePaymentTitle = TextEditingController(
      text: readField('purchase', 'payment_pick_title'),
    );
    _purchaseBtn = TextEditingController(text: readField('purchase', 'confirm_button'));

    _invoiceBookingTitle = TextEditingController(
      text: readField('invoice', 'booking_pick_title'),
    );
    _invoiceBtn = TextEditingController(text: readField('invoice', 'confirm_button'));

    _qualifyingQuestion = TextEditingController(text: readField('qualifying', 'intent_question'));
    _qualifierQuestion = TextEditingController(
      text: readField('qualifying', 'qualifier_question'),
    );
    _intentBookingLabel = TextEditingController(text: readNested('booking'));
    _intentPurchaseLabel = TextEditingController(text: readNested('purchase'));
    _intentInvoiceLabel = TextEditingController(text: readNested('invoice'));
    _intentInfoLabel = TextEditingController(text: readNested('info'));

    for (final c in [
      _bookingServiceTitle,
      _bookingDateTitle,
      _bookingBtn,
      _purchaseProductTitle,
      _purchaseQtyTitle,
      _purchasePaymentTitle,
      _purchaseBtn,
      _invoiceBookingTitle,
      _invoiceBtn,
      _qualifyingQuestion,
      _qualifierQuestion,
      _intentBookingLabel,
      _intentPurchaseLabel,
      _intentInvoiceLabel,
      _intentInfoLabel,
    ]) {
      c.addListener(_emit);
    }
  }

  @override
  void dispose() {
    _bookingServiceTitle.dispose();
    _bookingDateTitle.dispose();
    _bookingBtn.dispose();
    _purchaseProductTitle.dispose();
    _purchaseQtyTitle.dispose();
    _purchasePaymentTitle.dispose();
    _purchaseBtn.dispose();
    _invoiceBookingTitle.dispose();
    _invoiceBtn.dispose();
    _qualifyingQuestion.dispose();
    _qualifierQuestion.dispose();
    _intentBookingLabel.dispose();
    _intentPurchaseLabel.dispose();
    _intentInvoiceLabel.dispose();
    _intentInfoLabel.dispose();
    super.dispose();
  }

  /// Emit the JSONB shape upstream every time any field changes. We strip
  /// empty strings so the saved JSON only contains meaningful overrides —
  /// keeps the prompt free of empty labels and the saved row tidy.
  void _emit() {
    final out = <String, dynamic>{};

    void putValue(String section, String key, String v) {
      final t = v.trim();
      if (t.isEmpty) return;
      out.putIfAbsent(section, () => <String, dynamic>{});
      (out[section] as Map<String, dynamic>)[key] = t;
    }

    putValue('booking', 'service_pick_title', _bookingServiceTitle.text);
    putValue('booking', 'date_picker_title', _bookingDateTitle.text);
    putValue('booking', 'confirm_button', _bookingBtn.text);
    // Only persist show_service_price when it deviates from the default
    // (true). Storing the default as an explicit value just bloats the
    // JSON without changing prompt behavior.
    if (!_showServicePrice) {
      out.putIfAbsent('booking', () => <String, dynamic>{});
      (out['booking'] as Map<String, dynamic>)['show_service_price'] = false;
    }

    putValue('purchase', 'product_pick_title', _purchaseProductTitle.text);
    putValue('purchase', 'qty_pick_title', _purchaseQtyTitle.text);
    putValue('purchase', 'payment_pick_title', _purchasePaymentTitle.text);
    putValue('purchase', 'confirm_button', _purchaseBtn.text);

    putValue('invoice', 'booking_pick_title', _invoiceBookingTitle.text);
    putValue('invoice', 'confirm_button', _invoiceBtn.text);

    putValue('qualifying', 'intent_question', _qualifyingQuestion.text);
    putValue('qualifying', 'qualifier_question', _qualifierQuestion.text);

    final intentLabels = <String, dynamic>{};
    void putLabel(String key, String v) {
      final t = v.trim();
      if (t.isNotEmpty) intentLabels[key] = t;
    }
    putLabel('booking', _intentBookingLabel.text);
    putLabel('purchase', _intentPurchaseLabel.text);
    putLabel('invoice', _intentInvoiceLabel.text);
    putLabel('info', _intentInfoLabel.text);
    if (intentLabels.isNotEmpty) {
      out.putIfAbsent('qualifying', () => <String, dynamic>{});
      (out['qualifying'] as Map<String, dynamic>)['intent_labels'] = intentLabels;
    }

    widget.onChanged(out);
  }

  @override
  Widget build(BuildContext context) {
    final t = ref.watch(translationProvider).value ?? {};
    Widget sectionHeader(String text) => Padding(
          padding: const EdgeInsets.only(top: 12, bottom: 6),
          child: Text(
            text,
            style: const TextStyle(
              color: CkColors.neutral0,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        );

    return GregCard(
      title: t['greg_copy_title'] ?? 'Textos personalizados',
      icon: HugeIcons.strokeRoundedTextAlignLeft,
      children: [
        Text(
          t['greg_copy_desc'] ??
              'Cambia las palabras que Greg usa en cada paso del chat. '
                  'Si dejas un campo vacío, Greg usa el texto por defecto.',
          style: TextStyle(
            color: CkColors.neutral0.withValues(alpha: 0.5),
            fontSize: 13,
            height: 1.5,
          ),
        ),

        // ── Reservas ────────────────────────────────────────────────
        sectionHeader(t['greg_copy_section_booking'] ?? 'Reservas'),
        _CopyField(
          controller: _bookingServiceTitle,
          label: t['greg_copy_booking_service_title'] ??
              'Título del paso "elegir servicio"',
          hint: 'Selecciona el servicio que deseas agendar',
        ),
        _CopyField(
          controller: _bookingDateTitle,
          label: t['greg_copy_booking_date_title'] ??
              'Título del calendario',
          hint: 'Elige el día',
        ),
        _CopyField(
          controller: _bookingBtn,
          label: t['greg_copy_booking_btn'] ?? 'Botón de confirmar reserva',
          hint: 'Confirmar reserva',
        ),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: GregSwitchRow(
            title: t['greg_copy_show_price_title'] ?? 'Mostrar precio en chips',
            subtitle: t['greg_copy_show_price_subtitle'] ??
                'Cuando está apagado, los servicios se muestran sin "— \$130" en el chip.',
            value: _showServicePrice,
            loading: false,
            onChanged: (v) {
              setState(() => _showServicePrice = v);
              _emit();
            },
          ),
        ),

        // ── Compras ────────────────────────────────────────────────
        sectionHeader(t['greg_copy_section_purchase'] ?? 'Compras'),
        _CopyField(
          controller: _purchaseProductTitle,
          label: t['greg_copy_purchase_product_title'] ??
              'Título del paso "elegir producto"',
          hint: '¿Qué quieres comprar?',
        ),
        _CopyField(
          controller: _purchaseQtyTitle,
          label: t['greg_copy_purchase_qty_title'] ??
              'Título del paso "cantidad"',
          hint: '¿Cuántos?',
        ),
        _CopyField(
          controller: _purchasePaymentTitle,
          label: t['greg_copy_purchase_payment_title'] ??
              'Título del paso "método de pago"',
          hint: 'Elige tu método de pago',
        ),
        _CopyField(
          controller: _purchaseBtn,
          label: t['greg_copy_purchase_btn'] ?? 'Botón de confirmar compra',
          hint: 'Confirmar compra',
        ),

        // ── Facturas ───────────────────────────────────────────────
        sectionHeader(t['greg_copy_section_invoice'] ?? 'Facturas'),
        _CopyField(
          controller: _invoiceBookingTitle,
          label: t['greg_copy_invoice_booking_title'] ??
              'Título del paso "elegir reserva a facturar"',
          hint: '¿De qué reserva quieres tu factura?',
        ),
        _CopyField(
          controller: _invoiceBtn,
          label: t['greg_copy_invoice_btn'] ?? 'Botón de generar factura',
          hint: 'Generar factura',
        ),

        // ── Calificación ──────────────────────────────────────────
        sectionHeader(t['greg_copy_section_qualifying'] ?? 'Calificación inicial'),
        _CopyField(
          controller: _qualifyingQuestion,
          label: t['greg_copy_qualifying_question'] ??
              'Pregunta de intent (paso 1)',
          hint: '¿Qué tipo de ayuda buscas?',
        ),
        _CopyField(
          controller: _qualifierQuestion,
          label: t['greg_copy_qualifying_qualifier'] ??
              'Pregunta de calificación (paso 2)',
          hint: 'p. ej. ¿Cuál es tu rango de presupuesto?',
        ),
        _CopyField(
          controller: _intentBookingLabel,
          label: t['greg_copy_intent_booking'] ?? 'Chip "Reservar"',
          hint: 'Reservar un servicio',
        ),
        _CopyField(
          controller: _intentPurchaseLabel,
          label: t['greg_copy_intent_purchase'] ?? 'Chip "Comprar"',
          hint: 'Comprar / pagar ahora',
        ),
        _CopyField(
          controller: _intentInvoiceLabel,
          label: t['greg_copy_intent_invoice'] ?? 'Chip "Factura"',
          hint: 'Necesito factura',
        ),
        _CopyField(
          controller: _intentInfoLabel,
          label: t['greg_copy_intent_info'] ?? 'Chip "Info"',
          hint: 'Solo info / cotización',
        ),
      ],
    );
  }
}

class _CopyField extends StatelessWidget {
  final TextEditingController controller;
  final String label;
  final String hint;
  const _CopyField({
    required this.controller,
    required this.label,
    required this.hint,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: CkColors.neutral0.withValues(alpha: 0.7),
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            style: const TextStyle(color: CkColors.neutral0, fontSize: 14),
            decoration: InputDecoration(
              hintText: hint,
              hintStyle: TextStyle(
                color: CkColors.neutral0.withValues(alpha: 0.32),
                fontSize: 14,
              ),
              filled: true,
              fillColor: CkColors.neutral0.withValues(alpha: 0.04),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 10,
                vertical: 10,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: CkColors.white12,
                ),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: CkColors.white12,
                ),
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(8),
                borderSide: BorderSide(
                  color: CkColors.neutral0.withValues(alpha: 0.32),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
