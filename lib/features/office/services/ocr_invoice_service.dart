import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/config/api_config.dart';

/// Structured data extracted from an invoice via OCR.
class OcrInvoiceData {
  final String? supplier;
  final String? invoiceNumber;
  final DateTime? invoiceDate;
  final String currency;
  final List<OcrInvoiceItem> items;
  final double? subtotal;
  final double? total;

  const OcrInvoiceData({
    this.supplier,
    this.invoiceNumber,
    this.invoiceDate,
    this.currency = 'USD',
    this.items = const [],
    this.subtotal,
    this.total,
  });

  factory OcrInvoiceData.fromJson(Map<String, dynamic> json) {
    final itemsRaw = json['items'];
    final items = (itemsRaw is List)
        ? itemsRaw
            .map((i) => OcrInvoiceItem.fromJson(i as Map<String, dynamic>))
            .toList()
        : const <OcrInvoiceItem>[];

    return OcrInvoiceData(
      supplier: json['supplier'] as String?,
      invoiceNumber: json['invoice_number'] as String?,
      invoiceDate: json['invoice_date'] != null
          ? DateTime.tryParse(json['invoice_date'] as String)
          : null,
      currency: (json['currency'] as String?) ?? 'USD',
      items: items,
      subtotal: json['subtotal'] != null
          ? (json['subtotal'] as num).toDouble()
          : null,
      total: json['total'] != null ? (json['total'] as num).toDouble() : null,
    );
  }

  bool get hasUsefulData =>
      supplier != null ||
      invoiceNumber != null ||
      invoiceDate != null ||
      items.isNotEmpty;
}

/// A single line item extracted from an invoice.
class OcrInvoiceItem {
  final String name;
  final double quantity;
  final String? unit;
  final double? unitPrice;
  final double? totalPrice;

  const OcrInvoiceItem({
    required this.name,
    this.quantity = 1,
    this.unit,
    this.unitPrice,
    this.totalPrice,
  });

  factory OcrInvoiceItem.fromJson(Map<String, dynamic> json) {
    return OcrInvoiceItem(
      name: (json['name'] as String?) ?? '',
      quantity: json['quantity'] != null
          ? (json['quantity'] as num).toDouble()
          : 1,
      unit: json['unit'] as String?,
      unitPrice: json['unit_price'] != null
          ? (json['unit_price'] as num).toDouble()
          : null,
      totalPrice: json['total_price'] != null
          ? (json['total_price'] as num).toDouble()
          : null,
    );
  }
}

/// Service that uploads an invoice file and calls the backend OCR endpoint.
/// The backend at [ApiConfig.baseUrl]/api/ocr/invoice processes the file
/// (e.g. using Claude vision) and returns structured JSON data.
class OcrInvoiceService {
  /// Uploads [bytes] to Supabase storage under [businessId], then calls the
  /// backend OCR endpoint. Returns [OcrInvoiceData] on success, null on error.
  static Future<OcrInvoiceData?> readFromBytes({
    required Uint8List bytes,
    required String ext,
    required int businessId,
  }) async {
    try {
      // 1. Upload file to Supabase for the backend to access
      final safeExt = ext.isEmpty ? 'pdf' : ext.toLowerCase();
      final fileName =
          'ocr_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
      final storagePath = 'ops_invoices/$businessId/ocr/$fileName';

      final supabase = Supabase.instance.client;
      await supabase.storage.from('business').uploadBinary(
            storagePath,
            bytes,
            fileOptions: const FileOptions(upsert: true),
          );

      final publicUrl =
          supabase.storage.from('business').getPublicUrl(storagePath);

      // 2. Call the backend OCR endpoint with the public URL
      final response = await http
          .post(
            Uri.parse('${ApiConfig.baseUrl}/api/ocr/invoice'),
            headers: {
              'Content-Type': 'application/json',
              'Accept': 'application/json',
            },
            body: json.encode({
              'file_url': publicUrl,
              'business_id': businessId,
            }),
          )
          .timeout(const Duration(seconds: 60));

      if (response.statusCode == 200) {
        final data = json.decode(response.body) as Map<String, dynamic>;
        if (data['success'] == true && data['data'] != null) {
          return OcrInvoiceData.fromJson(
              data['data'] as Map<String, dynamic>);
        }
        debugPrint('OCR backend error: ${data['error']}');
      } else {
        debugPrint('OCR HTTP ${response.statusCode}: ${response.body}');
      }
      return null;
    } catch (e) {
      debugPrint('OcrInvoiceService error: $e');
      return null;
    }
  }
}
