class BookingResourceUsageModel {
  final int id;
  final DateTime createdAt;
  final int bookingId;
  final int businessId;
  final int resourceId;
  final double quantity;
  final String? unit;
  final bool billable;
  final int? unitCostCents;
  final int? unitPriceCents;
  final String? notes;
  final Map<String, dynamic>? metadata;

  // Joined resource (optional)
  final Map<String, dynamic>? resource;

  const BookingResourceUsageModel({
    required this.id,
    required this.createdAt,
    required this.bookingId,
    required this.businessId,
    required this.resourceId,
    required this.quantity,
    required this.billable,
    this.unit,
    this.unitCostCents,
    this.unitPriceCents,
    this.notes,
    this.metadata,
    this.resource,
  });

  String get resourceName {
    final name = resource?['name']?.toString();
    if (name != null && name.trim().isNotEmpty) return name;
    return 'Recurso #$resourceId';
  }

  factory BookingResourceUsageModel.fromJson(Map<String, dynamic> json) {
    final created = DateTime.tryParse(json['created_at']?.toString() ?? '');

    return BookingResourceUsageModel(
      id: (json['id'] is int)
          ? json['id'] as int
          : int.tryParse(json['id']?.toString() ?? '') ?? 0,
      createdAt: created ?? DateTime.now(),
      bookingId: (json['booking_id'] is int)
          ? json['booking_id'] as int
          : int.tryParse(json['booking_id']?.toString() ?? '') ?? 0,
      businessId: (json['business_id'] is int)
          ? json['business_id'] as int
          : int.tryParse(json['business_id']?.toString() ?? '') ?? 0,
      resourceId: (json['resource_id'] is int)
          ? json['resource_id'] as int
          : int.tryParse(json['resource_id']?.toString() ?? '') ?? 0,
      quantity: (json['quantity'] is num)
          ? (json['quantity'] as num).toDouble()
          : double.tryParse(json['quantity']?.toString() ?? '') ?? 0,
      unit: json['unit']?.toString(),
      billable: (json['billable'] == true),
      unitCostCents: (json['unit_cost_cents'] is int)
          ? json['unit_cost_cents'] as int
          : int.tryParse(json['unit_cost_cents']?.toString() ?? ''),
      unitPriceCents: (json['unit_price_cents'] is int)
          ? json['unit_price_cents'] as int
          : int.tryParse(json['unit_price_cents']?.toString() ?? ''),
      notes: json['notes']?.toString(),
      metadata: (json['metadata'] is Map<String, dynamic>)
          ? json['metadata'] as Map<String, dynamic>
          : null,
      resource: (json['resource'] is Map<String, dynamic>)
          ? json['resource'] as Map<String, dynamic>
          : null,
    );
  }
}
