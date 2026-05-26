import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../../../core/ui/componentes/widgets/pdf_preview_page.dart';
import '../providers/business_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';
import 'package:connek_frontend/core/ui/animations/animations.dart';

/// Shows a bottom sheet letting the owner generate a summary PDF report.
void showBusinessReportsSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const _BusinessReportsSheet(),
  );
}

class _BusinessReportsSheet extends ConsumerStatefulWidget {
  const _BusinessReportsSheet();

  @override
  ConsumerState<_BusinessReportsSheet> createState() =>
      _BusinessReportsSheetState();
}

class _BusinessReportsSheetState extends ConsumerState<_BusinessReportsSheet> {
  bool _generating = false;

  Future<void> _generateReport() async {
    setState(() => _generating = true);
    try {
      final data = ref.read(businessProvider).value;
      if (data == null) {
        _snack('No se pudo cargar la información del negocio.');
        return;
      }

      final profile = data.businessProfile;
      final businessName = profile?['name'] ?? 'Mi Negocio';
      final quotes = data.quotes;
      final clients = data.clients;

      // ── Revenue summary ──────────────────────────────────────────────────
      final paidStatuses = {'paid', 'sent', 'accepted'};
      double totalRevenueCents = 0;
      int paidCount = 0;
      for (final q in quotes) {
        final status = (q['status'] as String? ?? '').toLowerCase();
        if (paidStatuses.contains(status)) {
          totalRevenueCents += (q['amountCents'] as num? ?? 0).toDouble();
          paidCount++;
        }
      }
      final totalRevenue = totalRevenueCents / 100;

      // ── Top 5 clients by booking count ───────────────────────────────────
      final clientBookings = <String, int>{};
      for (final q in quotes) {
        final clientId =
            (q['client_id'] ?? q['lead_id'] ?? 'unknown').toString();
        final clientName = q['client_name'] as String? ??
            clients
                .firstWhere(
                  (c) => c['id'].toString() == clientId,
                  orElse: () => {},
                )
                .cast<String, dynamic>()['name'] as String? ??
            'Cliente $clientId';
        clientBookings[clientName] = (clientBookings[clientName] ?? 0) + 1;
      }
      final topClients = clientBookings.entries.toList()
        ..sort((a, b) => b.value.compareTo(a.value));
      final top5 = topClients.take(5).toList();

      // ── Bookings by month (last 3 months) ─────────────────────────────
      final now = DateTime.now();
      final monthlyData = <String, int>{};
      for (var i = 2; i >= 0; i--) {
        final month = DateTime(now.year, now.month - i, 1);
        final key = '${month.year}-${month.month.toString().padLeft(2, '0')}';
        monthlyData[key] = 0;
      }
      for (final q in quotes) {
        final raw = q['created_at'] as String?;
        if (raw == null) continue;
        final dt = DateTime.tryParse(raw);
        if (dt == null) continue;
        final key = '${dt.year}-${dt.month.toString().padLeft(2, '0')}';
        if (monthlyData.containsKey(key)) {
          monthlyData[key] = (monthlyData[key] ?? 0) + 1;
        }
      }

      final pdfBytes = await _buildPdf(
        businessName: businessName,
        totalRevenue: totalRevenue,
        paidCount: paidCount,
        top5Clients: top5,
        monthlyData: monthlyData,
        generatedAt: now,
      );

      if (!mounted) return;
      Navigator.pop(context);
      // Push at the ROOT navigator so the preview covers the global
      // AppLayout chrome (floating header + pill menu). With the inner
      // shell navigator, those layers were overlapping the PDF and you
      // could see "Resumen" + the connek logo bleed through the report
      // header.
      Navigator.of(context, rootNavigator: true).push(
        MaterialPageRoute(
          fullscreenDialog: true,
          builder: (_) => PdfPreviewPage(
            pdfBytes: pdfBytes,
            title: 'Reporte — $businessName',
          ),
        ),
      );
    } catch (e) {
      _snack('Error al generar reporte: $e');
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      decoration: BoxDecoration(
        color: isDark ? CkBnk.bnk2 : CkColors.neutral0,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
      ),
      padding: EdgeInsets.fromLTRB(
          24, 16, 24, MediaQuery.of(context).viewInsets.bottom + 32),
      child: CkPageEntry(
        child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Handle
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: CkColors.neutral500.withValues(alpha: 0.3),
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Exportar Reporte',
            style: theme.textTheme.titleLarge
                ?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          Text(
            'Genera un resumen PDF con ingresos, clientes destacados y actividad por mes.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 24),
          CkStaggerItem(
            index: 0,
            child: _InfoRow(
              icon: HugeIcons.strokeRoundedMoney01,
              label: 'Ingresos totales (cotizaciones enviadas/pagadas)',
            ),
          ),
          const SizedBox(height: 8),
          CkStaggerItem(
            index: 1,
            child: _InfoRow(
              icon: HugeIcons.strokeRoundedUserGroup,
              label: 'Top 5 clientes por actividad',
            ),
          ),
          const SizedBox(height: 8),
          CkStaggerItem(
            index: 2,
            child: _InfoRow(
              icon: HugeIcons.strokeRoundedBarChart,
              label: 'Cotizaciones por mes (últimos 3 meses)',
            ),
          ),
          const SizedBox(height: 28),
          SizedBox(
            width: double.infinity,
            child: CkPressable(
              onTap: _generating ? null : _generateReport,
              pressedScale: 0.97,
              child: ElevatedButton.icon(
                onPressed: _generating ? null : _generateReport,
                icon: _generating
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                            strokeWidth: 2, color: CkColors.neutral0),
                      )
                    : const Icon(HugeIcons.strokeRoundedFile01),
                label: Text(_generating ? 'Generando…' : 'Generar PDF'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: CkColors.primary500,
                  foregroundColor: CkColors.neutral0,
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14)),
                ),
              ),
            ),
          ),
        ],
      ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  const _InfoRow({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: CkColors.primary500),
        const SizedBox(width: 10),
        Expanded(
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
      ],
    );
  }
}

// ── PDF builder ───────────────────────────────────────────────────────────────

Future<Uint8List> _buildPdf({
  required String businessName,
  required double totalRevenue,
  required int paidCount,
  required List<MapEntry<String, int>> top5Clients,
  required Map<String, int> monthlyData,
  required DateTime generatedAt,
}) async {
  final pdf = pw.Document();

  final headerColor = PdfColor.fromHex('#6366F1');
  final subtitleColor = PdfColor.fromHex('#64748B');
  final rowOdd = PdfColor.fromHex('#F8FAFC');
  final rowEven = PdfColors.white;

  pdf.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(40),
      build: (context) => [
        // Header
        pw.Container(
          padding: const pw.EdgeInsets.all(16),
          decoration: pw.BoxDecoration(
            color: headerColor,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
          ),
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                businessName,
                style: pw.TextStyle(
                  color: PdfColors.white,
                  fontSize: 22,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Reporte de Actividad',
                style: pw.TextStyle(
                  color: const PdfColor(1, 1, 1, 0.75),
                  fontSize: 13,
                ),
              ),
              pw.SizedBox(height: 4),
              pw.Text(
                'Generado: ${generatedAt.day}/${generatedAt.month}/${generatedAt.year}',
                style: pw.TextStyle(
                  color: const PdfColor(1, 1, 1, 0.75),
                  fontSize: 11,
                ),
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 24),

        // Revenue summary
        _pdfSectionTitle('Ingresos'),
        pw.SizedBox(height: 8),
        pw.Container(
          padding: const pw.EdgeInsets.all(14),
          decoration: pw.BoxDecoration(
            color: rowOdd,
            borderRadius: const pw.BorderRadius.all(pw.Radius.circular(6)),
          ),
          child: pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text('Total Ingresos',
                      style: pw.TextStyle(
                          fontSize: 11, color: subtitleColor)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '\$${totalRevenue.toStringAsFixed(2)}',
                    style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: headerColor),
                  ),
                ],
              ),
              pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.end,
                children: [
                  pw.Text('Cotizaciones',
                      style: pw.TextStyle(
                          fontSize: 11, color: subtitleColor)),
                  pw.SizedBox(height: 4),
                  pw.Text(
                    '$paidCount',
                    style: pw.TextStyle(
                        fontSize: 20,
                        fontWeight: pw.FontWeight.bold,
                        color: headerColor),
                  ),
                ],
              ),
            ],
          ),
        ),
        pw.SizedBox(height: 20),

        // Top clients
        _pdfSectionTitle('Top Clientes'),
        pw.SizedBox(height: 8),
        if (top5Clients.isEmpty)
          pw.Text('Sin datos de clientes.',
              style: pw.TextStyle(color: subtitleColor, fontSize: 12))
        else
          pw.Table(
            border: pw.TableBorder.all(
                color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
            columnWidths: {
              0: const pw.FlexColumnWidth(3),
              1: const pw.FlexColumnWidth(1),
            },
            children: [
              pw.TableRow(
                decoration: pw.BoxDecoration(color: headerColor),
                children: [
                  _pdfTableHeader('Cliente'),
                  _pdfTableHeader('Cotizaciones'),
                ],
              ),
              ...top5Clients.asMap().entries.map((e) {
                final bg = e.key.isOdd ? rowEven : rowOdd;
                return pw.TableRow(
                  decoration: pw.BoxDecoration(color: bg),
                  children: [
                    _pdfTableCell(e.value.key),
                    _pdfTableCell(e.value.value.toString()),
                  ],
                );
              }),
            ],
          ),
        pw.SizedBox(height: 20),

        // Monthly activity
        _pdfSectionTitle('Actividad Mensual (últimos 3 meses)'),
        pw.SizedBox(height: 8),
        pw.Table(
          border: pw.TableBorder.all(
              color: PdfColor.fromHex('#E2E8F0'), width: 0.5),
          columnWidths: {
            0: const pw.FlexColumnWidth(2),
            1: const pw.FlexColumnWidth(1),
          },
          children: [
            pw.TableRow(
              decoration: pw.BoxDecoration(color: headerColor),
              children: [
                _pdfTableHeader('Mes'),
                _pdfTableHeader('Cotizaciones'),
              ],
            ),
            ...monthlyData.entries.toList().asMap().entries.map((e) {
              final bg = e.key.isOdd ? rowEven : rowOdd;
              return pw.TableRow(
                decoration: pw.BoxDecoration(color: bg),
                children: [
                  _pdfTableCell(e.value.key),
                  _pdfTableCell(e.value.value.toString()),
                ],
              );
            }),
          ],
        ),
        pw.SizedBox(height: 32),

        // Footer
        pw.Divider(color: PdfColor.fromHex('#E2E8F0')),
        pw.SizedBox(height: 8),
        pw.Text(
          'Este reporte fue generado automáticamente por Connek.',
          style: pw.TextStyle(fontSize: 10, color: subtitleColor),
          textAlign: pw.TextAlign.center,
        ),
      ],
    ),
  );

  return pdf.save();
}

pw.Widget _pdfSectionTitle(String title) {
  return pw.Text(
    title,
    style: pw.TextStyle(
      fontSize: 14,
      fontWeight: pw.FontWeight.bold,
      color: PdfColor.fromHex('#0D1B2A'),
    ),
  );
}

pw.Widget _pdfTableHeader(String text) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: pw.Text(
      text,
      style: pw.TextStyle(
        color: PdfColors.white,
        fontSize: 11,
        fontWeight: pw.FontWeight.bold,
      ),
    ),
  );
}

pw.Widget _pdfTableCell(String text) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(horizontal: 10, vertical: 6),
    child: pw.Text(text, style: const pw.TextStyle(fontSize: 11)),
  );
}
