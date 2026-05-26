import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:go_router/go_router.dart';
import 'package:geolocator/geolocator.dart';
import 'package:http/http.dart' as http;
import '../presentation/providers/business_wizard_provider.dart';
import 'widgets/wizard_shell.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class CreateBusinessStep3 extends ConsumerStatefulWidget {
  const CreateBusinessStep3({super.key});
  @override
  ConsumerState<CreateBusinessStep3> createState() => _S();
}

class _S extends ConsumerState<CreateBusinessStep3> {
  late final TextEditingController _address, _apt, _city, _state, _zip, _email, _phone;
  String _country = 'CA';
  bool _loadingGps = false;

  static const _countries = [
    ('CA', '🇨🇦 Canada'), ('US', '🇺🇸 United States'), ('MX', '🇲🇽 México'),
    ('VE', '🇻🇪 Venezuela'), ('CO', '🇨🇴 Colombia'), ('DO', '🇩🇴 Rep. Dominicana'),
    ('ES', '🇪🇸 España'), ('FR', '🇫🇷 Francia'), ('BR', '🇧🇷 Brasil'),
    ('AR', '🇦🇷 Argentina'), ('CL', '🇨🇱 Chile'), ('PE', '🇵🇪 Perú'),
    ('EC', '🇪🇨 Ecuador'), ('GB', '🇬🇧 United Kingdom'),
  ];

  @override
  void initState() {
    super.initState();
    final s = ref.read(businessWizardProvider);
    _address = TextEditingController(text: s.address ?? '');
    _apt = TextEditingController();
    _city = TextEditingController(text: s.city ?? '');
    _state = TextEditingController(text: s.state ?? '');
    _zip = TextEditingController(text: s.postalCode ?? '');
    _email = TextEditingController(text: s.email ?? '');
    _phone = TextEditingController(text: s.phone ?? '');
    _country = s.country ?? 'CA';

    // Auto-detect location on first visit if fields are empty
    if (_city.text.isEmpty && _state.text.isEmpty) {
      _detectLocation();
    }
  }

  @override
  void dispose() {
    for (final c in [_address, _apt, _city, _state, _zip, _email, _phone]) c.dispose();
    super.dispose();
  }

  Future<void> _detectLocation() async {
    setState(() => _loadingGps = true);
    try {
      double? lat, lon;

      // Try GPS first
      try {
        LocationPermission perm = await Geolocator.checkPermission();
        if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
        if (perm != LocationPermission.denied && perm != LocationPermission.deniedForever) {
          final pos = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.low).timeout(const Duration(seconds: 6));
          lat = pos.latitude;
          lon = pos.longitude;
        }
      } catch (_) {}

      // Fallback: IP-based geolocation (works everywhere)
      if (lat == null) {
        try {
          final ipResp = await http.get(Uri.parse('https://ipapi.co/json/')).timeout(const Duration(seconds: 5));
          if (ipResp.statusCode == 200) {
            final ipData = jsonDecode(ipResp.body);
            lat = double.tryParse(ipData['latitude']?.toString() ?? '');
            lon = double.tryParse(ipData['longitude']?.toString() ?? '');
            // IP API already has address data — use it directly
            if (mounted) {
              setState(() {
                if (_city.text.isEmpty) _city.text = ipData['city']?.toString() ?? '';
                if (_state.text.isEmpty) _state.text = ipData['region']?.toString() ?? '';
                if (_zip.text.isEmpty) _zip.text = ipData['postal']?.toString() ?? '';
                final isoCode = (ipData['country_code']?.toString() ?? 'CA').toUpperCase();
                if (_countries.any((c) => c.$1 == isoCode)) _country = isoCode;
              });
            }
            // If we got city/state from IP, skip Nominatim
            if (_city.text.isNotEmpty) {
              if (mounted) setState(() => _loadingGps = false);
              return;
            }
          }
        } catch (_) {}
      }

      // Reverse geocode for full address via Nominatim
      if (lat != null && lon != null) {
        final url = 'https://nominatim.openstreetmap.org/reverse?lat=$lat&lon=$lon&format=json&addressdetails=1';
        final resp = await http.get(Uri.parse(url), headers: {'User-Agent': 'Connek-App'}).timeout(const Duration(seconds: 6));
        if (resp.statusCode == 200 && mounted) {
          final data = jsonDecode(resp.body);
          final addr = data['address'] as Map<String, dynamic>? ?? {};
          setState(() {
            if (_city.text.isEmpty) _city.text = addr['city'] ?? addr['town'] ?? addr['village'] ?? '';
            if (_state.text.isEmpty) _state.text = addr['state'] ?? addr['province'] ?? '';
            if (_zip.text.isEmpty) _zip.text = addr['postcode'] ?? '';
            if (_address.text.isEmpty) {
              final parts = [addr['house_number'], addr['road']].where((s) => s != null && s.toString().isNotEmpty);
              _address.text = parts.join(' ');
            }
            if (_apt.text.isEmpty && addr['building'] != null) _apt.text = addr['building'].toString();
            final isoCode = (addr['country_code'] ?? 'ca').toString().toUpperCase();
            if (_countries.any((c) => c.$1 == isoCode)) _country = isoCode;
          });
        }
      }
    } catch (e) {
      debugPrint('Location detection error: $e');
    }
    if (mounted) setState(() => _loadingGps = false);
  }

  void _save() {
    final fullAddress = _apt.text.trim().isNotEmpty
        ? '${_address.text.trim()}, ${_apt.text.trim()}'
        : _address.text.trim();
    ref.read(businessWizardProvider.notifier).updateData(
      address: fullAddress,
      city: _city.text.trim(),
      geographicState: _state.text.trim(),
      postalCode: _zip.text.trim(),
      country: _country,
      email: _email.text.trim(),
      phone: _phone.text.trim(),
    );
  }

  bool get _isValid =>
      _address.text.trim().isNotEmpty &&
      _city.text.trim().isNotEmpty &&
      _state.text.trim().isNotEmpty &&
      _zip.text.trim().length >= 3 &&
      _email.text.contains('@') &&
      _phone.text.trim().length >= 8;

  @override
  Widget build(BuildContext context) {
    return WizardShell(
      step: 3,
      title: 'Tu ubicación y contacto',
      subtitle: 'Ingresa tu dirección y datos de contacto.',
      canContinue: _isValid,
      onNext: () { _save(); ref.read(businessWizardProvider.notifier).nextStep(); context.push('/business/create/step4'); },
      onBack: () { _save(); ref.read(businessWizardProvider.notifier).previousStep(); context.pop(); },
      child: Column(
        children: [
          // ── Address section ──
          _Section(
            title: 'Dirección',
            subtitle: 'Dirección postal de tu negocio',
            trailing: _loadingGps
                ? const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.primary500))
                : GestureDetector(
                    onTap: _detectLocation,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      const Icon(Icons.gps_fixed, size: 14, color: CkColors.primary500),
                      const SizedBox(width: 4),
                      Text('Detectar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: CkColors.primary500)),
                    ]),
                  ),
            children: [
              WizardInput(label: 'Dirección *', hint: '123 Main St', controller: _address, onChanged: (_) => setState(() {})),
              const SizedBox(height: 14),
              WizardInput(label: 'Apt, suite, unidad, edificio', hint: 'Apt 4B', controller: _apt),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: WizardInput(label: 'Ciudad *', hint: 'Montreal', controller: _city, onChanged: (_) => setState(() {}))),
                const SizedBox(width: 10),
                Expanded(child: WizardInput(label: 'Provincia / Estado *', hint: 'Quebec', controller: _state, onChanged: (_) => setState(() {}))),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(child: WizardInput(label: 'Código Postal *', hint: 'H2X 1Y4', controller: _zip, maxLength: 10, onChanged: (_) => setState(() {}))),
                const SizedBox(width: 10),
                Expanded(child: _CountryPicker(value: _country, onChanged: (v) => setState(() => _country = v))),
              ]),
            ],
          ),
          const SizedBox(height: 20),

          // ── Contact section ──
          _Section(title: 'Contacto', subtitle: 'Cómo te contactarán tus clientes', children: [
            WizardInput(label: 'Email *', hint: 'negocio@ejemplo.com', controller: _email, keyboard: TextInputType.emailAddress, onChanged: (_) => setState(() {})),
            const SizedBox(height: 14),
            WizardInput(label: 'Teléfono * (mín. 8 dígitos)', hint: '+1 514 000 0000', controller: _phone, keyboard: TextInputType.phone, onChanged: (_) => setState(() {})),
          ]),
        ],
      ),
    );
  }
}

class _Section extends StatelessWidget {
  final String title, subtitle;
  final List<Widget> children;
  final Widget? trailing;
  const _Section({required this.title, required this.subtitle, required this.children, this.trailing});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: CkColors.neutral1000,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: CkColors.neutral900),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(children: [
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600, color: CkColors.neutral0)),
              Text(subtitle, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, color: CkColors.neutral600)),
            ])),
            if (trailing != null) trailing!,
          ]),
          const SizedBox(height: 14),
          const Divider(color: CkColors.neutral900, height: 1),
          const SizedBox(height: 14),
          ...children,
        ],
      ),
    );
  }
}

class _CountryPicker extends StatelessWidget {
  final String value;
  final ValueChanged<String> onChanged;
  const _CountryPicker({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('PAÍS *', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, fontWeight: FontWeight.w800, color: CkColors.neutral600, letterSpacing: 1.5)),
        const SizedBox(height: 6),
        GestureDetector(
          onTap: () => _showPicker(context),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
            decoration: BoxDecoration(
              color: CkBnk.bnk1,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: CkColors.neutral900, width: 2),
            ),
            child: Row(children: [
              Expanded(child: Text(
                _S._countries.firstWhere((c) => c.$1 == value, orElse: () => ('CA', '🇨🇦 Canada')).$2,
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral0, fontSize: 14),
              )),
              Icon(Icons.keyboard_arrow_down, color: CkColors.neutral600, size: 18),
            ]),
          ),
        ),
      ],
    );
  }

  void _showPicker(BuildContext context) {
    showModalBottomSheet(
      context: context,
      backgroundColor: CkBnk.bnk1,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (_) => ListView(
        shrinkWrap: true,
        children: _S._countries.map((c) => ListTile(
          title: Text(c.$2, style: const TextStyle(color: CkColors.neutral0)),
          trailing: value == c.$1 ? const Icon(Icons.check, color: CkColors.primary500, size: 18) : null,
          onTap: () { onChanged(c.$1); Navigator.pop(context); },
        )).toList(),
      ),
    );
  }
}
