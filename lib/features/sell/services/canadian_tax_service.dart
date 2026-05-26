/// Canadian tax rates by province/territory (2024-2025)
///
/// TPS = Taxe sur les produits et services (GST federal)
/// TVQ = Taxe de vente du Québec (QST provincial)
/// HST = Harmonized Sales Tax (combined federal+provincial)
/// PST = Provincial Sales Tax

class TaxRate {
  final String provinceCode;
  final String provinceName;
  final String provinceNameFr;
  final double gstRate;       // Federal GST/TPS (%)
  final double pstRate;       // Provincial PST/TVQ (%) — 0 if HST
  final double hstRate;       // HST (%) — 0 if separate GST+PST
  final String taxLabel1;     // e.g. 'TPS', 'GST', 'HST'
  final String taxLabel2;     // e.g. 'TVQ', 'PST', '' (empty if HST)

  const TaxRate({
    required this.provinceCode,
    required this.provinceName,
    required this.provinceNameFr,
    required this.gstRate,
    this.pstRate = 0,
    this.hstRate = 0,
    this.taxLabel1 = 'GST',
    this.taxLabel2 = '',
  });

  bool get isHst => hstRate > 0;
  bool get hasPst => pstRate > 0;
  double get totalRate => isHst ? hstRate : gstRate + pstRate;

  /// Calculate taxes on a subtotal (in cents)
  TaxBreakdown calculate(int subtotalCents) {
    if (isHst) {
      final hst = (subtotalCents * hstRate / 100).round();
      return TaxBreakdown(
        subtotalCents: subtotalCents,
        tax1Label: taxLabel1,
        tax1Rate: hstRate,
        tax1Cents: hst,
        tax2Label: null,
        tax2Rate: 0,
        tax2Cents: 0,
        totalCents: subtotalCents + hst,
      );
    }

    final gst = (subtotalCents * gstRate / 100).round();
    final pst = hasPst ? (subtotalCents * pstRate / 100).round() : 0;

    return TaxBreakdown(
      subtotalCents: subtotalCents,
      tax1Label: taxLabel1,
      tax1Rate: gstRate,
      tax1Cents: gst,
      tax2Label: hasPst ? taxLabel2 : null,
      tax2Rate: pstRate,
      tax2Cents: pst,
      totalCents: subtotalCents + gst + pst,
    );
  }
}

class TaxBreakdown {
  final int subtotalCents;
  final String tax1Label;
  final double tax1Rate;
  final int tax1Cents;
  final String? tax2Label;
  final double tax2Rate;
  final int tax2Cents;
  final int totalCents;

  const TaxBreakdown({
    required this.subtotalCents,
    required this.tax1Label,
    required this.tax1Rate,
    required this.tax1Cents,
    this.tax2Label,
    this.tax2Rate = 0,
    this.tax2Cents = 0,
    required this.totalCents,
  });

  int get totalTaxCents => tax1Cents + tax2Cents;

  String formatCents(int cents) => '\$${(cents / 100).toStringAsFixed(2)}';

  Map<String, dynamic> toJson() => {
    'subtotal_cents': subtotalCents,
    'tax1_label': tax1Label,
    'tax1_rate': tax1Rate,
    'tax1_cents': tax1Cents,
    'tax2_label': tax2Label,
    'tax2_rate': tax2Rate,
    'tax2_cents': tax2Cents,
    'total_cents': totalCents,
  };
}

class CanadianTaxService {
  static const List<TaxRate> provinces = [
    // Quebec — TPS + TVQ
    TaxRate(
      provinceCode: 'QC',
      provinceName: 'Quebec',
      provinceNameFr: 'Québec',
      gstRate: 5.0,
      pstRate: 9.975,
      taxLabel1: 'TPS',
      taxLabel2: 'TVQ',
    ),
    // Ontario — HST
    TaxRate(
      provinceCode: 'ON',
      provinceName: 'Ontario',
      provinceNameFr: 'Ontario',
      gstRate: 5.0,
      hstRate: 13.0,
      taxLabel1: 'HST',
    ),
    // British Columbia — GST + PST
    TaxRate(
      provinceCode: 'BC',
      provinceName: 'British Columbia',
      provinceNameFr: 'Colombie-Britannique',
      gstRate: 5.0,
      pstRate: 7.0,
      taxLabel1: 'GST',
      taxLabel2: 'PST',
    ),
    // Alberta — GST only
    TaxRate(
      provinceCode: 'AB',
      provinceName: 'Alberta',
      provinceNameFr: 'Alberta',
      gstRate: 5.0,
      taxLabel1: 'GST',
    ),
    // Saskatchewan — GST + PST
    TaxRate(
      provinceCode: 'SK',
      provinceName: 'Saskatchewan',
      provinceNameFr: 'Saskatchewan',
      gstRate: 5.0,
      pstRate: 6.0,
      taxLabel1: 'GST',
      taxLabel2: 'PST',
    ),
    // Manitoba — GST + PST
    TaxRate(
      provinceCode: 'MB',
      provinceName: 'Manitoba',
      provinceNameFr: 'Manitoba',
      gstRate: 5.0,
      pstRate: 7.0,
      taxLabel1: 'GST',
      taxLabel2: 'PST',
    ),
    // New Brunswick — HST
    TaxRate(
      provinceCode: 'NB',
      provinceName: 'New Brunswick',
      provinceNameFr: 'Nouveau-Brunswick',
      gstRate: 5.0,
      hstRate: 15.0,
      taxLabel1: 'HST',
    ),
    // Nova Scotia — HST
    TaxRate(
      provinceCode: 'NS',
      provinceName: 'Nova Scotia',
      provinceNameFr: 'Nouvelle-Écosse',
      gstRate: 5.0,
      hstRate: 15.0,
      taxLabel1: 'HST',
    ),
    // Prince Edward Island — HST
    TaxRate(
      provinceCode: 'PE',
      provinceName: 'Prince Edward Island',
      provinceNameFr: 'Île-du-Prince-Édouard',
      gstRate: 5.0,
      hstRate: 15.0,
      taxLabel1: 'HST',
    ),
    // Newfoundland and Labrador — HST
    TaxRate(
      provinceCode: 'NL',
      provinceName: 'Newfoundland and Labrador',
      provinceNameFr: 'Terre-Neuve-et-Labrador',
      gstRate: 5.0,
      hstRate: 15.0,
      taxLabel1: 'HST',
    ),
    // Northwest Territories — GST only
    TaxRate(
      provinceCode: 'NT',
      provinceName: 'Northwest Territories',
      provinceNameFr: 'Territoires du Nord-Ouest',
      gstRate: 5.0,
      taxLabel1: 'GST',
    ),
    // Nunavut — GST only
    TaxRate(
      provinceCode: 'NU',
      provinceName: 'Nunavut',
      provinceNameFr: 'Nunavut',
      gstRate: 5.0,
      taxLabel1: 'GST',
    ),
    // Yukon — GST only
    TaxRate(
      provinceCode: 'YT',
      provinceName: 'Yukon',
      provinceNameFr: 'Yukon',
      gstRate: 5.0,
      taxLabel1: 'GST',
    ),
  ];

  static TaxRate getByCode(String code) {
    return provinces.firstWhere(
      (p) => p.provinceCode == code.toUpperCase(),
      orElse: () => provinces.first, // Default to Quebec
    );
  }

  static TaxRate get quebec => getByCode('QC');
}
