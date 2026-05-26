import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math';

enum NCFType {
  creditoFiscal, // B01
  consumo,       // B02
  notasDebito,   // B03
  notasCredito,  // B04
}

class FiscalService {
  final Random _random = Random();

  /// Simulates requesting an NCF sequence from DGII
  String generateNCF(NCFType type, int sequence) {
    String prefix;
    switch (type) {
      case NCFType.creditoFiscal: prefix = 'B01'; break;
      case NCFType.consumo: prefix = 'B02'; break;
      case NCFType.notasDebito: prefix = 'B03'; break;
      case NCFType.notasCredito: prefix = 'B04'; break;
    }
    
    // Format: Prefix + 8 digits (e.g., B0100000001)
    return '$prefix${sequence.toString().padLeft(8, '0')}';
  }

  /// Validates an RNC (Registro Nacional de Contribuyente) - Mock logic
  bool validateRNC(String rnc) {
    // Dominican RNC is usually 9 or 11 digits
    return rnc.length == 9 || rnc.length == 11;
  }
}

final fiscalServiceProvider = Provider((ref) => FiscalService());
