import 'package:flutter/material.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

enum BookingStatus {
  pending,
  confirmed,
  inProgress,
  completed,
  cancelled,
  paid,
  noShow;

  /// Translation key for this status (use with `t[translationKey]`).
  String get translationKey => switch (this) {
    BookingStatus.pending => 'booking_status_pending',
    BookingStatus.confirmed => 'booking_status_confirmed',
    BookingStatus.inProgress => 'step_in_progress',
    BookingStatus.completed => 'booking_status_completed',
    BookingStatus.cancelled => 'booking_status_cancelled',
    BookingStatus.paid => 'booking_status_paid',
    BookingStatus.noShow => 'status_no_show',
  };

  /// Fallback label (English) when translations are unavailable.
  String get label => switch (this) {
    BookingStatus.pending => 'Pending',
    BookingStatus.confirmed => 'Confirmed',
    BookingStatus.inProgress => 'In Progress',
    BookingStatus.completed => 'Completed',
    BookingStatus.cancelled => 'Cancelled',
    BookingStatus.paid => 'Paid',
    BookingStatus.noShow => 'No Show',
  };

  Color get color => switch (this) {
    BookingStatus.pending => CkColors.warning500,
    BookingStatus.confirmed => CkColors.warning500,
    BookingStatus.paid => CkColors.success600,
    BookingStatus.inProgress => CkColors.info500,
    BookingStatus.completed => CkColors.primary500,
    BookingStatus.cancelled => CkColors.error500,
    BookingStatus.noShow => CkColors.neutral400,
  };
}

class BookingQuote {
  final int amountCents;
  final String? description;

  const BookingQuote({required this.amountCents, this.description});

  double get amount => amountCents / 100;
  String get formattedPrice => "\$${amount.toStringAsFixed(2)}";
}

class BookingModel {
  final String id;
  final String title;
  final String type; // 'Cita', 'Llamada'
  final BookingStatus status;
  final DateTime date;
  final String timeRange; // e.g. "10:00 • 30 min"
  final String? location;
  final double price;
  final BookingQuote? quote;

  // Participants
  final BookingParticipant client;
  final BookingParticipant agent;
  final List<BookingParticipant> team; // For team assignments

  // Extra
  final String serviceName;
  final String serviceImage;

  // Monitoring
  final double progress; // 0.0 to 1.0
  final int qualityScore; // 0 to 5, or similar
  final List<BookingLog> logs;

  // Custom Form Answers
  final Map<String, dynamic>? customFormAnswers;

  // Duration
  final int durationMinutes;

  // Payment
  final String? paymentStatus; // 'pending', 'charged', 'refunded'
  final String? paymentIntentId;
  final int amountCents;

  // Service
  final int? serviceId;

  const BookingModel({
    required this.id,
    required this.title,
    required this.type,
    required this.status,
    required this.date,
    required this.timeRange,
    this.location,
    required this.price,
    this.quote,
    required this.client,
    required this.agent,
    this.team = const [],
    required this.serviceName,
    required this.serviceImage,
    this.progress = 0.0,
    this.qualityScore = 0,
    this.logs = const [],
    this.customFormAnswers,
    this.durationMinutes = 0,
    this.paymentStatus,
    this.paymentIntentId,
    this.amountCents = 0,
    this.serviceId,
  });
}

class BookingLog {
  final DateTime timestamp;
  final String message;
  final String stage; // e.g. "Started", "Arrived"

  const BookingLog({
    required this.timestamp,
    required this.message,
    required this.stage,
  });
}

class BookingParticipant {
  final String id;
  final String name;
  final String role;
  final String image;
  final String? phone;
  final int? ownerClientId; // Needed for Chat
  final int? businessId; // Needed for Chat

  const BookingParticipant({
    required this.id,
    required this.name,
    required this.role,
    required this.image,
    this.phone,
    this.ownerClientId,
    this.businessId,
  });
}
