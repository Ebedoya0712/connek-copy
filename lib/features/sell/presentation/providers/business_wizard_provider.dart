import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class BusinessWizardState {
  final String? categoryId;
  final String? name;
  final String? tagline;
  final String? description;
  final Uint8List? logoBytes;
  final String? logoName;
  final String? address;
  final String? phone;
  final String? email;
  final String? entityType;
  final String? taxId;
  final String? bankAccount;
  final String? routingNumber;
  final String? initialServiceName;
  final double? initialServicePrice;
  final int? initialServiceDuration;
  final String? postalCode;
  final String? city;
  final String? state;
  final String? country;
  final int currentStep;
  final bool isLoading;

  BusinessWizardState({
    this.categoryId,
    this.name,
    this.tagline,
    this.description,
    this.logoBytes,
    this.logoName,
    this.address,
    this.phone,
    this.email,
    this.entityType,
    this.taxId,
    this.bankAccount,
    this.routingNumber,
    this.initialServiceName,
    this.initialServicePrice,
    this.initialServiceDuration,
    this.postalCode,
    this.city,
    this.state,
    this.country,
    this.currentStep = 1,
    this.isLoading = false,
  });

  BusinessWizardState copyWith({
    String? categoryId, String? name, String? tagline, String? description,
    Uint8List? logoBytes, String? logoName, String? address, String? phone,
    String? email, String? entityType, String? taxId, String? bankAccount,
    String? routingNumber, String? initialServiceName, double? initialServicePrice,
    int? initialServiceDuration, String? postalCode, String? city,
    String? state, String? country, int? currentStep, bool? isLoading,
  }) {
    return BusinessWizardState(
      categoryId: categoryId ?? this.categoryId,
      name: name ?? this.name,
      tagline: tagline ?? this.tagline,
      description: description ?? this.description,
      logoBytes: logoBytes ?? this.logoBytes,
      logoName: logoName ?? this.logoName,
      address: address ?? this.address,
      phone: phone ?? this.phone,
      email: email ?? this.email,
      entityType: entityType ?? this.entityType,
      taxId: taxId ?? this.taxId,
      bankAccount: bankAccount ?? this.bankAccount,
      routingNumber: routingNumber ?? this.routingNumber,
      initialServiceName: initialServiceName ?? this.initialServiceName,
      initialServicePrice: initialServicePrice ?? this.initialServicePrice,
      initialServiceDuration: initialServiceDuration ?? this.initialServiceDuration,
      postalCode: postalCode ?? this.postalCode,
      city: city ?? this.city,
      state: state ?? this.state,
      country: country ?? this.country,
      currentStep: currentStep ?? this.currentStep,
      isLoading: isLoading ?? this.isLoading,
    );
  }

  Map<String, dynamic> toJson() => {
    'categoryId': categoryId, 'name': name, 'tagline': tagline,
    'description': description, 'address': address, 'phone': phone,
    'email': email, 'entityType': entityType, 'taxId': taxId,
    'bankAccount': bankAccount, 'routingNumber': routingNumber,
    'initialServiceName': initialServiceName,
    'initialServicePrice': initialServicePrice,
    'initialServiceDuration': initialServiceDuration,
    'postalCode': postalCode, 'city': city, 'state': state,
    'country': country, 'currentStep': currentStep,
  };

  factory BusinessWizardState.fromJson(Map<String, dynamic> j) => BusinessWizardState(
    categoryId: j['categoryId'], name: j['name'], tagline: j['tagline'],
    description: j['description'], address: j['address'], phone: j['phone'],
    email: j['email'], entityType: j['entityType'], taxId: j['taxId'],
    bankAccount: j['bankAccount'], routingNumber: j['routingNumber'],
    initialServiceName: j['initialServiceName'],
    initialServicePrice: (j['initialServicePrice'] as num?)?.toDouble(),
    initialServiceDuration: (j['initialServiceDuration'] as num?)?.toInt(),
    postalCode: j['postalCode'], city: j['city'], state: j['state'],
    country: j['country'], currentStep: (j['currentStep'] as num?)?.toInt() ?? 1,
  );
}

class BusinessWizardNotifier extends StateNotifier<BusinessWizardState> {
  static const _key = 'business_wizard_draft';

  BusinessWizardNotifier() : super(BusinessWizardState()) {
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key);
      if (raw != null && raw.isNotEmpty) {
        state = BusinessWizardState.fromJson(jsonDecode(raw));
      }
    } catch (_) {}
  }

  Future<void> _save() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_key, jsonEncode(state.toJson()));
    } catch (_) {}
  }

  void updateStep(int step) { state = state.copyWith(currentStep: step); _save(); }
  void nextStep() { if (state.currentStep < 7) state = state.copyWith(currentStep: state.currentStep + 1); _save(); }
  void previousStep() { if (state.currentStep > 1) state = state.copyWith(currentStep: state.currentStep - 1); _save(); }

  void updateData({
    String? categoryId, String? name, String? tagline, String? description,
    Uint8List? logoBytes, String? logoName, String? address, String? phone,
    String? email, String? entityType, String? taxId, String? bankAccount,
    String? routingNumber, String? initialServiceName, double? initialServicePrice,
    int? initialServiceDuration, String? postalCode, String? city,
    String? geographicState, String? country,
  }) {
    state = state.copyWith(
      categoryId: categoryId, name: name, tagline: tagline,
      description: description, logoBytes: logoBytes, logoName: logoName,
      address: address, phone: phone, email: email, entityType: entityType,
      taxId: taxId, bankAccount: bankAccount, routingNumber: routingNumber,
      initialServiceName: initialServiceName, initialServicePrice: initialServicePrice,
      initialServiceDuration: initialServiceDuration, postalCode: postalCode,
      city: city, state: geographicState, country: country,
    );
    _save();
  }

  void setLoading(bool loading) { state = state.copyWith(isLoading: loading); }

  void reset() {
    state = BusinessWizardState();
    SharedPreferences.getInstance().then((p) => p.remove(_key));
  }
}

final businessWizardProvider =
    StateNotifierProvider<BusinessWizardNotifier, BusinessWizardState>((ref) {
      return BusinessWizardNotifier();
    });
