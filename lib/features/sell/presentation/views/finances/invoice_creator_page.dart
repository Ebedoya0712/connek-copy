import 'dart:convert';
import 'dart:ui' show ImageFilter;
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;
import 'package:flutter_tts/flutter_tts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../../../core/network/api_client.dart';
import '../../../services/canadian_tax_service.dart';
import '../../providers/business_provider.dart';
import 'invoice_templates_store_page.dart';

// Web Speech API — conditional import
import 'voice_web_stub.dart' if (dart.library.js_interop) 'voice_web_impl.dart' as voice_web;
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ── Colors ───────────────────────────────────────────────────────────────────
const _indigo = CkColors.primary600;
const _purple = CkColors.secondary600;
const _green = CkColors.success500;
const _red = CkColors.error500;

// ── Invoice PDF label translations ───────────────────────────────────────────
const _kPdfLabels = <String, Map<String, String>>{
  'es': {
    'doc_factura': 'FACTURA', 'doc_cotizacion': 'COTIZACIÓN',
    'bill_from': 'EMISOR:', 'bill_to': 'RECEPTOR:', 'amount_due': 'TOTAL A PAGAR',
    'due': 'Vence:', 'description': 'DESCRIPCIÓN', 'qty': 'CANT.', 'price': 'PRECIO',
    'total': 'TOTAL', 'subtotal': 'SUBTOTAL:', 'total_amount': 'TOTAL:',
    'notes': 'Notas:', 'issued': 'Emitido:', 'invoice_no': 'N° Documento:',
  },
  'en': {
    'doc_factura': 'INVOICE', 'doc_cotizacion': 'QUOTE',
    'bill_from': 'BILL FROM:', 'bill_to': 'BILL TO:', 'amount_due': 'AMOUNT DUE',
    'due': 'Due:', 'description': 'DESCRIPTION', 'qty': 'QTY', 'price': 'PRICE',
    'total': 'TOTAL', 'subtotal': 'SUBTOTAL:', 'total_amount': 'TOTAL AMOUNT:',
    'notes': 'Notes:', 'issued': 'Issued:', 'invoice_no': 'Invoice No:',
  },
  'fr': {
    'doc_factura': 'FACTURE', 'doc_cotizacion': 'DEVIS',
    'bill_from': 'ÉMETTEUR:', 'bill_to': 'DESTINATAIRE:', 'amount_due': 'MONTANT DÛ',
    'due': 'Échéance:', 'description': 'DESCRIPTION', 'qty': 'QTÉ', 'price': 'PRIX',
    'total': 'TOTAL', 'subtotal': 'SOUS-TOTAL:', 'total_amount': 'TOTAL:',
    'notes': 'Notes:', 'issued': 'Émis le:', 'invoice_no': 'N° Document:',
  },
  'pt': {
    'doc_factura': 'FATURA', 'doc_cotizacion': 'ORÇAMENTO',
    'bill_from': 'EMISSOR:', 'bill_to': 'DESTINATÁRIO:', 'amount_due': 'TOTAL A PAGAR',
    'due': 'Vence:', 'description': 'DESCRIÇÃO', 'qty': 'QTD.', 'price': 'PREÇO',
    'total': 'TOTAL', 'subtotal': 'SUBTOTAL:', 'total_amount': 'TOTAL:',
    'notes': 'Notas:', 'issued': 'Emitido:', 'invoice_no': 'N° Documento:',
  },
};

/// Full-featured invoice creator with Canadian tax support
class InvoiceCreatorPage extends ConsumerStatefulWidget {
  final Map<String, dynamic>? existingInvoice;
  final String? styleId;
  /// Optional custom canvas layout from InvoiceCanvasEditor.
  final List<Map<String, dynamic>>? canvasLayout;

  const InvoiceCreatorPage({super.key, this.existingInvoice, this.styleId, this.canvasLayout});

  @override
  ConsumerState<InvoiceCreatorPage> createState() => _InvoiceCreatorPageState();
}

class _InvoiceCreatorPageState extends ConsumerState<InvoiceCreatorPage> {
  // Business info (auto-loaded)
  Map<String, dynamic>? _businessInfo;
  bool _loadingBiz = true;

  // Tax config
  late TaxRate _taxRate;
  bool _applyTax = true;

  // Style — resolved from string ID to avoid hot-reload type issues
  InvoiceStyle get _style => getInvoiceStyleById(widget.styleId);

  // Client
  int? _selectedClientId;
  String _clientName = '';
  String _clientEmail = '';
  String _clientPhone = '';
  final _clientSearchCtrl = TextEditingController();
  List<Map<String, dynamic>> _clientResults = [];

  // Invoice fields
  final _descriptionCtrl = TextEditingController();
  final _notesCtrl = TextEditingController();
  DateTime _dueDate = DateTime.now().add(const Duration(days: 30));
  String _currency = 'CAD';

  // Discount
  final _discountCtrl = TextEditingController();
  bool _discountIsPercent = true; // true = %, false = flat amount

  // Document type and PDF language
  String _docType = 'factura';   // 'factura' | 'cotizacion'
  String _pdfLanguage = 'es';    // 'es' | 'en' | 'fr' | 'pt'

  // Términos y condiciones (cargados de SharedPreferences/Supabase)
  String _invoiceTerms = '';
  String _quoteTerms = '';

  // Translation state
  bool _isTranslating = false;
  bool _isTranslated = false;
  List<String>? _savedItemDescs;
  List<String>? _savedItemNotes;

  // Line items
  final List<_LineItem> _items = [_LineItem()];

  // Suggestions from business services — nullable for DDC hot-reload safety
  List<Map<String, dynamic>>? _serviceSuggestionsRaw;
  List<Map<String, dynamic>> get _serviceSuggestions => _serviceSuggestionsRaw ?? [];
  List<Map<String, dynamic>>? _recentClientsRaw;
  List<Map<String, dynamic>> get _recentClients => _recentClientsRaw ?? [];

  @override
  void initState() {
    super.initState();
    _taxRate = CanadianTaxService.quebec;
    _initTts();
    _loadDefaults();
    _loadBusinessInfo();
    _loadCatalog();
    _loadServiceSuggestions();
    _loadRecentClients();

    if (widget.existingInvoice != null) {
      _loadExisting(widget.existingInvoice!);
    }
  }

  /// Play Luci TTS feedback via ElevenLabs
  // Old backend TTS removed — using local FlutterTts instead (see _speak below)

  /// Start listening for voice input to add items
  Future<void> _startVoiceInput() async {
    // Greeting
    _speak('Dime los items de tu factura. Por ejemplo: 3 cortes a 25 dólares.');

    setState(() { _isListening = true; _voiceText = ''; _voiceParsing = false; });

    // Small delay to let TTS start before listening
    await Future.delayed(const Duration(milliseconds: 800));

    if (kIsWeb) {
      _startWebVoice();
    } else {
      _startNativeVoice();
    }
  }

  /// Web: Use browser Web Speech API
  void _startWebVoice() {
    if (!voice_web.isWebSpeechAvailable) {
      if (mounted) {
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: const Text('Tu navegador no soporta reconocimiento de voz. Usa Chrome.'),
          backgroundColor: CkColors.warning700,
        ));
      }
      return;
    }

    voice_web.startWebSpeech(
      lang: 'es-ES',
      onResult: (text, isFinal) {
        if (!mounted) return;
        setState(() => _voiceText = text);
        if (isFinal && text.isNotEmpty) {
          _processVoiceInput(text);
          setState(() => _isListening = false);
        }
      },
      onEnd: () {
        if (!mounted) return;
        if (_voiceText.isNotEmpty && _isListening) {
          _processVoiceInput(_voiceText);
        }
        setState(() => _isListening = false);
      },
      onError: (error) {
        debugPrint('🎤 Web Speech error: $error');
        if (!mounted) return;
        setState(() => _isListening = false);
      },
    );
  }

  /// Native: Use speech_to_text plugin
  Future<void> _startNativeVoice() async {
    try {
      final available = await _speech.initialize(
        onStatus: (status) => debugPrint('🎤 Status: $status'),
        onError: (error) {
          debugPrint('🎤 Error: ${error.errorMsg} (permanent: ${error.permanent})');
          if (mounted) setState(() => _isListening = false);
        },
      );

      if (!available) {
        if (mounted) {
          setState(() => _isListening = false);
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(
            content: const Text('Reconocimiento de voz no disponible. Verifica permisos de micrófono.'),
            backgroundColor: CkColors.warning700,
          ));
        }
        return;
      }

      final locales = await _speech.locales();
      String localeId = 'es';
      for (final l in locales) {
        if (l.localeId.toLowerCase().startsWith('es')) { localeId = l.localeId; break; }
      }

      await _speech.listen(
        onResult: (result) {
          if (!mounted) return;
          setState(() => _voiceText = result.recognizedWords);
          if (result.finalResult && result.recognizedWords.isNotEmpty) {
            final words = result.recognizedWords;
            _processVoiceInput(words);
            // Keep listening unless user said close command
            if (!_isCloseCommand(words) && mounted) {
              setState(() => _voiceText = '');
              // Re-start listening after a brief pause
              Future.delayed(const Duration(milliseconds: 500), () {
                if (mounted && _isListening) {
                  _speech.listen(
                    onResult: (r) {
                      if (!mounted) return;
                      setState(() => _voiceText = r.recognizedWords);
                      if (r.finalResult && r.recognizedWords.isNotEmpty) {
                        if (_isCloseCommand(r.recognizedWords)) {
                          _stopVoiceInput();
                        } else {
                          _processVoiceInput(r.recognizedWords);
                          setState(() => _voiceText = '');
                        }
                      }
                    },
                    localeId: localeId,
                    listenFor: const Duration(seconds: 30),
                    pauseFor: const Duration(seconds: 4),
                    listenMode: stt.ListenMode.dictation,
                  );
                }
              });
            } else {
              setState(() => _isListening = false);
            }
          }
        },
        localeId: localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 4),
        listenMode: stt.ListenMode.dictation,
      );
    } catch (e) {
      debugPrint('🎤 Native speech exception: $e');
      if (mounted) {
        setState(() => _isListening = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error de voz: $e')));
      }
    }
  }

  void _stopVoiceInput() {
    if (kIsWeb) {
      voice_web.stopWebSpeech();
    } else {
      _speech.stop();
    }
    if (_voiceText.isNotEmpty) _processVoiceInput(_voiceText);
    if (mounted) setState(() => _isListening = false);
  }

  Future<void> _initTts() async {
    await _tts.setLanguage('es-ES');
    await _tts.setSpeechRate(0.5);
    await _tts.setVolume(1.0);
    await _tts.setPitch(1.0);
  }

  /// Speak a message and update the assistant bubble
  Future<void> _speak(String message) async {
    if (mounted) setState(() => _assistantMessage = message);
    await _tts.speak(message);
  }

  /// Normalize voice text: lowercase, remove accents, fix common speech-to-text errors
  String _normalizeVoice(String text) {
    var t = text.toLowerCase().trim();
    // Remove common filler words
    t = t.replaceAll(RegExp(r'\b(eh|um|este|bueno|ok|okay|okey)\b'), '');
    // Normalize accents for matching
    t = t.replaceAll('á', 'a').replaceAll('é', 'e').replaceAll('í', 'i').replaceAll('ó', 'o').replaceAll('ú', 'u').replaceAll('ñ', 'n');
    // Normalize number words to digits
    const numberWords = {'un': '1', 'uno': '1', 'una': '1', 'dos': '2', 'tres': '3', 'cuatro': '4', 'cinco': '5', 'seis': '6', 'siete': '7', 'ocho': '8', 'nueve': '9', 'diez': '10', 'veinte': '20', 'treinta': '30', 'cien': '100', 'doscientos': '200', 'quinientos': '500', 'mil': '1000'};
    for (final entry in numberWords.entries) {
      t = t.replaceAll(RegExp('\\b${entry.key}\\b'), entry.value);
    }
    return t.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  /// Check if voice text is a close/thank you command
  bool _isCloseCommand(String text) {
    final t = text.toLowerCase().trim();
    return RegExp(r'\b(gracias|thank|cerrar|finalizar|terminar|listo|ya|suficiente|basta|close|stop|finish|done)\b', caseSensitive: false).hasMatch(t);
  }

  /// Parse voice text via backend GPT, with local fallback
  Future<void> _processVoiceInput(String text) async {
    if (text.trim().isEmpty) return;

    // Check for close commands
    if (_isCloseCommand(text)) {
      // Summarize what was added
      final count = _items.where((i) => i.descCtrl.text.isNotEmpty).length;
      final total = _subtotalCents / 100;
      final summary = count > 0
          ? 'Listo. Tienes $count items por un total de ${total.toStringAsFixed(2)} dólares. Revisa y guarda tu factura.'
          : 'No agregaste items. Puedes agregarlos manualmente.';
      _speak(summary);
      _stopVoiceInput();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('🎤 $summary'),
          backgroundColor: CkColors.primary500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          duration: const Duration(seconds: 3),
        ));
      }
      return;
    }

    debugPrint('🎤 Processing voice: "$text"');
    final normalized = _normalizeVoice(text);

    // ── Try to extract client assignment from voice ──
    final clientMatch = RegExp(
      r'(?:para|for|cliente|customer|a nombre de|factura\s+(?:para|for|a)\s+)(.+?)(?:\s*,|\s+(?:\d+\s)|\s*$)',
      caseSensitive: false,
    ).firstMatch(normalized);

    if (clientMatch != null && _selectedClientId == null && _clientName.isEmpty) {
      final clientQuery = clientMatch.group(1)!.trim();
      if (clientQuery.length >= 2) {
        debugPrint('🎤 Trying to match client: "$clientQuery"');
        try {
          final res = await Supabase.instance.client
              .from('client')
              .select('id, first_name, last_name, email, phone')
              .or('first_name.ilike.%$clientQuery%,last_name.ilike.%$clientQuery%')
              .limit(1);
          if (res.isNotEmpty) {
            // Smart match: score each result
            Map<String, dynamic>? bestMatch;
            int bestScore = 0;
            final queryWords = clientQuery.toLowerCase().split(' ');

            for (final c in res) {
              final first = (c['first_name'] ?? '').toString().toLowerCase();
              final last = (c['last_name'] ?? '').toString().toLowerCase();
              final full = '$first $last';
              int score = 0;

              // Exact full match
              if (full == clientQuery.toLowerCase()) { score = 100; }
              // First name exact
              else if (first == clientQuery.toLowerCase()) { score = 80; }
              // Last name exact
              else if (last == clientQuery.toLowerCase()) { score = 75; }
              // Contains all words
              else {
                for (final w in queryWords) {
                  if (w.length >= 2 && (first.contains(w) || last.contains(w))) score += 30;
                }
              }

              if (score > bestScore) { bestScore = score; bestMatch = c; }
            }

            if (bestMatch != null && bestScore >= 30) {
              final name = '${bestMatch['first_name'] ?? ''} ${bestMatch['last_name'] ?? ''}'.trim();
              setState(() {
                _selectedClientId = (bestMatch!['id'] as num?)?.toInt();
                _clientName = name;
                _clientEmail = bestMatch!['email']?.toString() ?? '';
                _clientPhone = bestMatch!['phone']?.toString() ?? '';
                _clientSearchCtrl.text = name;
                _clientResults = [];
              });
              debugPrint('🎤 Client matched: $name (score=$bestScore)');
              if (mounted) {
                ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                  content: Text('👤 Cliente asignado: $name'),
                  duration: const Duration(seconds: 2),
                  behavior: SnackBarBehavior.floating,
                  backgroundColor: CkColors.info500,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ));
              }
            } else {
              // No good match — show create client banner
              _showCreateClientBanner(clientQuery);
            }
          } else {
            // No results at all — show create client banner
            _showCreateClientBanner(clientQuery);
          }
        } catch (e) {
          debugPrint('🎤 Client search error: $e');
        }

        // Remove client part from text for item parsing
        text = text.replaceAll(clientMatch.group(0)!, '').trim();
        if (text.isEmpty) {
          setState(() => _voiceParsing = false);
          return;
        }
      }
    }

    setState(() => _voiceParsing = true);

    // Try backend GPT parsing first
    bool backendOk = false;
    final bizId = _businessInfo?['id'] as int?;
    if (bizId != null) {
      try {
        final api = ref.read(apiClientProvider);
        final resp = await api.post('/business/$bizId/invoices/voice-parse', body: {
          'text': text,
          'language': 'es',
        });

        if (resp != null && resp['success'] == true) {
          final data = resp['data'] as Map<String, dynamic>? ?? {};
          final items = (data['items'] as List?)?.cast<Map<String, dynamic>>() ?? [];
          final summary = data['summary'] as String? ?? '';
          debugPrint('🎤 GPT parsed ${items.length} items: $items');

          if (items.isNotEmpty) {
            backendOk = true;
            setState(() {
              for (final item in items) {
                _items.add(_LineItem(
                  description: item['description'] as String? ?? 'Item',
                  quantity: (item['quantity'] as num?)?.toDouble() ?? 1,
                  unitPrice: (item['unit_price'] as num?)?.toDouble() ?? 0,
                ));
              }
              _voiceParsing = false;
            });

            _speak(items.length == 1
                ? 'Listo, agregué ${items[0]['description']}.'
                : 'Listo, agregué ${items.length} items.');

            if (mounted) {
              ScaffoldMessenger.of(context).showSnackBar(SnackBar(
                content: Text('🤖 ${summary.isNotEmpty ? summary : "${items.length} items agregados por Luci"}'),
                duration: const Duration(seconds: 3),
                behavior: SnackBarBehavior.floating,
                backgroundColor: _green,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              ));
            }
          }
        }
      } catch (e) {
        debugPrint('🎤 Backend parse failed: $e');
      }
    }

    // Always fall to local if backend didn't produce items
    if (!backendOk) {
      debugPrint('🎤 Using local fallback for: "$text"');
      if (mounted) setState(() => _voiceParsing = false);

      // Split by connectors in multiple languages
      final parts = text.split(RegExp(
        r'\s*(?:,|;|\by\b|\band\b|\bet\b|\be\b|\bmás\b|\bmas\b|\bplus\b|\balso\b)\s*',
        caseSensitive: false,
      ));

      int added = 0;
      for (final part in parts) {
        if (part.trim().isEmpty) continue;
        _addItemFromVoiceLocal(part.trim());
        added++;
      }
      debugPrint('🎤 Local fallback added $added items');
    }
  }

  /// Local fallback: parse voice phrase into item without backend
  void _addItemFromVoiceLocal(String phrase) {
    int qty = 1;
    double? price;
    String desc = phrase;

    // Multi-language number words → digits
    const _wordNums = {
      // Spanish
      'un': 1, 'uno': 1, 'una': 1, 'dos': 2, 'tres': 3, 'cuatro': 4,
      'cinco': 5, 'seis': 6, 'siete': 7, 'ocho': 8, 'nueve': 9, 'diez': 10,
      'once': 11, 'doce': 12, 'trece': 13, 'catorce': 14, 'quince': 15,
      'dieciséis': 16, 'dieciseis': 16, 'diecisiete': 17, 'dieciocho': 18, 'diecinueve': 19,
      'veinte': 20, 'treinta': 30, 'cuarenta': 40, 'cincuenta': 50, 'cien': 100,
      // English
      'one': 1, 'two': 2, 'three': 3, 'four': 4, 'five': 5,
      'six': 6, 'seven': 7, 'eight': 8, 'nine': 9, 'ten': 10,
      'eleven': 11, 'twelve': 12, 'thirteen': 13, 'fourteen': 14, 'fifteen': 15,
      'sixteen': 16, 'seventeen': 17, 'eighteen': 18, 'nineteen': 19,
      'twenty': 20, 'thirty': 30, 'forty': 40, 'fifty': 50, 'hundred': 100,
      'a': 1, // "a haircut"
      // French
      'un·e': 1, 'deux': 2, 'trois': 3, 'quatre': 4, 'cinq': 5,
      'six·': 6, 'sept': 7, 'huit': 8, 'neuf': 9, 'dix': 10,
      'onze': 11, 'douze': 12, 'quinze': 15, 'vingt': 20, 'trente': 30, 'cent': 100,
      // Portuguese
      'um': 1, 'uma': 1, 'dois': 2, 'duas': 2, 'três': 3, 'quatro·': 4,
      'sete': 7, 'oito': 8, 'nove': 9, 'dez': 10, 'vinte': 20, 'cem': 100,
    };

    // Try digit at start: "3 cortes"
    final qtyMatch = RegExp(r'^(\d+)\s+(.+)').firstMatch(phrase);
    if (qtyMatch != null) {
      qty = int.tryParse(qtyMatch.group(1)!) ?? 1;
      desc = qtyMatch.group(2)!;
    } else {
      // Try word number at start: "tres cortes"
      final wordMatch = RegExp(r'^(\w+)\s+(.+)', caseSensitive: false).firstMatch(phrase);
      if (wordMatch != null) {
        final word = wordMatch.group(1)!.toLowerCase();
        if (_wordNums.containsKey(word)) {
          qty = _wordNums[word]!;
          desc = wordMatch.group(2)!;
        }
      }
    }

    final priceMatch = RegExp(r'(?:a|por|de)\s+\$?(\d+(?:\.\d+)?)\s*(?:dólares|dolares|pesos|cad|usd)?', caseSensitive: false).firstMatch(desc);
    if (priceMatch != null) {
      price = double.tryParse(priceMatch.group(1)!);
      desc = desc.replaceAll(priceMatch.group(0)!, '').trim();
    }
    final dollarMatch = RegExp(r'\$(\d+(?:\.\d+)?)').firstMatch(desc);
    if (dollarMatch != null && price == null) {
      price = double.tryParse(dollarMatch.group(1)!);
      desc = desc.replaceAll(dollarMatch.group(0)!, '').trim();
    }

    final descNorm = _normalize(desc.toLowerCase());
    Map<String, dynamic>? bestMatch;
    int bestScore = 0;

    for (final item in _catalog) {
      final name = (item['name'] as String? ?? '');
      if (name.isEmpty) continue;
      final nameNorm = _normalize(name.toLowerCase());

      int score = 0;
      // Exact match
      if (nameNorm == descNorm) {
        score = 100;
      }
      // One contains the other
      else if (nameNorm.contains(descNorm) || descNorm.contains(nameNorm)) {
        score = 75;
      }
      else {
        // Word-level matching (both directions)
        final descWords = descNorm.split(RegExp(r'\s+'));
        final nameWords = nameNorm.split(RegExp(r'\s+'));
        int wordHits = 0;
        for (final dw in descWords) {
          if (dw.length < 3) continue;
          for (final nw in nameWords) {
            if (nw.contains(dw) || dw.contains(nw)) { wordHits++; break; }
          }
        }
        if (wordHits > 0) score = 20 + (wordHits * 20);
      }

      if (score > bestScore) { bestScore = score; bestMatch = item; }
    }

    final itemName = bestScore >= 30 ? (bestMatch!['name'] as String) : desc;
    final itemPrice = price ?? (bestMatch != null ? (bestMatch['price'] as num?)?.toDouble() ?? 0 : 0);
    final matched = bestScore >= 30;
    final fromInventory = matched && bestMatch?['type'] == 'material';

    setState(() {
      _items.add(_LineItem(description: itemName, quantity: qty.toDouble(), unitPrice: itemPrice));
    });

    // Conversational confirmation via TTS
    String confirmation;
    if (matched && itemPrice > 0) {
      confirmation = 'Agregué $qty $itemName a ${itemPrice.toStringAsFixed(0)} dólares${fromInventory ? " del inventario" : ""}. ¿Algo más?';
    } else if (matched) {
      confirmation = 'Agregué $qty $itemName${fromInventory ? " del inventario" : ""}. Necesito el precio. ¿Algo más?';
    } else if (itemPrice > 0) {
      confirmation = 'Agregué $qty $desc a ${itemPrice.toStringAsFixed(0)} dólares. No lo encontré en tu catálogo. ¿Algo más?';
    } else {
      confirmation = 'Agregué $qty $desc. Necesito el precio. ¿Algo más?';
    }

    _speak(confirmation);
    debugPrint('🎤 $confirmation');
  }

  /// Normalize text: remove accents for fuzzy matching
  static String _normalize(String s) {
    const _accents = 'àáâãäåèéêëìíîïòóôõöùúûüñç';
    const _replace = 'aaaaaaeeeeiiiioooooouuuunc';
    final buf = StringBuffer();
    for (final c in s.runes) {
      final ch = String.fromCharCode(c);
      final idx = _accents.indexOf(ch);
      buf.write(idx >= 0 ? _replace[idx] : ch);
    }
    return buf.toString();
  }

  Future<void> _loadDefaults() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final province = prefs.getString('invoice_default_province');
      final currency = prefs.getString('invoice_default_currency');
      final dueDays = prefs.getInt('invoice_default_due_days');
      final applyTax = prefs.getBool('invoice_default_apply_tax');
      final notes = prefs.getString('invoice_default_notes');
      final invTerms = prefs.getString('invoice_terms') ?? '';
      final qTerms = prefs.getString('quote_terms') ?? '';

      if (mounted) {
        setState(() {
          if (province != null) _taxRate = CanadianTaxService.getByCode(province);
          if (currency != null) _currency = currency;
          if (dueDays != null) _dueDate = DateTime.now().add(Duration(days: dueDays));
          if (applyTax != null) _applyTax = applyTax;
          if (notes != null && notes.isNotEmpty) _notesCtrl.text = notes;
          _invoiceTerms = invTerms;
          _quoteTerms = qTerms;
        });
      }
    } catch (_) {}
  }

  // Voice input + TTS conversational assistant
  final stt.SpeechToText _speech = stt.SpeechToText();
  final FlutterTts _tts = FlutterTts();
  bool _isListening = false;
  String _voiceText = '';
  String _assistantMessage = '';
  bool _voiceParsing = false;

  // Full catalog: services + materials + events for autocomplete
  List<Map<String, dynamic>>? _catalogRaw;
  List<Map<String, dynamic>> get _catalog => _catalogRaw ?? [];

  Future<void> _loadCatalog() async {
    final items = <Map<String, dynamic>>[];
    try {
      final businessData = await ref.read(businessProvider.future);
      final businessId = businessData.businessProfile?['id'];

      // Services
      for (final s in businessData.services) {
        final name = (s['name'] as String? ?? '').trim();
        if (name.isEmpty) continue;
        items.add({
          'name': name,
          'price': ((s['price_cents'] ?? s['price'] ?? s['base_price'] ?? 0) as num).toDouble() / (s['price_cents'] != null ? 100.0 : 1.0),
          'type': 'service',
          'description': s['description'] ?? '',
        });
      }

      // Resources/Materials from DB
      if (businessId != null) {
        final intId = businessId is int ? businessId : int.tryParse('$businessId');
        if (intId != null) {
          try {
            final rawResources = await Supabase.instance.client
                .from('resources')
                .select('id, name, description, unit_price_cents, resource_type')
                .eq('business_id', intId)
                .order('name');
            for (final r in (rawResources as List)) {
              final name = (r['name'] as String? ?? '').trim();
              if (name.isEmpty) continue;
              items.add({
                'name': name,
                'price': ((r['unit_price_cents'] ?? 0) as num) / 100.0,
                'type': 'material',
                'description': r['description'] ?? '',
              });
            }
          } catch (_) {}

          // Events
          for (final ev in businessData.events) {
            final name = (ev['name'] ?? ev['title'] ?? '').toString().trim();
            if (name.isEmpty) continue;
            items.add({
              'name': name,
              'price': ((ev['price_cents'] ?? ev['price'] ?? 0) as num).toDouble() / (ev['price_cents'] != null ? 100.0 : 1.0),
              'type': 'event',
              'description': ev['description'] ?? '',
            });
          }
        }
      }
    } catch (_) {}

    if (mounted) setState(() => _catalogRaw = items);
    debugPrint('🧾 Catalog loaded: ${items.length} items (${items.where((i) => i['type'] == 'service').length} services, ${items.where((i) => i['type'] == 'material').length} materials, ${items.where((i) => i['type'] == 'event').length} events)');
  }

  /// Create a new service, resource, or event from the invoice and add to catalog
  Future<void> _createCatalogItem(String name, double price, String type) async {
    final bizId = _businessInfo?['id'] as int?;
    if (bizId == null || name.trim().isEmpty) return;

    final priceCents = (price * 100).round();
    bool created = false;

    try {
      if (type == 'service') {
        final api = ref.read(apiClientProvider);
        final resp = await api.postForm('/business/services/create', fields: {
          'business_id': bizId.toString(),
          // Backend espera price_cents (int), no price (float). Sin esto el
          // endpoint devuelve 422 y la creación inline desde la factura
          // queda silenciosamente como `created = false`.
          'price_cents': priceCents.toString(),
          'name': name.trim(),
          'service_category': 'general',
          'description': 'Creado desde factura',
        });
        created = resp != null && resp['success'] == true;
      } else if (type == 'material') {
        await Supabase.instance.client.from('resources').insert({
          'business_id': bizId,
          'name': name.trim(),
          'description': 'Creado desde factura',
          'resource_type': 'material',
          'unit_price_cents': priceCents,
          'status': 'active',
        });
        created = true;
      } else if (type == 'event') {
        // Events created via Supabase
        await Supabase.instance.client.from('events').insert({
          'business_id': bizId,
          'name': name.trim(),
          'description': 'Creado desde factura',
          'price_cents': priceCents,
          'status': 'active',
        });
        created = true;
      }
    } catch (e) {
      debugPrint('🧾 Error creating $type: $e');
    }

    if (created) {
      // Add to local catalog immediately
      final newItem = {'name': name.trim(), 'price': price, 'type': type, 'description': 'Creado desde factura'};
      setState(() => _catalogRaw = [..._catalog, newItem]);

      // Invalidate business provider so it reloads
      ref.invalidate(businessProvider);

      if (mounted) {
        final typeLabel = type == 'service' ? 'Servicio' : (type == 'material' ? 'Recurso' : 'Evento');
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('✅ $typeLabel "$name" creado y guardado en tu catálogo'),
          duration: const Duration(seconds: 3),
          behavior: SnackBarBehavior.floating,
          backgroundColor: _green,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    } else {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Error al crear ${type == 'service' ? 'servicio' : type}. El item se usará solo en esta factura.'),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
    }
  }

  Future<void> _loadServiceSuggestions() async {
    try {
      final businessData = await ref.read(businessProvider.future);
      final services = businessData.services;
      if (mounted && services.isNotEmpty) {
        setState(() => _serviceSuggestionsRaw = services);
      }
    } catch (_) {}
  }

  Future<void> _loadRecentClients() async {
    try {
      final businessData = await ref.read(businessProvider.future);
      final clients = businessData.clients;
      if (mounted && clients.isNotEmpty) {
        setState(() => _recentClientsRaw = clients.take(10).toList());
      }
    } catch (_) {}
  }

  Future<void> _loadBusinessInfo() async {
    try {
      final businessData = await ref.read(businessProvider.future);
      final profile = businessData.businessProfile;
      int? bizId = profile?['id'] as int?;

      if (bizId != null) {
        // Fetch FULL business details directly from DB
        try {
          final fullBiz = await Supabase.instance.client
              .from('business')
              .select('*')
              .eq('id', bizId)
              .maybeSingle();
          if (fullBiz != null && mounted) {
            // Merge with profile data
            final merged = <String, dynamic>{...profile!, ...fullBiz};
            setState(() {
              _businessInfo = merged;
              _loadingBiz = false;
            });
            debugPrint('🧾 Business loaded: name=${merged['name']} phone=${merged['phone']} email=${merged['email']} address=${merged['address']}');

            // Auto-detect province
            final address = (merged['address'] ?? merged['location'] ?? '').toString().toUpperCase();
            for (final p in CanadianTaxService.provinces) {
              if (address.contains(p.provinceCode) || address.contains(p.provinceName.toUpperCase())) {
                if (mounted) setState(() => _taxRate = p);
                break;
              }
            }
            return;
          }
        } catch (e) {
          debugPrint('⚠️ Full business fetch failed: $e');
        }
      }

      // Fallback to provider profile
      if (profile != null && mounted) {
        setState(() { _businessInfo = profile; _loadingBiz = false; });
      } else {
        if (mounted) setState(() => _loadingBiz = false);
      }
    } catch (_) {
      if (mounted) setState(() => _loadingBiz = false);
    }
  }

  void _loadExisting(Map<String, dynamic> inv) {
    _descriptionCtrl.text = inv['description'] ?? '';
    _selectedClientId = inv['client_id'] as int?;
    _clientName = inv['client_name'] ?? '';
    _applyTax = inv['is_tax_applied'] == true;
    final dt = inv['document_type'] as String?;
    if (dt == 'cotizacion') _docType = 'cotizacion';
    final lang = inv['language'] as String?;
    if (lang != null && _kPdfLabels.containsKey(lang)) _pdfLanguage = lang;
    if (inv['due_date'] != null) {
      _dueDate = DateTime.tryParse(inv['due_date']) ?? _dueDate;
    }

    final lineItems = inv['line_items'];
    if (lineItems is List && lineItems.isNotEmpty) {
      _items.clear();
      for (final item in lineItems) {
        // Skip discount meta-items — they'll be recomputed from _discountCtrl
        if (item['is_discount'] == true) continue;
        _items.add(_LineItem(
          description: item['description'] ?? '',
          quantity: (item['quantity'] as num?)?.toDouble() ?? 1,
          unitPrice: (item['unit_price'] as num?)?.toDouble() ?? 0,
          notes: item['notes']?.toString() ?? '',
        ));
      }
      if (_items.isEmpty) _items.add(_LineItem());
    }
  }

  @override
  void dispose() {
    _descriptionCtrl.dispose();
    _notesCtrl.dispose();
    _discountCtrl.dispose();
    _clientSearchCtrl.dispose();
    _tts.stop();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  int get _subtotalCents {
    int total = 0;
    for (final item in _items) {
      total += (item.quantity * item.unitPrice * 100).round();
    }
    return total;
  }

  int get _discountCents {
    final raw = double.tryParse(_discountCtrl.text) ?? 0;
    if (raw <= 0) return 0;
    if (_discountIsPercent) {
      return (_subtotalCents * raw / 100).round();
    }
    return (raw * 100).round().clamp(0, _subtotalCents);
  }

  int get _taxableSubtotalCents => (_subtotalCents - _discountCents).clamp(0, _subtotalCents);

  /// Shortcut for translated PDF labels in the current language.
  Map<String, String> get _l => _kPdfLabels[_pdfLanguage] ?? _kPdfLabels['en']!;

  TaxBreakdown get _taxBreakdown {
    final base = _taxableSubtotalCents;
    if (!_applyTax) {
      return TaxBreakdown(
        subtotalCents: base,
        tax1Label: _taxRate.taxLabel1,
        tax1Rate: 0,
        tax1Cents: 0,
        totalCents: base,
      );
    }
    return _taxRate.calculate(base);
  }

  void _showCreateClientBanner(String name) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Row(children: [
        const Icon(Icons.person_add_alt_1_rounded, color: CkColors.neutral0, size: 18),
        const SizedBox(width: 8),
        Expanded(child: Text('Cliente "$name" no encontrado', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13))),
      ]),
      backgroundColor: CkColors.warning500,
      behavior: SnackBarBehavior.floating,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      duration: const Duration(seconds: 5),
      action: SnackBarAction(
        label: 'Crear',
        textColor: CkColors.neutral0,
        onPressed: () => _quickCreateClient(name),
      ),
    ));
  }

  Future<void> _quickCreateClient(String name) async {
    final cleanName = name.trim();
    if (cleanName.isEmpty) return;

    // Option 1: Try to create in client table
    try {
      final parts = cleanName.split(' ');
      final firstName = parts.first;
      final lastName = parts.length > 1 ? parts.sublist(1).join(' ') : '';

      final res = await Supabase.instance.client.from('client').insert({
        'first_name': firstName,
        'last_name': lastName,
      }).select('id, first_name, last_name').single();

      // Link to business
      final businessId = _businessInfo?['id'] as int?;
      if (businessId != null) {
        try {
          await Supabase.instance.client.from('business_clients').insert({
            'business_id': businessId,
            'client_id': res['id'],
          });
        } catch (_) {}
      }

      if (mounted) {
        final newName = '${res['first_name']} ${res['last_name'] ?? ''}'.trim();
        setState(() {
          _selectedClientId = (res['id'] as num?)?.toInt();
          _clientName = newName;
          _clientResults = [];
          _clientSearchCtrl.clear();
        });
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('✅ Cliente "$newName" creado y asignado'),
          backgroundColor: CkColors.success500,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ));
      }
      return;
    } catch (e) {
      debugPrint('⚠️ Client table insert failed: $e — using name only');
    }

    // Option 2: If client table insert fails (e.g. user_id required),
    // just assign the name without a client_id
    if (mounted) {
      setState(() {
        _selectedClientId = null;
        _clientName = cleanName;
        _clientResults = [];
        _clientSearchCtrl.clear();
      });
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('👤 "$cleanName" asignado como cliente (sin cuenta Connek)'),
        backgroundColor: CkColors.info500,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ));
    }
    return; // Add early return to avoid falling into old catch
  }

  Future<void> _searchClients(String query) async {
    if (query.length < 2) {
      setState(() => _clientResults = []);
      return;
    }
    try {
      final res = await Supabase.instance.client
          .from('client')
          .select('id, first_name, last_name, email, phone, photo_id')
          .or('first_name.ilike.%$query%,last_name.ilike.%$query%')
          .limit(8);
      if (mounted) setState(() => _clientResults = List<Map<String, dynamic>>.from(res));
    } catch (_) {}
  }

  Map<String, dynamic> _buildInvoiceData(String status) {
    final breakdown = _taxBreakdown;
    final lineItemsJson = _items.map((i) => {
      'description': i.descCtrl.text.trim(),
      'quantity': i.quantity,
      'unit_price': i.unitPrice,
      'total_price': (i.quantity * i.unitPrice * 100).round() / 100,
      if (i.notesCtrl.text.trim().isNotEmpty) 'notes': i.notesCtrl.text.trim(),
    }).toList();

    // Append discount as a special line item so the PDF and stored total are consistent
    final discCents = _discountCents;
    if (discCents > 0) {
      final discLabel = _discountIsPercent
          ? 'Descuento (${_discountCtrl.text.trim()}%)'
          : 'Descuento';
      lineItemsJson.add({
        'description': discLabel,
        'quantity': 1.0,
        'unit_price': -(discCents / 100),
        'total_price': -(discCents / 100),
        'is_discount': true,
      });
    }

    final invoiceNumber = 'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(5)}';
    // Build description: include client name if no client_id
    String desc = _descriptionCtrl.text.trim();
    if (_selectedClientId == null && _clientName.isNotEmpty) {
      desc = desc.isEmpty ? 'Cliente: $_clientName' : '$desc | Cliente: $_clientName';
    }

    return {
      'business_id': _businessInfo?['id'],
      if (_selectedClientId != null) 'client_id': _selectedClientId,
      if (_clientName.isNotEmpty && _selectedClientId == null) 'client_name': _clientName,
      if (_clientEmail.isNotEmpty && _selectedClientId == null) 'client_email': _clientEmail,
      'description': desc,
      'document_type': _docType,
      'language': _pdfLanguage,
      'status': status,
      'amount_cents': breakdown.subtotalCents,
      'tax_amount_cents': breakdown.totalTaxCents,
      'is_tax_applied': _applyTax,
      'currency': _currency,
      'invoice_number': invoiceNumber,
      'due_date': _dueDate.toIso8601String(),
      'line_items': jsonEncode(lineItemsJson),
      // Tax metadata for PDF generation
      'tax_label': breakdown.tax1Label,
      'tax_rate': breakdown.tax1Rate,
      if (breakdown.tax2Label != null) 'tax_label2': breakdown.tax2Label,
      if (breakdown.tax2Label != null) 'tax_rate2': breakdown.tax2Rate,
      if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      'terms': _docType == 'cotizacion' ? _quoteTerms : _invoiceTerms,
    };
  }

  // ── Translation ──────────────────────────────────────────────────────────

  /// Translate item descriptions and notes to the selected PDF language via Gemini.
  Future<void> _translateInvoiceContent() async {
    final bizId = _businessInfo?['id'] as int?;
    if (bizId == null) return;

    // Save originals before mutating
    _savedItemDescs = _items.map((i) => i.descCtrl.text).toList();
    _savedItemNotes = _items.map((i) => i.notesCtrl.text).toList();

    setState(() => _isTranslating = true);
    try {
      final texts = [..._savedItemDescs!, ..._savedItemNotes!];
      final api = ref.read(apiClientProvider);
      final res = await api.post(
        '/business/$bizId/invoices/translate',
        body: {
          'texts': texts,
          'target_lang': _pdfLanguage,
          'source_lang': 'es',
        },
      );
      if (res?['data'] != null) {
        final translated = List<String>.from(res!['data']['translated'] as List);
        final n = _items.length;
        for (int i = 0; i < n && i < translated.length; i++) {
          _items[i].descCtrl.text = translated[i];
        }
        for (int i = 0; i < n && (n + i) < translated.length; i++) {
          _items[i].notesCtrl.text = translated[n + i];
        }
        if (mounted) setState(() { _isTranslating = false; _isTranslated = true; });
      } else {
        if (mounted) setState(() => _isTranslating = false);
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isTranslating = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error traduciendo: $e'), backgroundColor: _red),
        );
      }
    }
  }

  /// Restore item content to the state before translation.
  void _restoreOriginalContent() {
    if (_savedItemDescs != null) {
      for (int i = 0; i < _items.length && i < _savedItemDescs!.length; i++) {
        _items[i].descCtrl.text = _savedItemDescs![i];
      }
    }
    if (_savedItemNotes != null) {
      for (int i = 0; i < _items.length && i < _savedItemNotes!.length; i++) {
        _items[i].notesCtrl.text = _savedItemNotes![i];
      }
    }
    setState(() {
      _isTranslated = false;
      _savedItemDescs = null;
      _savedItemNotes = null;
    });
  }

  /// Save as draft (incomplete invoice)
  Future<void> _saveDraft() async {
    final businessId = _businessInfo?['id'] as int?;
    if (businessId == null) return;
    try {
      await ref.read(businessRepositoryProvider).createInvoice(_buildInvoiceData('draft'));
      ref.invalidate(businessProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Borrador guardado'), backgroundColor: CkColors.warning500),
        );
        Navigator.of(context).pop({'refreshInvoices': true});
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  /// Save as pending (for in-person clients)
  Future<void> _saveInvoice() async {
    if (_items.isEmpty || _subtotalCents == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agrega al menos un item con precio')));
      return;
    }
    final businessId = _businessInfo?['id'] as int?;
    if (businessId == null) return;
    try {
      await ref.read(businessRepositoryProvider).createInvoice(_buildInvoiceData('pending'));
      ref.invalidate(businessProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Factura creada'), backgroundColor: CkColors.success500),
        );
        Navigator.of(context).pop({'refreshInvoices': true});
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error: $e')));
    }
  }

  /// Save and send to client via Connek chat
  Future<void> _saveAndSend() async {
    if (_items.isEmpty || _subtotalCents == 0) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Agrega al menos un item con precio')));
      return;
    }
    if (_selectedClientId == null) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Selecciona un cliente para enviar la factura')));
      return;
    }
    final businessId = _businessInfo?['id'] as int?;
    if (businessId == null) return;

    try {
      // 1. Create invoice with status 'sent'
      final result = await ref.read(businessRepositoryProvider).createInvoice(_buildInvoiceData('sent'));
      if (result == null) throw Exception('Error al crear factura');

      final invoiceId = result['id'];
      final invoiceNumber = result['invoice_number'] ?? 'INV';
      final totalCents = (result['amount_cents'] as num? ?? 0) + (result['tax_amount_cents'] as num? ?? 0);
      final total = (totalCents / 100).toStringAsFixed(2);

      // 2. Find or create conversation with client
      final db = Supabase.instance.client;
      final user = db.auth.currentUser;
      if (user == null) throw Exception('No auth');

      // Get my client id
      final myClient = await db.from('client').select('id').eq('user_id', user.id).limit(1).maybeSingle();
      if (myClient == null) throw Exception('No client profile');
      final myClientId = myClient['id'] as int;

      // Find existing conversation or create one
      int? conversationId;
      final existingConvs = await db
          .from('conversations')
          .select('id')
          .or('and(participant_1.eq.$myClientId,participant_2.eq.$_selectedClientId),and(participant_1.eq.$_selectedClientId,participant_2.eq.$myClientId)')
          .limit(1);
      if ((existingConvs as List).isNotEmpty) {
        conversationId = existingConvs[0]['id'] as int;
      } else {
        final newConv = await db.from('conversations').insert({
          'participant_1': myClientId,
          'participant_2': _selectedClientId,
        }).select('id').single();
        conversationId = newConv['id'] as int;
      }

      // 3. Send invoice message
      final messageContent = jsonEncode({
        'invoiceId': invoiceId,
        'invoiceNumber': invoiceNumber,
        'amount': total,
        'currency': _currency,
        'description': _clientName.isNotEmpty ? 'Factura para $_clientName' : 'Nueva factura',
        'pdfUrl': '/business/$businessId/invoices/$invoiceId/pdf',
      });

      await db.from('messages').insert({
        'conversation_id': conversationId,
        'sender': myClientId,
        'content': messageContent,
        'content_type': 'invoice',
        'sender_client': myClientId,
      });

      ref.invalidate(businessProvider);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text('Factura enviada a $_clientName'),
          backgroundColor: CkColors.success500,
        ));
        Navigator.of(context).pop({'refreshInvoices': true});
      }
    } catch (e) {
      debugPrint('❌ Send invoice error: $e');
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Error al enviar: $e')));
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final borderClr = isDark ? CkColors.neutral0.withValues(alpha: 0.07) : CkColors.neutral1000.withValues(alpha: 0.06);
    final textClr = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subClr = isDark ? CkColors.white54 : CkColors.neutral500!;
    final inputBg = isDark ? CkBnk.bnk1 : CkColors.neutral100;
    final breakdown = _taxBreakdown;

    return Scaffold(
      backgroundColor: bg,
      body: Stack(
        children: [
          SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
            child: SafeArea(
              child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
            // ── Header ────────────────────────────────────────────────────
            Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    // If there's data, ask to save as draft
                    final hasData = _items.any((i) => i.descCtrl.text.trim().isNotEmpty) || _selectedClientId != null;
                    if (hasData && _subtotalCents > 0) {
                      final action = await showDialog<String>(
                        context: context,
                        builder: (ctx) => AlertDialog(
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                          title: Text('Guardar borrador?', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
                          content: const Text('Tienes datos sin guardar. ¿Quieres guardarlos como borrador?'),
                          actions: [
                            TextButton(onPressed: () => Navigator.pop(ctx, 'discard'), child: const Text('Descartar')),
                            FilledButton(onPressed: () => Navigator.pop(ctx, 'draft'), child: const Text('Guardar borrador')),
                          ],
                        ),
                      );
                      if (action == 'draft') {
                        await _saveDraft();
                        return;
                      }
                    }
                    if (mounted) Navigator.of(context).pop();
                  },
                  child: Container(
                    width: 40, height: 40,
                    decoration: BoxDecoration(color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral0, borderRadius: BorderRadius.circular(12)),
                    child: Icon(Icons.arrow_back_ios_new_rounded, size: 16, color: textClr),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(child: Text(_docType == 'cotizacion' ? 'Crear Cotización' : 'Crear Factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 22, fontWeight: FontWeight.w800, color: textClr, letterSpacing: -0.5))),
              ],
            ),

            const SizedBox(height: 14),

            // ── Doc Type + Language Toolbar ───────────────────────────────
            Container(
              padding: const EdgeInsets.all(4),
              decoration: BoxDecoration(
                color: cardBg,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: borderClr),
              ),
              child: Row(children: [
                // ── Factura / Cotización toggle ────────────────────────
                Expanded(
                  child: Row(children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _docType = 'factura'),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _docType == 'factura' ? _indigo : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.receipt_long_rounded, size: 14, color: _docType == 'factura' ? CkColors.neutral0 : subClr),
                            const SizedBox(width: 5),
                            Text('Factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: _docType == 'factura' ? CkColors.neutral0 : subClr)),
                          ]),
                        ),
                      ),
                    ),
                    Expanded(
                      child: GestureDetector(
                        onTap: () => setState(() => _docType = 'cotizacion'),
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 180),
                          padding: const EdgeInsets.symmetric(vertical: 10),
                          decoration: BoxDecoration(
                            color: _docType == 'cotizacion' ? _purple : Colors.transparent,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                            Icon(Icons.description_outlined, size: 14, color: _docType == 'cotizacion' ? CkColors.neutral0 : subClr),
                            const SizedBox(width: 5),
                            Text('Cotización', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: _docType == 'cotizacion' ? CkColors.neutral0 : subClr)),
                          ]),
                        ),
                      ),
                    ),
                  ]),
                ),
                // ── Divider ────────────────────────────────────────────
                Container(width: 1, height: 28, color: borderClr, margin: const EdgeInsets.symmetric(horizontal: 6)),
                // ── Language selector ──────────────────────────────────
                ...['es', 'en', 'fr', 'pt'].map((lang) => GestureDetector(
                  onTap: () {
                    // Restore originals first (has its own setState), then update language.
                    if (_isTranslated) _restoreOriginalContent();
                    setState(() => _pdfLanguage = lang);
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    margin: const EdgeInsets.symmetric(horizontal: 2),
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    decoration: BoxDecoration(
                      color: _pdfLanguage == lang ? _indigo.withValues(alpha: 0.12) : Colors.transparent,
                      borderRadius: BorderRadius.circular(8),
                      border: _pdfLanguage == lang ? Border.all(color: _indigo.withValues(alpha: 0.4)) : null,
                    ),
                    child: Text(lang.toUpperCase(), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w800, color: _pdfLanguage == lang ? _indigo : subClr)),
                  ),
                )),
                // ── Translate button ──────────────────────────────────
                if (_pdfLanguage != 'es') ...[
                  Container(width: 1, height: 28, color: borderClr, margin: const EdgeInsets.symmetric(horizontal: 4)),
                  if (_isTranslating)
                    const SizedBox(
                      width: 28, height: 28,
                      child: Padding(padding: EdgeInsets.all(6), child: CircularProgressIndicator(strokeWidth: 2, color: _indigo)),
                    )
                  else if (_isTranslated)
                    GestureDetector(
                      onTap: _restoreOriginalContent,
                      child: Tooltip(
                        message: 'Restaurar original',
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: _green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.restore_rounded, size: 16, color: _green),
                        ),
                      ),
                    )
                  else
                    GestureDetector(
                      onTap: _translateInvoiceContent,
                      child: Tooltip(
                        message: 'Traducir contenido',
                        child: Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                          child: const Icon(Icons.translate_rounded, size: 16, color: _indigo),
                        ),
                      ),
                    ),
                ],
              ]),
            ),

            const SizedBox(height: 16),

            // ── Client ────────────────────────────────────────────────────
            _SectionLabel(label: 'Cliente', isDark: isDark),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(16), border: Border.all(color: borderClr)),
              child: Column(
                children: [
                  if (_selectedClientId != null || _clientName.isNotEmpty)
                    Row(
                      children: [
                        Container(
                          width: 36, height: 36,
                          decoration: BoxDecoration(color: _green.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                          child: Center(child: Text(_clientName.isNotEmpty ? _clientName[0].toUpperCase() : '?', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, color: _green))),
                        ),
                        const SizedBox(width: 12),
                        Expanded(child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(_clientName, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600, color: textClr)),
                            if (_clientEmail.isNotEmpty || _clientPhone.isNotEmpty)
                              Text('${_clientEmail.isNotEmpty ? _clientEmail : ''} ${_clientPhone.isNotEmpty ? '· $_clientPhone' : ''}'.trim(),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ],
                        )),
                        IconButton(
                          icon: Icon(HugeIcons.strokeRoundedCancel01, size: 18, color: subClr),
                          onPressed: () => setState(() { _selectedClientId = null; _clientName = ''; _clientEmail = ''; _clientPhone = ''; _clientSearchCtrl.clear(); }),
                        ),
                      ],
                    )
                  else ...[
                    TextField(
                      controller: _clientSearchCtrl,
                      onChanged: _searchClients,
                      style: TextStyle(color: textClr),
                      decoration: InputDecoration(
                        hintText: 'Buscar cliente...',
                        hintStyle: TextStyle(color: subClr),
                        filled: true,
                        fillColor: inputBg,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(12), borderSide: BorderSide.none),
                        prefixIcon: Icon(HugeIcons.strokeRoundedSearch01, color: subClr, size: 18),
                      ),
                    ),
                    if (_clientResults.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      ...(_clientResults.take(5).map((c) => ListTile(
                        dense: true,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                        title: Text('${c['first_name']} ${c['last_name'] ?? ''}', style: TextStyle(color: textClr, fontSize: 13, fontWeight: FontWeight.w600)),
                        subtitle: (c['email'] ?? c['phone']) != null
                            ? Text('${c['email'] ?? ''} ${c['phone'] ?? ''}'.trim(), style: TextStyle(color: subClr, fontSize: 11))
                            : null,
                        onTap: () => setState(() {
                          _selectedClientId = (c['id'] as num?)?.toInt();
                          _clientName = '${c['first_name']} ${c['last_name'] ?? ''}'.trim();
                          _clientEmail = c['email']?.toString() ?? '';
                          _clientPhone = c['phone']?.toString() ?? '';
                          _clientResults = [];
                          _clientSearchCtrl.clear();
                        }),
                      ))),
                    ] else if (_clientResults.isEmpty && _clientSearchCtrl.text.trim().length >= 2) ...[
                      const SizedBox(height: 8),
                      GestureDetector(
                        onTap: () => _quickCreateClient(_clientSearchCtrl.text.trim()),
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: CkColors.warning50,
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(color: CkColors.warning200),
                          ),
                          child: Row(children: [
                            Container(
                              width: 32, height: 32,
                              decoration: BoxDecoration(color: CkColors.warning500.withValues(alpha: 0.15), borderRadius: BorderRadius.circular(8)),
                              child: const Icon(Icons.person_add_alt_1_rounded, size: 16, color: CkColors.warning500),
                            ),
                            const SizedBox(width: 10),
                            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('No se encontró "${_clientSearchCtrl.text.trim()}"', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: CkColors.warning800)),
                              Text('Toca para crear este cliente', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.warning700)),
                            ])),
                            const Icon(Icons.add_circle_outline_rounded, size: 20, color: CkColors.warning500),
                          ]),
                        ),
                      ),
                    ] else if (_recentClients.isNotEmpty && _clientSearchCtrl.text.isEmpty) ...[
                      const SizedBox(height: 10),
                      Text('Clientes recientes:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr)),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6, runSpacing: 6,
                        children: _recentClients.take(6).map((c) {
                          final name = '${c['first_name'] ?? c['name'] ?? ''} ${c['last_name'] ?? ''}'.trim();
                          if (name.isEmpty) return const SizedBox.shrink();
                          return GestureDetector(
                            onTap: () => setState(() {
                              _selectedClientId = (c['id'] as num?)?.toInt();
                              _clientName = name;
                              _clientEmail = c['email']?.toString() ?? '';
                              _clientPhone = c['phone']?.toString() ?? '';
                            }),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                              decoration: BoxDecoration(
                                color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.info50,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(name, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: _indigo)),
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ],
              ),
            ),

            const SizedBox(height: 20),

            // ── Line Items ────────────────────────────────────────────────
            Row(
              children: [
                _SectionLabel(label: 'Items', isDark: isDark),
                const Spacer(),
                GestureDetector(
                  onTap: () => setState(() => _items.add(_LineItem())),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(10)),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: _indigo),
                        const SizedBox(width: 4),
                        Text('Agregar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: _indigo)),
                      ],
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 8),

            // ── Quick-add from services ─────────────────────────────
            if (_serviceSuggestions.isNotEmpty) ...[
              Text('Agregar servicio rápido:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: subClr)),
              const SizedBox(height: 6),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _serviceSuggestions.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final svc = _serviceSuggestions[i];
                    final name = svc['name'] ?? svc['title'] ?? 'Servicio';
                    final rawPrice = svc['price'] ?? svc['base_price'];
                    final price = rawPrice is num ? rawPrice.toDouble() : double.tryParse(rawPrice?.toString() ?? '') ?? 0.0;
                    return GestureDetector(
                      onTap: () => setState(() {
                        _items.add(_LineItem(description: name.toString(), quantity: 1, unitPrice: price));
                      }),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: _indigo.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: _indigo.withValues(alpha: 0.2)),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          const Icon(HugeIcons.strokeRoundedAdd01, size: 12, color: _indigo),
                          const SizedBox(width: 4),
                          Text('$name', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: _indigo)),
                          if (price > 0) ...[
                            const SizedBox(width: 4),
                            Text('\$${price.toStringAsFixed(0)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: _indigo.withValues(alpha: 0.7))),
                          ],
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
            ],

            ...List.generate(_items.length, (i) => _LineItemCard(
              item: _items[i],
              index: i,
              isDark: isDark,
              cardBg: cardBg,
              borderClr: borderClr,
              inputBg: inputBg,
              textClr: textClr,
              subClr: subClr,
              catalog: _catalog,
              onRemove: _items.length > 1 ? () => setState(() { _items[i].dispose(); _items.removeAt(i); }) : null,
              onChanged: () => setState(() {}),
              onCreateNew: (name, price, type) => _createCatalogItem(name, price, type),
            )),

            const SizedBox(height: 20),

            // ── Discount ──────────────────────────────────────────────────
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
              decoration: BoxDecoration(
                color: isDark ? CkColors.neutral0.withValues(alpha: 0.04) : CkColors.neutral50,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: isDark ? CkColors.white12 : CkColors.neutral200),
              ),
              child: Row(
                children: [
                  const Icon(HugeIcons.strokeRoundedPercentCircle, size: 18, color: _green),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextField(
                      controller: _discountCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                      onChanged: (_) => setState(() {}),
                      style: TextStyle(color: textClr, fontSize: 14),
                      decoration: InputDecoration(
                        hintText: _discountIsPercent ? 'Descuento (%)' : 'Descuento (monto)',
                        hintStyle: TextStyle(color: subClr, fontSize: 13),
                        border: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Toggle % vs flat
                  GestureDetector(
                    onTap: () => setState(() => _discountIsPercent = !_discountIsPercent),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: _green.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        _discountIsPercent ? '%' : '\$',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w800, color: _green),
                      ),
                    ),
                  ),
                  if (_discountCents > 0) ...[
                    const SizedBox(width: 8),
                    Text('-${_fmtCents(_discountCents)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: _green)),
                  ],
                ],
              ),
            ),

            const SizedBox(height: 16),

            // ── Totals ────────────────────────────────────────────────────
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: isDark ? [CkColors.neutral900, CkColors.neutral800] : [CkColors.neutral0, CkColors.neutral50],
                  begin: Alignment.topLeft, end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: _indigo.withValues(alpha: 0.2)),
              ),
              child: Column(
                children: [
                  _TotalRow(label: 'Subtotal', value: _fmtCents(_subtotalCents), isDark: isDark),
                  if (_discountCents > 0) ...[
                    const SizedBox(height: 6),
                    _TotalRow(
                      label: _discountIsPercent ? 'Descuento (${_discountCtrl.text.trim()}%)' : 'Descuento',
                      value: '-${_fmtCents(_discountCents)}',
                      isDark: isDark,
                      isSecondary: true,
                      valueColor: _green,
                    ),
                  ],
                  if (_applyTax) ...[
                    const SizedBox(height: 8),
                    _TotalRow(label: '${breakdown.tax1Label} (${breakdown.tax1Rate}%)', value: _fmtCents(breakdown.tax1Cents), isDark: isDark, isSecondary: true),
                    if (breakdown.tax2Label != null) ...[
                      const SizedBox(height: 6),
                      _TotalRow(label: '${breakdown.tax2Label} (${breakdown.tax2Rate}%)', value: _fmtCents(breakdown.tax2Cents), isDark: isDark, isSecondary: true),
                    ],
                  ],
                  const SizedBox(height: 12),
                  Divider(color: isDark ? CkColors.white12 : CkColors.black12),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('TOTAL', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w800, color: _indigo)),
                      Text('${_fmtCents(breakdown.totalCents)} $_currency', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 24, fontWeight: FontWeight.w900, color: _indigo)),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            // ── PDF Preview ───────────────────────────────────────────
            _SectionLabel(label: 'Vista Previa', isDark: isDark),
            const SizedBox(height: 8),
            _InvoicePreview(
              style: _style,
              businessInfo: _businessInfo,
              clientName: _clientName,
              items: _items,
              breakdown: breakdown,
              applyTax: _applyTax,
              currency: _currency,
              dueDate: _dueDate,
              description: _descriptionCtrl.text,
              fmtCents: _fmtCents,
              docType: _docType,
              language: _pdfLanguage,
            ),

            const SizedBox(height: 24),

            // ── Action Buttons ────────────────────────────────────────
            Row(
              children: [
                // Back
                Expanded(
                  child: GestureDetector(
                    onTap: () => Navigator.of(context).pop(),
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral200,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Center(
                        child: Text('Cancelar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: isDark ? CkColors.white70 : CkColors.neutral700)),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                // Save as pending
                Expanded(
                  child: GestureDetector(
                    onTap: _saveInvoice,
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        color: isDark ? CkColors.neutral0.withValues(alpha: 0.1) : CkColors.info50,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: _indigo.withValues(alpha: 0.3)),
                      ),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 16, color: _indigo),
                          Text('Guardar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w700, color: _indigo)),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Send to client via chat
                Expanded(
                  flex: 2,
                  child: GestureDetector(
                    onTap: _saveAndSend,
                    child: Container(
                      height: 52,
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(colors: [_indigo, _purple]),
                        borderRadius: BorderRadius.circular(14),
                        boxShadow: [BoxShadow(color: _indigo.withValues(alpha: 0.3), blurRadius: 12, offset: const Offset(0, 4))],
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(HugeIcons.strokeRoundedSent, size: 18, color: CkColors.neutral0),
                          const SizedBox(width: 8),
                          Text('Enviar al Cliente', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700, color: CkColors.neutral0)),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 40),
          ],
        ),
        ),
      ),
      // ── Fixed voice indicator (top overlay, glassmorphism) ────
      if (_isListening || _voiceParsing)
        Positioned(
          top: 0, left: 0, right: 0,
          child: SafeArea(
            child: Container(
              margin: const EdgeInsets.fromLTRB(12, 6, 12, 0),
              decoration: BoxDecoration(
                color: (isDark ? CkBnk.bnk1 : CkColors.neutral0).withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: _indigo.withValues(alpha: 0.15)),
                boxShadow: [
                  BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.08), blurRadius: 24, offset: const Offset(0, 8)),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(20),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        // Top row: icon + status + controls
                        Row(children: [
                          // Animated pulse dot
                          if (_isListening && !_voiceParsing)
                            TweenAnimationBuilder<double>(
                              tween: Tween(begin: 0.4, end: 1.0),
                              duration: const Duration(milliseconds: 800),
                              builder: (_, v, __) => Container(
                                width: 10, height: 10,
                                decoration: BoxDecoration(
                                  color: _indigo.withValues(alpha: v),
                                  shape: BoxShape.circle,
                                  boxShadow: [BoxShadow(color: _indigo.withValues(alpha: v * 0.5), blurRadius: 8)],
                                ),
                              ),
                            )
                          else
                            Container(width: 10, height: 10, decoration: BoxDecoration(color: subClr.withValues(alpha: 0.3), shape: BoxShape.circle)),
                          const SizedBox(width: 10),
                          Text(
                            _voiceParsing ? 'Procesando...' : 'Escuchando',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: textClr),
                          ),
                          const Spacer(),
                          if (_voiceParsing)
                            SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: _indigo))
                          else
                            GestureDetector(
                              onTap: _stopVoiceInput,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                                decoration: BoxDecoration(
                                  color: _indigo.withValues(alpha: 0.1),
                                  borderRadius: BorderRadius.circular(10),
                                ),
                                child: Text('Finalizar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: _indigo)),
                              ),
                            ),
                        ]),
                        const SizedBox(height: 10),
                        // Assistant response
                        if (_assistantMessage.isNotEmpty)
                          Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                            decoration: BoxDecoration(
                              color: _indigo.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Row(children: [
                              const Icon(HugeIcons.strokeRoundedMic01, size: 14, color: _indigo),
                              const SizedBox(width: 8),
                              Expanded(child: Text(_assistantMessage, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: _indigo, fontWeight: FontWeight.w500))),
                            ]),
                          ),
                        // Transcript box
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: isDark ? CkColors.neutral0.withValues(alpha: 0.06) : CkColors.neutral50,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Text(
                            _voiceParsing
                                ? _voiceText
                                : (_voiceText.isEmpty
                                    ? 'Di: "3 cortes a 25 para Miguel"\nDi "gracias" para cerrar'
                                    : _voiceText),
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              color: _voiceText.isEmpty && !_voiceParsing
                                  ? subClr
                                  : textClr,
                              fontStyle: _voiceText.isEmpty && !_voiceParsing ? FontStyle.italic : FontStyle.normal,
                              height: 1.5,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      // ── Floating voice button ────────────────────────────────
      Positioned(
        right: 16,
        bottom: 24,
        child: GestureDetector(
          onTap: _isListening ? _stopVoiceInput : _startVoiceInput,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: _isListening ? 64 : 52,
            height: _isListening ? 64 : 52,
            decoration: BoxDecoration(
              gradient: _isListening
                  ? const LinearGradient(colors: [CkColors.error500, CkColors.error600])
                  : const LinearGradient(colors: [_indigo, _purple]),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: (_isListening ? _red : _indigo).withValues(alpha: 0.4),
                  blurRadius: _isListening ? 20 : 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Icon(
              _isListening ? HugeIcons.strokeRoundedStop : HugeIcons.strokeRoundedMic01,
              size: _isListening ? 26 : 22,
              color: CkColors.neutral0,
            ),
          ),
        ),
      ),
      ],
      ),
    );
  }

  String _fmtCents(int cents) => '\$${(cents / 100).toStringAsFixed(2)}';
}

// ── Line Item Model ──────────────────────────────────────────────────────────

class _LineItem {
  final TextEditingController descCtrl;
  final TextEditingController qtyCtrl;
  final TextEditingController priceCtrl;
  final TextEditingController notesCtrl;

  _LineItem({String description = '', double quantity = 1, double unitPrice = 0, String notes = ''})
      : descCtrl = TextEditingController(text: description),
        qtyCtrl = TextEditingController(text: quantity > 0 ? quantity.toString() : '1'),
        priceCtrl = TextEditingController(text: unitPrice > 0 ? unitPrice.toStringAsFixed(2) : ''),
        notesCtrl = TextEditingController(text: notes);

  double get quantity => double.tryParse(qtyCtrl.text) ?? 1;
  double get unitPrice => double.tryParse(priceCtrl.text) ?? 0;
  double get total => quantity * unitPrice;

  void dispose() {
    descCtrl.dispose();
    qtyCtrl.dispose();
    priceCtrl.dispose();
    notesCtrl.dispose();
  }
}

// ── Line Item Card ───────────────────────────────────────────────────────────

class _LineItemCard extends StatefulWidget {
  final _LineItem item;
  final int index;
  final bool isDark;
  final Color cardBg, borderClr, inputBg, textClr, subClr;
  final VoidCallback? onRemove;
  final VoidCallback onChanged;
  final List<Map<String, dynamic>> catalog;
  final Future<void> Function(String name, double price, String type)? onCreateNew;

  const _LineItemCard({
    required this.item, required this.index, required this.isDark,
    required this.cardBg, required this.borderClr, required this.inputBg,
    required this.textClr, required this.subClr, this.onRemove, required this.onChanged,
    this.catalog = const [], this.onCreateNew,
  });

  @override
  State<_LineItemCard> createState() => _LineItemCardState();
}

class _LineItemCardState extends State<_LineItemCard> {
  List<Map<String, dynamic>> _suggestions = [];
  bool _showSuggestions = false;
  final FocusNode _descFocus = FocusNode();

  static const _kTypeIcon = {
    'service': HugeIcons.strokeRoundedSettings01,
    'material': HugeIcons.strokeRoundedPackage,
    'event': HugeIcons.strokeRoundedCalendar01,
  };
  static const _kTypeColor = {
    'service': CkColors.primary600,
    'material': CkColors.warning500,
    'event': CkColors.success500,
  };

  @override
  void initState() {
    super.initState();
    _descFocus.addListener(() {
      if (!_descFocus.hasFocus && mounted) {
        Future.delayed(const Duration(milliseconds: 200), () {
          if (mounted) setState(() => _showSuggestions = false);
        });
      }
    });
  }

  @override
  void dispose() {
    _descFocus.dispose();
    super.dispose();
  }

  String _currentQuery = '';

  void _onDescChanged(String q) {
    widget.onChanged();
    final ql = q.trim().toLowerCase();
    _currentQuery = q.trim();
    if (ql.isEmpty) {
      setState(() { _showSuggestions = false; _suggestions = []; });
      return;
    }
    final results = widget.catalog.where((c) {
      final name = (c['name'] as String? ?? '').toLowerCase();
      final desc = (c['description'] as String? ?? '').toLowerCase();
      return name.contains(ql) || desc.contains(ql) || ql.split(' ').any((w) => w.length > 2 && name.contains(w));
    }).take(6).toList();
    setState(() {
      _suggestions = results;
      // Show suggestions if we have results OR if query is long enough to offer "create new"
      _showSuggestions = results.isNotEmpty || ql.length >= 3;
    });
  }

  Widget _buildCreateOption({
    required IconData icon,
    required Color color,
    required String label,
    required String type,
    required Color textClr,
    required Color subClr,
  }) {
    return InkWell(
      onTap: () async {
        final price = widget.item.unitPrice;
        setState(() { _showSuggestions = false; _suggestions = []; });
        await widget.onCreateNew?.call(_currentQuery, price, type);
      },
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        child: Row(children: [
          Container(
            width: 28, height: 28,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(7),
              border: Border.all(color: color.withValues(alpha: 0.3), width: 1.5),
            ),
            child: Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: color),
          ),
          const SizedBox(width: 10),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Crear "$_currentQuery" como $label', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: textClr)),
            Text('Se guardará en tu catálogo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: subClr)),
          ])),
          Icon(icon, size: 16, color: color),
        ]),
      ),
    );
  }

  void _selectSuggestion(Map<String, dynamic> s) {
    final name = s['name']?.toString() ?? '';
    final price = (s['price'] as num?)?.toDouble() ?? 0;
    widget.item.descCtrl.text = name;
    widget.item.priceCtrl.text = price > 0 ? price.toStringAsFixed(2) : widget.item.priceCtrl.text;
    widget.onChanged();
    setState(() { _showSuggestions = false; _suggestions = []; });
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final index = widget.index;
    final isDark = widget.isDark;
    final cardBg = widget.cardBg;
    final borderClr = widget.borderClr;
    final inputBg = widget.inputBg;
    final textClr = widget.textClr;
    final subClr = widget.subClr;
    final onRemove = widget.onRemove;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: cardBg, borderRadius: BorderRadius.circular(14), border: Border.all(color: borderClr)),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 28, height: 28,
                decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(8)),
                child: Center(child: Text('${index + 1}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w700, color: _indigo))),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.descCtrl,
                  focusNode: _descFocus,
                  onChanged: _onDescChanged,
                  autocorrect: true,
                  enableSuggestions: true,
                  style: TextStyle(color: textClr, fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'Buscar servicio, material o escribir...',
                    hintStyle: TextStyle(color: subClr, fontSize: 13),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (onRemove != null)
                IconButton(
                  icon: const Icon(HugeIcons.strokeRoundedDelete02, size: 16, color: _red),
                  onPressed: onRemove,
                  constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                  padding: EdgeInsets.zero,
                ),
            ],
          ),
          // ── Autocomplete suggestions ──────────────────────────────
          if (_showSuggestions)
            Container(
              margin: const EdgeInsets.only(top: 6, bottom: 6),
              decoration: BoxDecoration(
                color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: borderClr),
              ),
              constraints: const BoxConstraints(maxHeight: 240),
              child: ListView(
                shrinkWrap: true,
                padding: EdgeInsets.zero,
                children: [
                  // Existing catalog matches
                  ..._suggestions.map((s) {
                    final type = s['type']?.toString() ?? 'item';
                    final icon = _kTypeIcon[type] ?? HugeIcons.strokeRoundedTag01;
                    final color = _kTypeColor[type] ?? _indigo;
                    final price = (s['price'] as num?)?.toDouble() ?? 0;
                    return InkWell(
                      onTap: () => _selectSuggestion(s),
                      borderRadius: BorderRadius.circular(8),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                        child: Row(children: [
                          Container(
                            width: 28, height: 28,
                            decoration: BoxDecoration(color: color.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(7)),
                            child: Icon(icon, size: 14, color: color),
                          ),
                          const SizedBox(width: 10),
                          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(s['name']?.toString() ?? '', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w600, color: textClr), maxLines: 1, overflow: TextOverflow.ellipsis),
                            if ((s['description'] ?? '').toString().isNotEmpty)
                              Text(s['description'].toString(), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: subClr), maxLines: 1, overflow: TextOverflow.ellipsis),
                          ])),
                          if (price > 0)
                            Text('\$${price.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: color)),
                        ]),
                      ),
                    );
                  }),

                  // ── "Create new" options when no exact match ──
                  if (_currentQuery.length >= 3 && widget.onCreateNew != null) ...[
                    if (_suggestions.isNotEmpty)
                      Divider(height: 1, color: borderClr),
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      child: Text('No encontrado? Crear nuevo:', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w600, color: subClr)),
                    ),
                    _buildCreateOption(
                      icon: HugeIcons.strokeRoundedSettings01,
                      color: CkColors.primary600,
                      label: 'Servicio',
                      type: 'service',
                      textClr: textClr, subClr: subClr,
                    ),
                    _buildCreateOption(
                      icon: HugeIcons.strokeRoundedPackage,
                      color: CkColors.warning500,
                      label: 'Recurso / Material',
                      type: 'material',
                      textClr: textClr, subClr: subClr,
                    ),
                    _buildCreateOption(
                      icon: HugeIcons.strokeRoundedCalendar01,
                      color: CkColors.success500,
                      label: 'Evento',
                      type: 'event',
                      textClr: textClr, subClr: subClr,
                    ),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          Row(
            children: [
              SizedBox(
                width: 70,
                child: TextField(
                  controller: item.qtyCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                  onChanged: (_) => widget.onChanged(),
                  style: TextStyle(color: textClr, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Cant.',
                    labelStyle: TextStyle(fontSize: 11, color: subClr),
                    filled: true, fillColor: inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: item.priceCtrl,
                  keyboardType: const TextInputType.numberWithOptions(decimal: true),
                  inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d.]'))],
                  onChanged: (_) => widget.onChanged(),
                  style: TextStyle(color: textClr, fontSize: 14),
                  decoration: InputDecoration(
                    labelText: 'Precio unitario',
                    labelStyle: TextStyle(fontSize: 11, color: subClr),
                    prefixText: '\$ ',
                    filled: true, fillColor: inputBg,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(10), borderSide: BorderSide.none),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              SizedBox(
                width: 80,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('Total', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: subClr)),
                    Text('\$${item.total.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w800, color: _indigo)),
                  ],
                ),
              ),
            ],
          ),
          // ── Optional notes ─────────────────────────────────────────
          const SizedBox(height: 8),
          TextField(
            controller: item.notesCtrl,
            onChanged: (_) => widget.onChanged(),
            autocorrect: true,
            enableSuggestions: true,
            style: TextStyle(color: subClr, fontSize: 12),
            maxLines: 1,
            decoration: InputDecoration(
              hintText: 'Nota (opcional)',
              hintStyle: TextStyle(color: subClr.withValues(alpha: 0.5), fontSize: 12),
              border: InputBorder.none,
              isDense: true,
              contentPadding: const EdgeInsets.only(top: 2),
              prefixIcon: Icon(HugeIcons.strokeRoundedNote01, size: 14, color: subClr.withValues(alpha: 0.5)),
              prefixIconConstraints: const BoxConstraints(minWidth: 24, minHeight: 0),
            ),
          ),
        ],
      ),
    );
  }
}

// ── Supporting Widgets ───────────────────────────────────────────────────────

class _SectionLabel extends StatelessWidget {
  final String label;
  final bool isDark;
  const _SectionLabel({required this.label, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Container(width: 3, height: 16, decoration: BoxDecoration(color: _indigo, borderRadius: BorderRadius.circular(2))),
        const SizedBox(width: 8),
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 15, fontWeight: FontWeight.w700, color: isDark ? CkColors.neutral0 : CkColors.neutral800)),
      ],
    );
  }
}

class _TaxChip extends StatelessWidget {
  final String label;
  final double rate;
  final bool isDark;
  const _TaxChip({required this.label, required this.rate, required this.isDark});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: _indigo.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
      child: Text('$label ${rate.toStringAsFixed(rate % 1 == 0 ? 0 : 3)}%', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, fontWeight: FontWeight.w700, color: _indigo)),
    );
  }
}

// ── Invoice Preview Widget ────────────────────────────────────────────────────

class _InvoicePreview extends StatelessWidget {
  final InvoiceStyle style;
  final Map<String, dynamic>? businessInfo;
  final String clientName;
  final List<_LineItem> items;
  final TaxBreakdown breakdown;
  final bool applyTax;
  final String currency;
  final DateTime dueDate;
  final String description;
  final String Function(int) fmtCents;
  final String docType;
  final String language;

  const _InvoicePreview({
    required this.style,
    required this.businessInfo,
    required this.clientName,
    required this.items,
    required this.breakdown,
    required this.applyTax,
    required this.currency,
    required this.dueDate,
    required this.description,
    required this.fmtCents,
    this.docType = 'factura',
    this.language = 'es',
  });

  String _label(String key) => _kPdfLabels[language]?[key] ?? _kPdfLabels['en']![key]!;

  String get _docTitle {
    final key = docType == 'cotizacion' ? 'doc_cotizacion' : 'doc_factura';
    return _label(key);
  }

  String? get _bizLogo {
    final img = businessInfo?['profile_image'] as String?;
    if (img != null && img.startsWith('http')) return img;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    const primaryBlue = CkColors.neutral700;
    const accentBlue = CkColors.info500;
    final bizName = businessInfo?['name'] ?? 'Mi Negocio';
    final bizPhone = businessInfo?['phone']?.toString() ?? '';
    final bizAddress = businessInfo?['address']?.toString() ?? 'No Address';
    final bizEmail = businessInfo?['email']?.toString() ?? '';
    final invNumber = 'INV-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
    final now = DateFormat('yyyy-MM-dd').format(DateTime.now());
    final due = DateFormat('yyyy-MM-dd').format(dueDate);

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.neutral300!),
        boxShadow: [BoxShadow(color: CkColors.neutral1000.withValues(alpha: 0.08), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // ── Document type badge ──────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
            color: docType == 'cotizacion' ? CkColors.secondary600 : CkColors.primary600,
            child: Row(children: [
              Icon(
                docType == 'cotizacion' ? Icons.description_outlined : Icons.receipt_long_rounded,
                size: 12, color: CkColors.white70,
              ),
              const SizedBox(width: 6),
              Text(_docTitle, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w800, color: CkColors.neutral0, letterSpacing: 1.5)),
            ]),
          ),
          // ── Header: Business name + Connek logo ─────────────────
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Business info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(bizName, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w800, color: primaryBlue), maxLines: 2, overflow: TextOverflow.ellipsis),
                      if (bizPhone.isNotEmpty) Text(bizPhone, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.neutral500)),
                      Text(bizAddress, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.neutral500)),
                    ],
                  ),
                ),
                // Connek logo + invoice meta
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Image.asset('assets/images/conneck_logo_dark.png', height: 28, errorBuilder: (_, __, ___) =>
                      Text('connek', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 18, fontWeight: FontWeight.w800, color: primaryBlue))),
                    const SizedBox(height: 8),
                    Text(_label('invoice_no'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: CkColors.neutral400, fontStyle: FontStyle.italic)),
                    Text(invNumber, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: primaryBlue)),
                    Text(_label('issued'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: CkColors.neutral400, fontStyle: FontStyle.italic)),
                    Text(now, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: primaryBlue)),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // ── Bill From / Bill To / Amount Due ────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: LayoutBuilder(builder: (ctx, constraints) {
              final narrow = constraints.maxWidth < 380;
              final billFrom = Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: CkColors.neutral50, borderRadius: BorderRadius.circular(6), border: Border.all(color: CkColors.neutral200!)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_label('bill_from'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5)),
                  const SizedBox(height: 3),
                  Text(bizName, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: primaryBlue), maxLines: 2, overflow: TextOverflow.ellipsis),
                  if (bizPhone.isNotEmpty) Text(bizPhone, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.neutral500)),
                  Text(bizAddress, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.neutral500)),
                ]),
              );
              final billTo = Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: CkColors.neutral50, borderRadius: BorderRadius.circular(6), border: Border.all(color: CkColors.neutral200!)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_label('bill_to'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5)),
                  const SizedBox(height: 3),
                  Text(clientName.isNotEmpty ? clientName : 'Client name', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: primaryBlue), maxLines: 2, overflow: TextOverflow.ellipsis),
                ]),
              );
              final amountDueBox = Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(color: accentBlue, borderRadius: BorderRadius.circular(6)),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(_label('amount_due'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, fontWeight: FontWeight.w700, color: CkColors.white70, letterSpacing: 0.5)),
                  const SizedBox(height: 4),
                  Text(currency, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.white70)),
                  FittedBox(fit: BoxFit.scaleDown, child: Text(fmtCents(breakdown.totalCents), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w900, color: CkColors.neutral0))),
                  const SizedBox(height: 4),
                  Text('${_label('due')} $due', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 7, color: CkColors.white70)),
                ]),
              );

              if (narrow) {
                return Column(children: [
                  Row(children: [Expanded(child: billFrom), const SizedBox(width: 8), Expanded(child: billTo)]),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: amountDueBox),
                ]);
              }
              return IntrinsicHeight(child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(child: billFrom),
                  const SizedBox(width: 8),
                  Expanded(child: billTo),
                  const SizedBox(width: 8),
                  SizedBox(width: 110, child: amountDueBox),
                ],
              ));
            }),
          ),

          const SizedBox(height: 16),

          // ── Items table ─────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            child: Column(
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: CkColors.neutral200, width: 2))),
                  child: Row(
                    children: [
                      Expanded(flex: 5, child: Text(_label('description'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5))),
                      SizedBox(width: 35, child: Text(_label('qty'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5), textAlign: TextAlign.center)),
                      SizedBox(width: 60, child: Text(_label('price'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5), textAlign: TextAlign.right)),
                      SizedBox(width: 60, child: Text(_label('total'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, fontWeight: FontWeight.w700, color: CkColors.neutral500, letterSpacing: 0.5), textAlign: TextAlign.right)),
                    ],
                  ),
                ),
                // Rows
                ...List.generate(items.length, (i) {
                  final item = items[i];
                  final rowBg = i.isEven ? Colors.transparent : CkColors.neutral50;
                  return Container(
                    color: rowBg,
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                    child: Row(
                      children: [
                        Expanded(flex: 5, child: Text(item.descCtrl.text.isEmpty ? 'Item ${i + 1}' : item.descCtrl.text, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: primaryBlue), maxLines: 1, overflow: TextOverflow.ellipsis)),
                        SizedBox(width: 35, child: Text('${item.quantity}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.neutral600), textAlign: TextAlign.center)),
                        SizedBox(width: 60, child: Text(fmtCents((item.unitPrice * 100).round()), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.neutral600), textAlign: TextAlign.right)),
                        SizedBox(width: 60, child: Text(fmtCents((item.total * 100).round()), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w600, color: primaryBlue), textAlign: TextAlign.right)),
                      ],
                    ),
                  );
                }),
              ],
            ),
          ),

          const SizedBox(height: 12),

          // ── Totals ──────────────────────────────────────────────
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                SizedBox(
                  width: 180,
                  child: Column(
                    children: [
                      _PreviewTotalRow(label: _label('subtotal'), value: fmtCents(breakdown.subtotalCents)),
                      if (applyTax) ...[
                        _PreviewTotalRow(label: '${breakdown.tax1Label} (${breakdown.tax1Rate}%):', value: fmtCents(breakdown.tax1Cents)),
                        if (breakdown.tax2Label != null)
                          _PreviewTotalRow(label: '${breakdown.tax2Label} (${breakdown.tax2Rate}%):', value: fmtCents(breakdown.tax2Cents)),
                      ],
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Text(_label('total_amount'), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, fontWeight: FontWeight.w700, color: CkColors.neutral800)),
                          const SizedBox(width: 8),
                          Text(fmtCents(breakdown.totalCents), style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w900, color: CkColors.success600)),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          if (description.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
              child: Text('${_label('notes')} $description', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 8, color: CkColors.neutral500), maxLines: 2),
            ),
          ],

          const SizedBox(height: 16),

          // ── Connek Footer ──────────────────────────────────────
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            color: CkBnk.bnk2,
            child: Row(
              children: [
                Image.asset('assets/images/conneck_logo_white.png', height: 12, errorBuilder: (_, __, ___) =>
                  Text('connek', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w700, color: CkColors.white54))),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Powered by Connek · connek.app · All rights reserved © ${DateTime.now().year}',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 6, color: CkColors.white38),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PreviewTotalRow extends StatelessWidget {
  final String label;
  final String value;
  const _PreviewTotalRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 9, color: CkColors.neutral600)),
          Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w600, color: CkColors.neutral800)),
        ],
      ),
    );
  }
}

class _TotalRow extends StatelessWidget {
  final String label;
  final String value;
  final bool isDark;
  final bool isSecondary;
  final Color? valueColor;
  const _TotalRow({required this.label, required this.value, required this.isDark, this.isSecondary = false, this.valueColor});

  @override
  Widget build(BuildContext context) {
    final clr = isDark ? (isSecondary ? CkColors.white54 : CkColors.neutral0) : (isSecondary ? CkColors.neutral500! : CkColors.neutral800);
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: isSecondary ? 13 : 14, fontWeight: isSecondary ? FontWeight.w500 : FontWeight.w600, color: clr)),
        Text(value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: isSecondary ? 13 : 15, fontWeight: FontWeight.w700, color: valueColor ?? clr)),
      ],
    );
  }
}
