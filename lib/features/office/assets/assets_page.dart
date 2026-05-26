import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';

import 'package:connek_frontend/core/network/api_client.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/app_dialog.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/texts.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/empty_space.dart';
import 'package:connek_frontend/core/ui/componentes/widgets/map_ui.dart';
import 'package:connek_frontend/features/office/providers/office_assets_provider.dart';
import 'package:connek_frontend/features/office/providers/office_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

const _blue = CkColors.info500;
const _green = CkColors.success500;
const _indigo = CkColors.primary500;
const _red = CkColors.error500;

// ═══════════════════════════════════════════════════════════════════════════════

class AssetsPage extends ConsumerWidget {
  const AssetsPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final cardBg = isDark ? CkBnk.bnk1 : CkColors.neutral0;
    final border = isDark
        ? CkColors.neutral0.withValues(alpha: 0.07)
        : CkColors.neutral1000.withValues(alpha: 0.06);
    final divider = isDark
        ? CkColors.neutral0.withValues(alpha: 0.05)
        : CkColors.neutral1000.withValues(alpha: 0.05);
    final labelClr = isDark ? CkColors.neutral0 : CkColors.neutral1000;
    final mutedClr = isDark
        ? CkColors.neutral0.withValues(alpha: 0.42)
        : CkColors.neutral1000.withValues(alpha: 0.42);

    final assetsAsync = ref.watch(officeAssetsProvider);

    final rows = <_AssetRow>[];

    assetsAsync.whenData((assets) {
      // Addresses
      for (final a in assets['address'] ?? []) {
        final line1 = (a['line_1'] ?? '').toString();
        final line2 = (a['line_2'] ?? '').toString();
        final city = (a['city'] ?? '').toString();
        final state = (a['state'] ?? '').toString();
        final postal = (a['postal_code'] ?? '').toString();
        final country = (a['country'] ?? '').toString();
        final label = (a['name'] ?? '').toString();

        final parts = <String>[
          if (line1.isNotEmpty) line1,
          if (line2.isNotEmpty) line2,
          if (city.isNotEmpty || state.isNotEmpty)
            [city, state].where((s) => s.isNotEmpty).join(', '),
          if (postal.isNotEmpty) postal,
        ];
        final display = parts.isNotEmpty ? parts.join(', ') : 'No address';
        final isMain = a['main'] == true;
        final addrId = (a['id'] as num?)?.toInt();
        final typeLabel = label.isNotEmpty ? label : (isMain ? 'Main' : 'Address');

        rows.add(_AssetRow(
          icon: HugeIcons.strokeRoundedLocation01,
          iconColor: isMain ? _green : _blue,
          value: display,
          type: typeLabel,
          copyValue: '$display, $country',
          assetType: 'address',
          assetId: addrId,
          assetData: a,
        ));
      }

      // Phones
      for (final p in assets['phone'] ?? []) {
        final countryCode = (p['country_code'] ?? '').toString();
        final number = (p['number'] ?? '').toString();
        final label = (p['name'] ?? '').toString();
        final isMain = p['main'] == true;
        final phoneId = (p['id'] as num?)?.toInt();
        // Display: "+1 5145551234" → "+1 514 555 1234" (simple spacing)
        final e164 = '$countryCode$number';
        final display = countryCode.isNotEmpty
            ? '$countryCode $number'
            : number;

        rows.add(_AssetRow(
          icon: HugeIcons.strokeRoundedCall,
          iconColor: _blue,
          value: display,
          type: label.isNotEmpty ? label : (isMain ? 'Main' : 'Phone'),
          copyValue: e164, // for tel: links
          assetType: 'phone',
          assetId: phoneId,
          assetData: p,
        ));
      }

      // Websites
      for (final w in assets['website'] ?? []) {
        final url = (w['url'] ?? '').toString();
        final label = (w['name'] ?? '').toString();
        final isMain = w['main'] == true;
        final webId = (w['id'] as num?)?.toInt();

        rows.add(_AssetRow(
          icon: HugeIcons.strokeRoundedGlobe02,
          iconColor: _indigo,
          value: url,
          type: label.isNotEmpty ? label : (isMain ? 'Main' : 'Website'),
          copyValue: url,
          assetType: 'website',
          assetId: webId,
          assetData: w,
        ));
      }

      // Socials
      for (final s in assets['social'] ?? []) {
        final platform = (s['platform'] ?? '').toString();
        final handle = (s['handle'] ?? '').toString();
        final url = (s['url'] ?? '').toString();
        final name = (s['name'] ?? '').toString();
        final socialId = (s['id'] as num?)?.toInt();
        final platformLabel = platform.isNotEmpty
            ? platform[0].toUpperCase() + platform.substring(1)
            : 'Social';

        rows.add(_AssetRow(
          icon: _platformIcon(platform),
          iconColor: _platformColor(platform, labelClr),
          value: handle,
          type: name.isNotEmpty ? name : platformLabel,
          copyValue: url.isNotEmpty ? url : handle,
          assetType: 'social',
          assetId: socialId,
          assetData: s,
        ));
      }
    });

    final isLoading = assetsAsync.isLoading;

    return Material(
      color: isDark ? CkBnk.bnk1 : CkColors.neutral50,
      child: ListView(
        padding: EdgeInsets.zero,
        children: [
          const EmptySpace(),
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: HeaderText('Assets'),
          ),

          if (isLoading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
            )
          else ...[
            // Assets list
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Container(
                decoration: BoxDecoration(
                  color: cardBg,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: rows.isEmpty
                    ? Padding(
                        padding: const EdgeInsets.all(28),
                        child: Center(
                          child: Column(
                            children: [
                              Icon(HugeIcons.strokeRoundedFolder01,
                                  size: 32, color: mutedClr),
                              const SizedBox(height: 8),
                              Text('No assets yet',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 14, color: mutedClr)),
                            ],
                          ),
                        ),
                      )
                    : Column(
                        children: [
                          for (int i = 0; i < rows.length; i++) ...[
                            _AssetRowTile(
                              row: rows[i],
                              labelClr: labelClr,
                              mutedClr: mutedClr,
                              isDark: isDark,
                              onEdit: rows[i].assetId != null
                                  ? () => _showEditAsset(
                                      context, ref, rows[i], isDark)
                                  : null,
                            ),
                            if (i < rows.length - 1)
                              Divider(
                                height: 1,
                                thickness: 0.5,
                                indent: 48,
                                endIndent: 16,
                                color: divider,
                              ),
                          ],
                        ],
                      ),
              ),
            ),

            const SizedBox(height: 16),

            // Quick add buttons
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _QuickAddChip(
                    label: 'Address',
                    icon: HugeIcons.strokeRoundedLocation01,
                    onTap: () => _showAddAddress(context, ref, isDark),
                  ),
                  _QuickAddChip(
                    label: 'Phone',
                    icon: HugeIcons.strokeRoundedCall,
                    onTap: () => _showAddPhone(context, ref, isDark),
                  ),
                  _QuickAddChip(
                    label: 'Website',
                    icon: HugeIcons.strokeRoundedGlobe02,
                    onTap: () => _showAddWebsite(context, ref, isDark),
                  ),
                  _QuickAddChip(
                    label: 'Social',
                    icon: HugeIcons.strokeRoundedShare01,
                    onTap: () => _showAddSocial(context, ref, isDark),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 40),
        ],
      ),
    );
  }

  // ── Unified CRUD ───────────────────────────────────────────────────────────

  Future<void> _createAsset(BuildContext context, WidgetRef ref,
      String assetType, Map<String, dynamic> data) async {
    final businessId = ref.read(officeBusinessIdProvider);
    if (businessId == null) return;
    data['business_id'] = businessId;

    await showAppAsyncDialog(
      context: context,
      loadingTitle: 'Adding...',
      future: () async {
        final api = ref.read(apiClientProvider);
        final res = await api.post(
          '/business/assets/create?asset_type=$assetType',
          body: data,
        );
        if (res?['success'] != true) {
          throw Exception(res?['error']?.toString() ?? 'Create failed');
        }
        ref.invalidate(officeAssetsProvider);
        return true;
      },
      successTitle: 'Added',
      failTitle: 'Failed',
    );
  }

  Future<void> _updateAsset(BuildContext context, WidgetRef ref,
      String assetType, int assetId, Map<String, dynamic> data) async {
    await showAppAsyncDialog(
      context: context,
      loadingTitle: 'Saving...',
      future: () async {
        final api = ref.read(apiClientProvider);
        final res = await api.put(
          '/business/assets/$assetId?asset_type=$assetType',
          body: data,
        );
        if (res?['success'] != true) {
          throw Exception(res?['error']?.toString() ?? 'Update failed');
        }
        ref.invalidate(officeAssetsProvider);
        return true;
      },
      successTitle: 'Saved',
      failTitle: 'Update failed',
    );
  }

  Future<void> _deleteAsset(BuildContext context, WidgetRef ref,
      String assetType, int assetId) async {
    await showAppDialog(
      context: context,
      title: 'Delete?',
      description: 'This cannot be undone.',
      icon: HugeIcons.strokeRoundedDelete02,
      destructive: true,
      okText: 'Delete',
      okCallback: () async {
        await showAppAsyncDialog(
          context: context,
          loadingTitle: 'Deleting...',
          future: () async {
            final api = ref.read(apiClientProvider);
            final res = await api.delete(
              '/business/assets/$assetId?asset_type=$assetType',
            );
            if (res?['success'] != true) {
              throw Exception(res?['error']?.toString() ?? 'Delete failed');
            }
            ref.invalidate(officeAssetsProvider);
            return true;
          },
          successTitle: 'Deleted',
          failTitle: 'Delete failed',
        );
      },
    );
  }

  // ── Edit router ───────────────────────────────────────────────────────────

  void _showEditAsset(
      BuildContext context, WidgetRef ref, _AssetRow row, bool isDark) {
    switch (row.assetType) {
      case 'address':
        _showEditAddress(context, ref, row, isDark);
      case 'phone':
        _showEditPhone(context, ref, row, isDark);
      case 'website':
        _showEditSimple(context, ref, row, isDark, 'URL', 'url');
      case 'social':
        _showEditSocial(context, ref, row, isDark);
    }
  }

  // ── Simple edit (phone, website) ──────────────────────────────────────────

  void _showEditSimple(BuildContext context, WidgetRef ref, _AssetRow row,
      bool isDark, String label, String field) {
    final ctrl = TextEditingController(text: row.value);
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _dragHandle(colors.border),
            const SizedBox(height: 16),
            Text('Edit $label', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
            const SizedBox(height: 16),
            _sheetField(ctrl, label, colors.field, colors.border, colors.txt, colors.sub),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: SizedBox(height: 48, child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _deleteAsset(context, ref, row.assetType!, row.assetId!);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _red,
                  side: BorderSide(color: _red.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Remove', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
              ))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: SizedBox(height: 48, child: FilledButton(
                onPressed: () {
                  if (ctrl.text.trim().isEmpty) return;
                  Navigator.pop(context);
                  _updateAsset(context, ref, row.assetType!, row.assetId!, {
                    field: ctrl.text.trim(),
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Save', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              ))),
            ]),
          ]),
        ),
      ),
    );
  }

  // ── Edit address ──────────────────────────────────────────────────────────

  void _showEditAddress(
      BuildContext context, WidgetRef ref, _AssetRow row, bool isDark) {
    final a = row.assetData ?? {};
    final line1Ctrl = TextEditingController(text: (a['line_1'] ?? '').toString());
    final cityCtrl = TextEditingController(text: (a['city'] ?? '').toString());
    final stateCtrl = TextEditingController(text: (a['state'] ?? '').toString());
    final postalCtrl = TextEditingController(text: (a['postal_code'] ?? '').toString());
    final countryCtrl = TextEditingController(text: (a['country'] ?? '').toString());
    final lat = (a['lat'] as num?)?.toDouble();
    final lng = (a['lng'] as num?)?.toDouble();
    final hasCoords = lat != null && lng != null && lat != 0 && lng != 0;
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.85),
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _dragHandle(colors.border),
            const SizedBox(height: 16),
            Text('Edit Address', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
            const SizedBox(height: 16),
            if (hasCoords)
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: MapUi(latitude: lat, longitude: lng, label: row.value,
                    height: 160, darkMode: isDark),
              ),
            Flexible(child: ListView(shrinkWrap: true, children: [
              _sheetField(line1Ctrl, 'Address line 1', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              _sheetField(cityCtrl, 'City', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _sheetField(stateCtrl, 'State', colors.field, colors.border, colors.txt, colors.sub)),
                const SizedBox(width: 8),
                Expanded(child: _sheetField(postalCtrl, 'Postal code', colors.field, colors.border, colors.txt, colors.sub)),
              ]),
              const SizedBox(height: 8),
              _sheetField(countryCtrl, 'Country', colors.field, colors.border, colors.txt, colors.sub),
            ])),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: SizedBox(height: 48, child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _deleteAsset(context, ref, 'address', row.assetId!);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _red,
                  side: BorderSide(color: _red.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Delete', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
              ))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: SizedBox(height: 48, child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  final updates = <String, dynamic>{};
                  if (line1Ctrl.text.trim().isNotEmpty) updates['line_1'] = line1Ctrl.text.trim();
                  if (cityCtrl.text.trim().isNotEmpty) updates['city'] = cityCtrl.text.trim();
                  if (stateCtrl.text.trim().isNotEmpty) updates['state'] = stateCtrl.text.trim();
                  if (postalCtrl.text.trim().isNotEmpty) updates['postal_code'] = postalCtrl.text.trim();
                  if (countryCtrl.text.trim().isNotEmpty) updates['country'] = countryCtrl.text.trim();
                  if (updates.isNotEmpty) _updateAsset(context, ref, 'address', row.assetId!, updates);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Save', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              ))),
            ]),
          ]),
        ),
      ),
    );
  }

  // ── Edit social ───────────────────────────────────────────────────────────

  void _showEditSocial(
      BuildContext context, WidgetRef ref, _AssetRow row, bool isDark) {
    final s = row.assetData ?? {};
    final handleCtrl = TextEditingController(text: (s['handle'] ?? '').toString());
    final urlCtrl = TextEditingController(text: (s['url'] ?? '').toString());
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _dragHandle(colors.border),
            const SizedBox(height: 16),
            Text('Edit ${row.type}', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
            const SizedBox(height: 16),
            _sheetField(handleCtrl, '@handle', colors.field, colors.border, colors.txt, colors.sub),
            const SizedBox(height: 8),
            _sheetField(urlCtrl, 'URL (optional)', colors.field, colors.border, colors.txt, colors.sub),
            const SizedBox(height: 16),
            Row(children: [
              Expanded(child: SizedBox(height: 48, child: OutlinedButton(
                onPressed: () {
                  Navigator.pop(context);
                  _deleteAsset(context, ref, 'social', row.assetId!);
                },
                style: OutlinedButton.styleFrom(
                  foregroundColor: _red,
                  side: BorderSide(color: _red.withValues(alpha: 0.3)),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Remove', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
              ))),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: SizedBox(height: 48, child: FilledButton(
                onPressed: () {
                  Navigator.pop(context);
                  final platform = (s['platform'] ?? '').toString();
                  var handle = handleCtrl.text.trim();
                  if (handle.isNotEmpty && platform == 'instagram' && !handle.startsWith('@')) {
                    handle = '@$handle';
                  }
                  final updates = <String, dynamic>{};
                  if (handle.isNotEmpty) updates['handle'] = handle;
                  updates['url'] = urlCtrl.text.trim();
                  _updateAsset(context, ref, 'social', row.assetId!, updates);
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Save', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              ))),
            ]),
          ]),
        ),
      ),
    );
  }

  // ── Add sheets ────────────────────────────────────────────────────────────

  void _showAddAddress(BuildContext context, WidgetRef ref, bool isDark) {
    final line1Ctrl = TextEditingController();
    final cityCtrl = TextEditingController();
    final stateCtrl = TextEditingController();
    final postalCtrl = TextEditingController();
    final countryCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.75),
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _dragHandle(colors.border),
            const SizedBox(height: 16),
            Text('Add Address', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
            const SizedBox(height: 16),
            Flexible(child: ListView(shrinkWrap: true, children: [
              _sheetField(line1Ctrl, 'Address line 1 *', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              _sheetField(cityCtrl, 'City *', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              Row(children: [
                Expanded(child: _sheetField(stateCtrl, 'State *', colors.field, colors.border, colors.txt, colors.sub)),
                const SizedBox(width: 8),
                Expanded(child: _sheetField(postalCtrl, 'Postal code *', colors.field, colors.border, colors.txt, colors.sub)),
              ]),
              const SizedBox(height: 8),
              _sheetField(countryCtrl, 'Country *', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              _sheetField(nameCtrl, 'Label (e.g. Main office)', colors.field, colors.border, colors.txt, colors.sub),
            ])),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, height: 48, child: FilledButton(
              onPressed: () {
                if (line1Ctrl.text.trim().isEmpty || cityCtrl.text.trim().isEmpty ||
                    stateCtrl.text.trim().isEmpty || postalCtrl.text.trim().isEmpty ||
                    countryCtrl.text.trim().isEmpty) return;
                Navigator.pop(context);
                _createAsset(context, ref, 'address', {
                  'line_1': line1Ctrl.text.trim(),
                  'city': cityCtrl.text.trim(),
                  'state': stateCtrl.text.trim(),
                  'postal_code': postalCtrl.text.trim(),
                  'country': countryCtrl.text.trim(),
                  if (nameCtrl.text.trim().isNotEmpty) 'name': nameCtrl.text.trim(),
                });
              },
              style: FilledButton.styleFrom(
                backgroundColor: _indigo,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text('Add', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
            )),
          ]),
        ),
      ),
    );
  }

  void _showAddPhone(BuildContext context, WidgetRef ref, bool isDark) {
    final codeCtrl = TextEditingController(text: '+1');
    final numberCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    String? error;
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _dragHandle(colors.border),
              const SizedBox(height: 16),
              Text('Add Phone', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
              const SizedBox(height: 16),
              _phoneRow(codeCtrl, numberCtrl, colors),
              const SizedBox(height: 8),
              _sheetField(nameCtrl, 'Label (optional)', colors.field, colors.border, colors.txt, colors.sub),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _red)),
              ],
              const SizedBox(height: 16),
              SizedBox(width: double.infinity, height: 48, child: FilledButton(
                onPressed: () {
                  final validated = _validatePhone(codeCtrl.text, numberCtrl.text);
                  if (validated == null) {
                    setSheetState(() => error = 'Invalid phone number');
                    return;
                  }
                  Navigator.pop(context);
                  _createAsset(context, ref, 'phone', {
                    'country_code': validated.code,
                    'number': validated.number,
                    if (nameCtrl.text.trim().isNotEmpty) 'name': nameCtrl.text.trim(),
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Add', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              )),
            ]),
          ),
        ),
      ),
    );
  }

  void _showEditPhone(
      BuildContext context, WidgetRef ref, _AssetRow row, bool isDark) {
    final p = row.assetData ?? {};
    final codeCtrl = TextEditingController(
        text: (p['country_code'] ?? '+1').toString());
    final numberCtrl = TextEditingController(
        text: (p['number'] ?? '').toString());
    String? error;
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _dragHandle(colors.border),
              const SizedBox(height: 16),
              Text('Edit Phone', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
              const SizedBox(height: 16),
              _phoneRow(codeCtrl, numberCtrl, colors),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _red)),
              ],
              const SizedBox(height: 16),
              Row(children: [
                Expanded(child: SizedBox(height: 48, child: OutlinedButton(
                  onPressed: () {
                    Navigator.pop(context);
                    _deleteAsset(context, ref, 'phone', row.assetId!);
                  },
                  style: OutlinedButton.styleFrom(
                    foregroundColor: _red,
                    side: BorderSide(color: _red.withValues(alpha: 0.3)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Remove', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
                ))),
                const SizedBox(width: 10),
                Expanded(flex: 2, child: SizedBox(height: 48, child: FilledButton(
                  onPressed: () {
                    final validated = _validatePhone(codeCtrl.text, numberCtrl.text);
                    if (validated == null) {
                      setSheetState(() => error = 'Invalid phone number');
                      return;
                    }
                    Navigator.pop(context);
                    _updateAsset(context, ref, 'phone', row.assetId!, {
                      'country_code': validated.code,
                      'number': validated.number,
                    });
                  },
                  style: FilledButton.styleFrom(
                    backgroundColor: _indigo,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                  ),
                  child: Text('Save', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
                ))),
              ]),
            ]),
          ),
        ),
      ),
    );
  }

  void _showAddWebsite(BuildContext context, WidgetRef ref, bool isDark) {
    final ctrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: Container(
          decoration: BoxDecoration(
            color: colors.bg,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          ),
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            _dragHandle(colors.border),
            const SizedBox(height: 16),
            Text('Add Website', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
            const SizedBox(height: 16),
            _sheetField(ctrl, 'https://...', colors.field, colors.border, colors.txt, colors.sub),
            const SizedBox(height: 8),
            _sheetField(nameCtrl, 'Label (optional)', colors.field, colors.border, colors.txt, colors.sub),
            const SizedBox(height: 16),
            SizedBox(width: double.infinity, height: 48, child: FilledButton(
              onPressed: () {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.pop(context);
                _createAsset(context, ref, 'website', {
                  'url': ctrl.text.trim(),
                  if (nameCtrl.text.trim().isNotEmpty) 'name': nameCtrl.text.trim(),
                });
              },
              style: FilledButton.styleFrom(
                backgroundColor: _indigo,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: Text('Add', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
            )),
          ]),
        ),
      ),
    );
  }

  void _showAddSocial(BuildContext context, WidgetRef ref, bool isDark) {
    String selectedPlatform = 'instagram';
    final handleCtrl = TextEditingController();
    final urlCtrl = TextEditingController();
    final nameCtrl = TextEditingController();
    final colors = _sheetColors(isDark);

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
          child: Container(
            decoration: BoxDecoration(
              color: colors.bg,
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
            ),
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              _dragHandle(colors.border),
              const SizedBox(height: 16),
              Text('Add Social Account', style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 18, fontWeight: FontWeight.w700, color: colors.txt)),
              const SizedBox(height: 16),
              SizedBox(
                height: 40,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: _platforms.length,
                  separatorBuilder: (_, __) => const SizedBox(width: 6),
                  itemBuilder: (_, i) {
                    final p = _platforms[i];
                    final isSelected = p == selectedPlatform;
                    final color = _platformColor(p, colors.txt);
                    return GestureDetector(
                      onTap: () => setSheetState(() => selectedPlatform = p),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: isSelected ? color.withValues(alpha: 0.15) : colors.field,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: isSelected ? color : colors.border),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Icon(_platformIcon(p), size: 16, color: isSelected ? color : colors.sub),
                          const SizedBox(width: 6),
                          Text(p[0].toUpperCase() + p.substring(1),
                              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600,
                                  color: isSelected ? color : colors.sub)),
                        ]),
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 12),
              _sheetField(handleCtrl, '@handle or phone', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              _sheetField(urlCtrl, 'URL (optional)', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 8),
              _sheetField(nameCtrl, 'Display name (optional)', colors.field, colors.border, colors.txt, colors.sub),
              const SizedBox(height: 16),
              SizedBox(width: double.infinity, height: 48, child: FilledButton(
                onPressed: () {
                  var handle = handleCtrl.text.trim();
                  if (handle.isEmpty) return;
                  if (selectedPlatform == 'instagram' && !handle.startsWith('@')) {
                    handle = '@$handle';
                  }
                  Navigator.pop(context);
                  _createAsset(context, ref, 'social', {
                    'platform': selectedPlatform,
                    'handle': handle,
                    if (urlCtrl.text.trim().isNotEmpty) 'url': urlCtrl.text.trim(),
                    if (nameCtrl.text.trim().isNotEmpty) 'name': nameCtrl.text.trim(),
                  });
                },
                style: FilledButton.styleFrom(
                  backgroundColor: _indigo,
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                ),
                child: Text('Add', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
              )),
            ]),
          ),
        ),
      ),
    );
  }

  // ── Helpers ────────────────────────────────────────────────────────────────

  static const _platforms = [
    'instagram', 'tiktok', 'facebook', 'whatsapp', 'x', 'linkedin', 'youtube',
  ];

  ({Color bg, Color field, Color border, Color txt, Color sub}) _sheetColors(bool isDark) {
    return (
      bg: isDark ? CkBnk.bnk1 : CkColors.neutral0,
      field: isDark ? CkBnk.bnk2 : CkColors.neutral100,
      border: isDark ? CkBnk.bnk2 : CkColors.neutral200,
      txt: isDark ? CkColors.neutral200 : CkColors.neutral800,
      sub: isDark ? CkColors.neutral400 : CkColors.neutral500,
    );
  }

  Widget _dragHandle(Color color) => Center(child: Container(
    width: 40, height: 4,
    decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
  ));

  Widget _sheetField(TextEditingController c, String hint, Color bg,
      Color border, Color txt, Color sub) {
    return Container(
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: border),
      ),
      child: TextField(
        controller: c,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: txt),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: sub),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        ),
      ),
    );
  }

  /// Two-field phone input: country code (90px) + number (flex).
  Widget _phoneRow(
    TextEditingController codeCtrl,
    TextEditingController numberCtrl,
    ({Color bg, Color field, Color border, Color txt, Color sub}) colors,
  ) {
    return Row(
      children: [
        // Country code
        SizedBox(
          width: 90,
          child: Container(
            decoration: BoxDecoration(
              color: colors.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: TextField(
              controller: codeCtrl,
              keyboardType: TextInputType.phone,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: colors.txt),
              decoration: InputDecoration(
                hintText: '+1',
                hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: colors.sub),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 12, vertical: 14),
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        // Number
        Expanded(
          child: Container(
            decoration: BoxDecoration(
              color: colors.field,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.border),
            ),
            child: TextField(
              controller: numberCtrl,
              keyboardType: TextInputType.phone,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: colors.txt),
              decoration: InputDecoration(
                hintText: '514 555 1234',
                hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: colors.sub),
                border: InputBorder.none,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 14, vertical: 14),
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Validates and sanitizes phone input. Returns null if invalid.
  ({String code, String number})? _validatePhone(
      String rawCode, String rawNumber) {
    // Normalize country code
    var code = rawCode.trim();
    if (!code.startsWith('+')) code = '+$code';
    if (!RegExp(r'^\+\d{1,4}$').hasMatch(code)) return null;

    // Strip non-digits from number
    final number = rawNumber.replaceAll(RegExp(r'\D'), '');
    if (number.length < 7 || number.length > 15) return null;

    return (code: code, number: number);
  }
}

// ═══════════════════════════════════════════════════════════════════════════════

class _AssetRow {
  final IconData icon;
  final Color iconColor;
  final String value;
  final String type;
  final String? copyValue;
  final String? assetType; // 'address', 'phone', 'website', 'social'
  final int? assetId;
  final Map<String, dynamic>? assetData;

  const _AssetRow({
    required this.icon,
    required this.iconColor,
    required this.value,
    required this.type,
    this.copyValue,
    this.assetType,
    this.assetId,
    this.assetData,
  });
}

class _AssetRowTile extends StatelessWidget {
  final _AssetRow row;
  final Color labelClr, mutedClr;
  final bool isDark;
  final VoidCallback? onEdit;

  const _AssetRowTile({
    required this.row,
    required this.labelClr,
    required this.mutedClr,
    required this.isDark,
    this.onEdit,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onEdit,
      onLongPress: row.copyValue != null
          ? () {
              Clipboard.setData(ClipboardData(text: row.copyValue!));
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Copied ${row.type}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13)),
                  duration: const Duration(seconds: 1),
                ),
              );
            }
          : null,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
        child: Row(
          children: [
            Icon(row.icon, size: 18, color: row.iconColor),
            const SizedBox(width: 14),
            Expanded(
              child: row.assetId != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          row.type,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: mutedClr,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          row.value,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: labelClr,
                          ),
                        ),
                      ],
                    )
                  : Text(
                      row.value,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: labelClr,
                      ),
                    ),
            ),
            if (row.assetId == null) ...[
              const SizedBox(width: 8),
              Text(
                row.type,
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: mutedClr),
              ),
            ],
            if (onEdit != null) ...[
              const SizedBox(width: 4),
              Icon(HugeIcons.strokeRoundedArrowRight01,
                  size: 14, color: mutedClr),
            ],
          ],
        ),
      ),
    );
  }
}

class _QuickAddChip extends StatelessWidget {
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  const _QuickAddChip({
    required this.label,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: _indigo.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: _indigo),
            const SizedBox(width: 6),
            Text(label,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: _indigo)),
          ],
        ),
      ),
    );
  }
}

// ─── Platform helpers ───────────────────────────────────────────────────────

IconData _platformIcon(String platform) {
  return switch (platform.toLowerCase()) {
    'instagram' => HugeIcons.strokeRoundedInstagram,
    'facebook' => HugeIcons.strokeRoundedFacebook01,
    'tiktok' => HugeIcons.strokeRoundedTiktok,
    'whatsapp' => HugeIcons.strokeRoundedWhatsapp,
    'x' || 'twitter' => HugeIcons.strokeRoundedNewTwitter,
    'linkedin' => HugeIcons.strokeRoundedLinkedin01,
    'youtube' => HugeIcons.strokeRoundedYoutube,
    _ => HugeIcons.strokeRoundedShare01,
  };
}

Color _platformColor(String platform, Color fallback) {
  return switch (platform.toLowerCase()) {
    'instagram' => CkColors.error500,
    'facebook' => CkColors.info600,
    'whatsapp' => CkColors.success500,
    'linkedin' => CkColors.info700,
    'youtube' => CkColors.error500,
    'tiktok' || 'x' || 'twitter' => fallback,
    _ => CkColors.primary500,
  };
}
