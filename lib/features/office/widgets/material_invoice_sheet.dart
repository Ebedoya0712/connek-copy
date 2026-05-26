import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/booking/providers/booking_provider.dart';
import 'package:connek_frontend/features/office/services/ocr_invoice_service.dart';

class MaterialInvoiceSheet extends ConsumerStatefulWidget {
  final int businessId;
  final BusinessRepository repo;
  final List<Map<String, dynamic>> resources;

  /// Optional: when set, allows linking added items to an existing booking
  final String? bookingId;

  const MaterialInvoiceSheet({
    super.key,
    required this.businessId,
    required this.repo,
    required this.resources,
    this.bookingId,
  });

  @override
  ConsumerState<MaterialInvoiceSheet> createState() =>
      _MaterialInvoiceSheetState();
}

class _MaterialInvoiceSheetState extends ConsumerState<MaterialInvoiceSheet> {
  final _supplierCtrl = TextEditingController();
  final _numberCtrl = TextEditingController();
  final _currencyCtrl = TextEditingController(text: 'USD');
  final _notesCtrl = TextEditingController();

  DateTime? _invoiceDate;

  bool _uploading = false;
  String? _filePath;

  bool _creating = false;
  Map<String, dynamic>? _invoice;

  // OCR state
  bool _isOcrLoading = false;
  List<OcrInvoiceItem>? _ocrPendingItems;
  // tracks which OCR items have been added to the invoice
  final Set<int> _ocrAddedIndices = {};
  // tracks which OCR items have been created as resources
  final Set<int> _ocrCreatedResourceIndices = {};
  // tracks the linked resource for each OCR item (ocrIndex → resourceId)
  final Map<int, int?> _ocrItemResourceIds = {};

  final _itemNameCtrl = TextEditingController();
  final _itemQtyCtrl = TextEditingController(text: '1');
  final _itemUnitCtrl = TextEditingController();
  final _itemUnitPriceCtrl = TextEditingController();
  int? _itemResourceId;
  bool _addingItem = false;
  bool _linkToBooking = false;

  List<Map<String, dynamic>> _items = const [];

  @override
  void dispose() {
    _supplierCtrl.dispose();
    _numberCtrl.dispose();
    _currencyCtrl.dispose();
    _notesCtrl.dispose();
    _itemNameCtrl.dispose();
    _itemQtyCtrl.dispose();
    _itemUnitCtrl.dispose();
    _itemUnitPriceCtrl.dispose();
    super.dispose();
  }

  // ─── File upload ────────────────────────────────────────────────────────────

  Future<String?> _uploadBytes(Uint8List bytes, String ext) async {
    final safeExt = ext.isEmpty ? 'pdf' : ext.toLowerCase();
    final fileName =
        'invoice_${DateTime.now().millisecondsSinceEpoch}.$safeExt';
    final path = 'ops_invoices/${widget.businessId}/$fileName';
    await Supabase.instance.client.storage
        .from('business')
        .uploadBinary(path, bytes,
            fileOptions: const FileOptions(upsert: true));
    return path;
  }

  Future<void> _pickAndUploadInvoice() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result == null) return;
      final file = result.files.single;
      final Uint8List? bytes = file.bytes;
      if (bytes == null) return;

      setState(() => _uploading = true);
      final path =
          await _uploadBytes(bytes, file.extension ?? 'pdf');
      setState(() {
        _filePath = path;
        _uploading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() => _uploading = false);
        await AppDialog.alert(
          context,
          title: 'No se pudo subir la factura',
          description: e.toString(),
        );
      }
    }
  }

  // ─── OCR scan ───────────────────────────────────────────────────────────────

  Future<void> _scanAndAutoFill() async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
        withData: true,
      );
      if (result == null) return;
      final file = result.files.single;
      final Uint8List? bytes = file.bytes;
      if (bytes == null) return;

      setState(() => _isOcrLoading = true);

      // Upload the file (it will be stored and reused as the invoice attachment)
      final path = await _uploadBytes(bytes, file.extension ?? 'pdf');

      final ocr = await OcrInvoiceService.readFromBytes(
        bytes: bytes,
        ext: file.extension ?? 'pdf',
        businessId: widget.businessId,
      );

      if (!mounted) return;
      setState(() {
        _filePath = path;
        _isOcrLoading = false;

        // Auto-fill form fields with detected data
        if (ocr != null) {
          if (ocr.supplier != null && ocr.supplier!.isNotEmpty) {
            _supplierCtrl.text = ocr.supplier!;
          }
          if (ocr.invoiceNumber != null && ocr.invoiceNumber!.isNotEmpty) {
            _numberCtrl.text = ocr.invoiceNumber!;
          }
          if (ocr.invoiceDate != null) {
            _invoiceDate = ocr.invoiceDate;
          }
          if (ocr.currency.isNotEmpty) {
            _currencyCtrl.text = ocr.currency;
          }
          if (ocr.items.isNotEmpty) {
            _ocrPendingItems = ocr.items;
            _ocrAddedIndices.clear();
            _ocrCreatedResourceIndices.clear();
          }
        }
      });

      if (ocr == null || !ocr.hasUsefulData) {
        if (mounted) {
          await AppDialog.alert(
            context,
            title: 'Sin datos detectados',
            description:
                'No se pudo extraer información de esta factura. Puedes completar los campos manualmente.',
          );
        }
      }
    } catch (e) {
      if (mounted) {
        setState(() => _isOcrLoading = false);
        await AppDialog.alert(
          context,
          title: 'Error al escanear',
          description: e.toString(),
        );
      }
    }
  }

  // ─── Invoice & items ────────────────────────────────────────────────────────

  Future<void> _createInvoice() async {
    if (_creating) return;
    setState(() => _creating = true);
    try {
      final payload = {
        'business_id': widget.businessId,
        if (_supplierCtrl.text.trim().isNotEmpty)
          'supplier_name': _supplierCtrl.text.trim(),
        if (_numberCtrl.text.trim().isNotEmpty)
          'invoice_number': _numberCtrl.text.trim(),
        if (_invoiceDate != null)
          'invoice_date': _invoiceDate!.toIso8601String().split('T').first,
        if (_currencyCtrl.text.trim().isNotEmpty)
          'currency': _currencyCtrl.text.trim(),
        if (_filePath != null) 'file_path': _filePath,
        if (_notesCtrl.text.trim().isNotEmpty) 'notes': _notesCtrl.text.trim(),
      };

      final res = await widget.repo.createMaterialInvoice(payload);
      if (res == null) {
        if (mounted) {
          await AppDialog.alert(
              context, title: 'Error', description: 'No se pudo crear la factura.');
        }
        return;
      }

      setState(() => _invoice = res);
      await _refreshItems();
    } finally {
      if (mounted) setState(() => _creating = false);
    }
  }

  int? get _invoiceId {
    final raw = _invoice?['id'];
    if (raw is num) return raw.toInt();
    return int.tryParse(raw?.toString() ?? '');
  }

  Future<void> _refreshItems() async {
    final id = _invoiceId;
    if (id == null) return;
    final list = await widget.repo.getMaterialInvoiceItems(
      businessId: widget.businessId,
      invoiceId: id,
    );
    if (mounted) setState(() => _items = list);
  }

  Future<void> _addItem() async {
    final id = _invoiceId;
    if (id == null) return;

    final name = _itemNameCtrl.text.trim();
    if (name.isEmpty) {
      await AppDialog.alert(
        context,
        title: 'Falta información',
        description: 'Escribe el nombre del item/material.',
      );
      return;
    }

    final qty = double.tryParse(_itemQtyCtrl.text.trim());
    final unitPrice = double.tryParse(_itemUnitPriceCtrl.text.trim());

    setState(() => _addingItem = true);
    try {
      final totalPrice = (qty != null && unitPrice != null) ? qty * unitPrice : unitPrice;

      final payload = {
        'business_id': widget.businessId,
        'name': name,
        if (qty != null) 'quantity': qty,
        if (unitPrice != null) 'unit_price': unitPrice,
        if (totalPrice != null) 'total_price': totalPrice,
        if (_itemUnitCtrl.text.trim().isNotEmpty) 'unit': _itemUnitCtrl.text,
        if (_itemResourceId != null) 'resource_id': _itemResourceId,
      };

      final res = await widget.repo.addMaterialInvoiceItem(
        invoiceId: id,
        data: payload,
      );

      if (res == null) {
        if (mounted) {
          await AppDialog.alert(
              context, title: 'Error', description: 'No se pudo agregar el item.');
        }
        return;
      }

      if (widget.bookingId != null &&
          _linkToBooking &&
          _itemResourceId != null &&
          qty != null) {
        final unitPriceCents =
            unitPrice != null ? (unitPrice * 100).round() : null;
        await ref.read(bookingUpdateProvider).consumeResourceOnBooking(
          bookingId: widget.bookingId!,
          businessId: widget.businessId,
          resourceId: _itemResourceId!,
          quantity: qty,
          billable: true,
          unit: _itemUnitCtrl.text.trim().isEmpty
              ? null
              : _itemUnitCtrl.text.trim(),
          unitPriceCents: unitPriceCents,
          notes: 'Vinculado desde factura de materiales',
          metadata: {'invoice_id': _invoiceId},
        );
      }

      _itemNameCtrl.clear();
      _itemUnitCtrl.clear();
      _itemUnitPriceCtrl.clear();
      _itemQtyCtrl.text = '1';
      setState(() => _itemResourceId = null);

      await _refreshItems();
    } finally {
      if (mounted) setState(() => _addingItem = false);
    }
  }

  /// Adds a pre-detected OCR item to the invoice
  Future<void> _addOcrItem(int ocrIndex) async {
    final id = _invoiceId;
    if (id == null) return;
    final ocrItem = _ocrPendingItems![ocrIndex];
    final linkedResourceId = _ocrItemResourceIds[ocrIndex];

    setState(() => _addingItem = true);
    try {
      final payload = {
        'business_id': widget.businessId,
        'name': ocrItem.name,
        if (ocrItem.quantity != 1) 'quantity': ocrItem.quantity,
        if (ocrItem.unit != null) 'unit': ocrItem.unit,
        if (ocrItem.unitPrice != null) 'unit_price': ocrItem.unitPrice,
        if (ocrItem.unitPrice != null)
          'total_price': ocrItem.unitPrice! * ocrItem.quantity,
        if (linkedResourceId != null) 'resource_id': linkedResourceId,
      };
      final res = await widget.repo.addMaterialInvoiceItem(
        invoiceId: id,
        data: payload,
      );
      if (res != null && mounted) {
        setState(() => _ocrAddedIndices.add(ocrIndex));

        // If linked to a resource and a booking is provided, register consumption
        if (widget.bookingId != null && linkedResourceId != null) {
          final unitPriceCents = ocrItem.unitPrice != null
              ? (ocrItem.unitPrice! * 100).round()
              : null;
          await ref.read(bookingUpdateProvider).consumeResourceOnBooking(
            bookingId: widget.bookingId!,
            businessId: widget.businessId,
            resourceId: linkedResourceId,
            quantity: ocrItem.quantity,
            billable: true,
            unit: ocrItem.unit,
            unitPriceCents: unitPriceCents,
            notes: 'Vinculado desde factura de materiales (OCR)',
            metadata: {'invoice_id': _invoiceId},
          );
        }

        await _refreshItems();
      }
    } finally {
      if (mounted) setState(() => _addingItem = false);
    }
  }

  /// Creates a new material resource from an OCR item
  Future<void> _createResourceFromOcrItem(int ocrIndex) async {
    final ocrItem = _ocrPendingItems![ocrIndex];
    try {
      final payload = {
        'business_id': widget.businessId,
        'name': ocrItem.name,
        'resource_type': 'Material',
        'active': true,
        if (ocrItem.quantity > 0)
          'stock_quantity': ocrItem.quantity.round(),
      };
      await widget.repo.createResource(payload);
      if (mounted) {
        setState(() => _ocrCreatedResourceIndices.add(ocrIndex));
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
              content: Text(
                  'Material "${ocrItem.name}" creado como recurso.')),
        );
      }
    } catch (e) {
      if (mounted) {
        await AppDialog.alert(
          context,
          title: 'Error',
          description: 'No se pudo crear el recurso: $e',
        );
      }
    }
  }

  // ─── Build ──────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final theme = ShadTheme.of(context);
    final fileLabel = _filePath == null ? 'Adjuntar PDF/Imagen' : '✓ Archivo adjunto';

    return SafeArea(
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: theme.colorScheme.background,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
          border: Border.all(color: theme.colorScheme.border),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // ── Header ──────────────────────────────────────────────────
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Factura de materiales',
                            style: theme.textTheme.h4),
                        const SizedBox(height: 2),
                        Text(
                          'Registra compras y vincúlalas a recursos.',
                          style: theme.textTheme.muted,
                        ),
                      ],
                    ),
                  ),
                  ShadButton.ghost(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Icon(HugeIcons.strokeRoundedCancel01),
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // ── OCR Scan Banner ──────────────────────────────────────────
              _buildOcrBanner(theme),
              const SizedBox(height: 12),

              // ── Data card ───────────────────────────────────────────────
              AppCard(
                padding: const EdgeInsets.all(14),
                title: 'Datos de la factura',
                description: 'Proveedor, número, fecha y moneda.',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AppLabel(
                      text: 'Proveedor',
                      child: AppInput.text(
                        controller: _supplierCtrl,
                        placeholder: 'Ej: Home Depot',
                      ),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: AppLabel(
                            text: 'Número de factura',
                            child: AppInput.text(
                              controller: _numberCtrl,
                              placeholder: 'Ej: A-10023',
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        SizedBox(
                          width: 100,
                          child: AppLabel(
                            text: 'Moneda',
                            child: AppInput.text(
                              controller: _currencyCtrl,
                              placeholder: 'USD',
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    AppLabel(
                      text: 'Fecha',
                      child: AppDatePicker(
                        value: _invoiceDate,
                        onValueChange: (d) =>
                            setState(() => _invoiceDate = d),
                        placeholder: 'Seleccionar fecha',
                      ),
                    ),
                    const SizedBox(height: 10),
                    AppLabel(
                      text: 'Notas',
                      child: AppInput.area(
                        controller: _notesCtrl,
                        placeholder: 'Opcional',
                        minLines: 2,
                        maxLines: 3,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: AppButton.outline(
                            text: fileLabel,
                            icon: HugeIcons.strokeRoundedAttachment01,
                            isLoading: _uploading,
                            onPressed:
                                _uploading ? null : _pickAndUploadInvoice,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: AppButton.primary(
                            text: _invoice == null
                                ? 'Crear factura'
                                : '✓ Creada',
                            icon: HugeIcons.strokeRoundedReceiptDollar,
                            isLoading: _creating,
                            onPressed:
                                _invoice == null ? _createInvoice : null,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // ── OCR detected items panel ────────────────────────────────
              if (_ocrPendingItems != null &&
                  _ocrPendingItems!.isNotEmpty) ...[
                const SizedBox(height: 12),
                _buildOcrItemsPanel(theme),
              ],

              // ── Manual items ─────────────────────────────────────────────
              if (_invoice != null) ...[
                const SizedBox(height: 12),
                _buildManualItemsCard(theme),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOcrBanner(ShadThemeData theme) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [
            Theme.of(context).colorScheme.primary.withValues(alpha: 0.1),
            Theme.of(context).colorScheme.tertiary.withValues(alpha: 0.08),
          ],
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color:
              Theme.of(context).colorScheme.primary.withValues(alpha: 0.25),
        ),
      ),
      child: Row(
        children: [
          Icon(
            HugeIcons.strokeRoundedSparkles,
            size: 20,
            color: Theme.of(context).colorScheme.primary,
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Escanear con IA',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 13,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
                Text(
                  'Sube una factura y la IA extrae proveedor, items y precios automáticamente.',
                  style: TextStyle(
                    fontSize: 11,
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          AppButton.primary(
            text: _isOcrLoading ? 'Leyendo…' : 'Escanear',
            icon: HugeIcons.strokeRoundedTask01,
            isLoading: _isOcrLoading,
            onPressed: _isOcrLoading ? null : _scanAndAutoFill,
          ),
        ],
      ),
    );
  }

  Widget _buildOcrItemsPanel(ShadThemeData theme) {
    final pending = _ocrPendingItems!;
    final allAdded =
        pending.length == _ocrAddedIndices.length && _invoice != null;

    return AppCard(
      padding: const EdgeInsets.all(14),
      title: '🤖 Items detectados por IA',
      description: allAdded
          ? 'Todos los items han sido añadidos a la factura.'
          : 'Revisa y agrega los items encontrados en la factura.',
      footer: _invoice == null
          ? Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                'Crea la factura primero para poder agregar items.',
                style: TextStyle(
                  fontSize: 11,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            )
          : (!allAdded
              ? AppButton.outline(
                  text: 'Agregar todos',
                  icon: HugeIcons.strokeRoundedPlayListAdd,
                  onPressed: _addingItem
                      ? null
                      : () async {
                          for (int i = 0; i < pending.length; i++) {
                            if (!_ocrAddedIndices.contains(i)) {
                              await _addOcrItem(i);
                            }
                          }
                        },
                )
              : null),
      child: Column(
        children: pending.asMap().entries.map((entry) {
          final i = entry.key;
          final item = entry.value;
          final isAdded = _ocrAddedIndices.contains(i);
          final isResourceCreated =
              _ocrCreatedResourceIndices.contains(i);

          return Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: isAdded
                    ? Theme.of(context)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.4)
                    : Theme.of(context).colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: isAdded
                      ? Theme.of(context).colorScheme.primary.withValues(alpha: 0.3)
                      : Theme.of(context).colorScheme.outlineVariant,
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name.isEmpty ? 'Item sin nombre' : item.name,
                          style: const TextStyle(
                              fontWeight: FontWeight.w600, fontSize: 13),
                        ),
                        const SizedBox(height: 2),
                        Wrap(
                          spacing: 6,
                          children: [
                            if (item.quantity != 1)
                              Text(
                                'x${item.quantity % 1 == 0 ? item.quantity.toInt() : item.quantity}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                              ),
                            if (item.unit != null)
                              Text(
                                item.unit!,
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant),
                              ),
                            if (item.unitPrice != null)
                              Text(
                                '\$${item.unitPrice!.toStringAsFixed(2)}',
                                style: TextStyle(
                                    fontSize: 11,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .primary,
                                    fontWeight: FontWeight.w600),
                              ),
                          ],
                        ),
                        if (!isAdded && widget.resources.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          AppSelect<int>(
                            value: _ocrItemResourceIds[i],
                            onChanged: (v) => setState(
                                () => _ocrItemResourceIds[i] = v),
                            placeholder: 'Vincular recurso (opc.)',
                            options: {
                              for (final r in widget.resources)
                                if (r['id'] != null)
                                  (r['id'] as num).toInt():
                                      '${(r["name"] ?? "Recurso").toString()} · ${(r["resource_type"] ?? "").toString()}',
                            },
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  if (isAdded)
                    Icon(HugeIcons.strokeRoundedCheckmarkCircle01,
                        size: 18,
                        color: Theme.of(context).colorScheme.primary)
                  else if (_invoice != null)
                    AppButton.outline(
                      text: 'Añadir',
                      icon: HugeIcons.strokeRoundedAdd01,
                      onPressed: _addingItem ? null : () => _addOcrItem(i),
                    ),
                  if (!isResourceCreated &&
                      _invoice != null) ...[
                    const SizedBox(width: 6),
                    Tooltip(
                      message: 'Crear como recurso/material',
                      child: IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: Icon(
                          HugeIcons.strokeRoundedPackage,
                          size: 18,
                          color: isResourceCreated
                              ? Theme.of(context).colorScheme.primary
                              : Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
                        ),
                        onPressed: isResourceCreated
                            ? null
                            : () => _createResourceFromOcrItem(i),
                      ),
                    ),
                  ] else if (isResourceCreated) ...[
                    const SizedBox(width: 6),
                    Icon(HugeIcons.strokeRoundedPackage,
                        size: 16,
                        color: Theme.of(context).colorScheme.primary),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildManualItemsCard(ShadThemeData theme) {
    return AppCard(
      padding: const EdgeInsets.all(14),
      title: 'Agregar item manualmente',
      description: 'Captura materiales e insumos y vincúlalos a recursos.',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppLabel(
            text: 'Item',
            isRequired: true,
            child: AppInput.text(
              controller: _itemNameCtrl,
              placeholder: 'Ej: Cemento 50kg',
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppLabel(
                  text: 'Cantidad',
                  child: AppInput.text(
                    controller: _itemQtyCtrl,
                    placeholder: '1',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppLabel(
                  text: 'Unidad',
                  child: AppInput.text(
                    controller: _itemUnitCtrl,
                    placeholder: 'kg, pza, caja…',
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: AppLabel(
                  text: 'Precio unitario',
                  child: AppInput.text(
                    controller: _itemUnitPriceCtrl,
                    placeholder: '0.00',
                    keyboardType: TextInputType.number,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AppLabel(
                  text: 'Vincular a recurso',
                  child: AppSelect<int>(
                    value: _itemResourceId,
                    onChanged: (v) => setState(() => _itemResourceId = v),
                    placeholder: 'Opcional',
                    options: {
                      for (final r in widget.resources)
                        if (r['id'] != null)
                          (r['id'] as num).toInt():
                              '${(r["name"] ?? "Recurso").toString()} · ${(r["resource_type"] ?? "").toString()}',
                    },
                  ),
                ),
              ),
            ],
          ),
          if (widget.bookingId != null) ...[
            const SizedBox(height: 10),
            CheckboxListTile(
              value: _linkToBooking,
              onChanged: (v) =>
                  setState(() => _linkToBooking = v ?? false),
              title: Text(
                'Registrar consumo en booking #${widget.bookingId}',
                style: theme.textTheme.small,
              ),
              subtitle: Text(
                'Solo aplica si el item tiene recurso vinculado.',
                style: theme.textTheme.muted,
              ),
              controlAffinity: ListTileControlAffinity.leading,
              dense: true,
              contentPadding: EdgeInsets.zero,
            ),
          ],
          const SizedBox(height: 12),
          AppButton.primary(
            text: 'Agregar item',
            icon: HugeIcons.strokeRoundedAdd01,
            isLoading: _addingItem,
            onPressed: _addingItem ? null : _addItem,
          ),
          const SizedBox(height: 12),
          if (_items.isEmpty)
            Text('Sin items todavía.', style: theme.textTheme.muted)
          else
            Column(
              children: _items.take(20).map((it) {
                final name = (it['name'] ?? '').toString();
                final qty = (it['quantity'] ?? '').toString();
                final unitPrice = (it['unit_price'] ?? '').toString();
                final linked = it['resource_id'] != null;
                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name, style: theme.textTheme.p),
                            Text(
                              'qty: $qty  ·  precio: $unitPrice',
                              style: theme.textTheme.small,
                            ),
                          ],
                        ),
                      ),
                      linked
                          ? AppBadge.secondary('Vinculado')
                          : AppBadge.outline('Sin vínculo'),
                    ],
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }
}
