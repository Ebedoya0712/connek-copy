import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:hugeicons/hugeicons.dart';
import 'package:intl/intl.dart';

import 'package:connek_frontend/features/sell/presentation/providers/business_provider.dart';
import 'package:connek_frontend/features/sell/presentation/views/finances/material_invoice_details_sheet.dart';
import '../widgets/material_invoice_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class OfficeOcrHubPage extends ConsumerStatefulWidget {
  const OfficeOcrHubPage({super.key});

  @override
  ConsumerState<OfficeOcrHubPage> createState() => _OfficeOcrHubPageState();
}

class _OfficeOcrHubPageState extends ConsumerState<OfficeOcrHubPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.05).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  void _openScanSupplierInvoice(int businessId) {
    final repo = ref.read(businessRepositoryProvider);
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      backgroundColor: Colors.transparent,
      builder: (_) => MaterialInvoiceSheet(
        businessId: businessId,
        repo: repo,
        resources: const [],
      ),
    ).then((_) {
      // Refresh the dashboard data after scanning
      ref.invalidate(businessProvider);
    });
  }

  void _viewInvoiceDetails(Map<String, dynamic> inv) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      backgroundColor: Colors.transparent,
      builder: (_) => FractionallySizedBox(
        heightFactor: 0.95,
        child: MaterialInvoiceDetailsSheet(invoice: inv),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessDataAsync = ref.watch(businessProvider);

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: businessDataAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (err, _) => Center(child: Text('Error: $err')),
        data: (data) {
          final businessId = data.businessProfile?['id'] as int?;
          final materialInvoices = data.materialInvoices ?? [];

          // Calculate total expenses for the current month
          final now = DateTime.now();
          double monthlyTotal = 0;
          for (final inv in materialInvoices) {
            final dateStr = inv['invoice_date'] ?? inv['created_at'];
            final date = dateStr != null ? DateTime.tryParse(dateStr.toString()) : null;
            if (date != null && date.month == now.month && date.year == now.year) {
              final cents = (inv['total_amount_cents'] ?? inv['amount_cents'] as num?)?.toInt() ?? 0;
              monthlyTotal += (cents / 100.0);
            }
          }

          final fmtCurrency = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const SizedBox(height: 10),
                      // Premium Hero Banner
                      _buildHeroBanner(
                        isDark: isDark,
                        businessId: businessId,
                        monthlyTotal: fmtCurrency.format(monthlyTotal),
                      ),
                      const SizedBox(height: 32),
                      
                      // History Header
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            'Historial de Facturas',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: isDark ? CkColors.neutral0 : CkColors.black87,
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isDark ? CkColors.white10 : CkColors.neutral200,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Text(
                              '${materialInvoices.length} docs',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: isDark ? CkColors.white70 : CkColors.neutral700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 16),
                    ],
                  ),
                ),
              ),

              // Invoice Grid / List
              if (materialInvoices.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          HugeIcons.strokeRoundedCamera01,
                          size: 64,
                          color: isDark ? CkColors.white24 : CkColors.neutral300,
                        ),
                        const SizedBox(height: 16),
                        Text(
                          'No hay facturas escaneadas',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: isDark ? CkColors.white54 : CkColors.neutral600,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Toca el botón Escanear Nueva Factura\npara registrar tu primer gasto usando IA.',
                          textAlign: TextAlign.center,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            color: isDark ? CkColors.white38 : CkColors.neutral500,
                          ),
                        ),
                        const SizedBox(height: 60), // Space for fab/bottom
                      ],
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final inv = materialInvoices[index];
                        return _buildInvoiceCard(inv, isDark);
                      },
                      childCount: materialInvoices.length,
                    ),
                  ),
                ),
              
              const SliverToBoxAdapter(child: SizedBox(height: 40)),
            ],
          );
        },
      ),
    );
  }

  Widget _buildHeroBanner({required bool isDark, required int? businessId, required String monthlyTotal}) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: isDark 
              ? [CkColors.neutral800, CkColors.neutral900]
              : [CkColors.primary100, CkColors.primary200],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        boxShadow: [
          BoxShadow(
            color: isDark ? CkColors.black26 : CkColors.primary400.withValues(alpha: 0.3),
            blurRadius: 20,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Background abstract shapes
          Positioned(
            right: -20,
            top: -20,
            child: Container(
              width: 150,
              height: 150,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CkColors.secondary500.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            left: -30,
            bottom: -30,
            child: Container(
              width: 120,
              height: 120,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    CkColors.info500.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),
          
          // Content
          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: isDark ? CkColors.white10 : CkColors.white54,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: isDark ? CkColors.white24 : CkColors.neutral0, width: 1),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(HugeIcons.strokeRoundedSparkles, size: 14, color: isDark ? CkColors.secondary400 : CkColors.primary500),
                          const SizedBox(width: 6),
                          Text(
                            'Inteligencia Documental',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isDark ? CkColors.secondary400 : CkColors.primary500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Gastos del Mes',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            color: isDark ? CkColors.white54 : CkColors.black54,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Text(
                          monthlyTotal,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                            color: isDark ? CkColors.neutral0 : CkColors.black87,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Text(
                  'Escanea recibos y\nfacturas al instante',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 24,
                    fontWeight: FontWeight.w800,
                    height: 1.1,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'Nuestra IA extrae proveedores, montos e items automáticamente.',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 13,
                    color: isDark ? CkColors.white70 : CkColors.black54,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 28),
                
                // Scan Button
                ScaleTransition(
                  scale: _pulseAnimation,
                  child: Container(
                    decoration: BoxDecoration(
                      boxShadow: [
                        BoxShadow(
                          color: CkColors.primary500.withValues(alpha: 0.4),
                          blurRadius: 16,
                          offset: const Offset(0, 8),
                        )
                      ],
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: ElevatedButton(
                      onPressed: businessId != null ? () => _openScanSupplierInvoice(businessId) : null,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: CkColors.primary500,
                        foregroundColor: CkColors.neutral0,
                        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        elevation: 0,
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          const Icon(HugeIcons.strokeRoundedCamera01, size: 22),
                          const SizedBox(width: 10),
                          Text(
                            'Escanear Nueva Factura',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 16,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildInvoiceCard(Map<String, dynamic> inv, bool isDark) {
    final supplierName = inv['supplier_name']?.toString() ?? 'Proveedor';
    final invoiceNumber = inv['invoice_number']?.toString() ?? 'N/A';
    
    double parsedAmount = 0.0;
    if (inv['total_amount_cents'] != null) {
      parsedAmount = (inv['total_amount_cents'] as num).toDouble() / 100.0;
    } else if (inv['amount_cents'] != null) {
      parsedAmount = (inv['amount_cents'] as num).toDouble() / 100.0;
    }
    
    final currency = inv['currency']?.toString() ?? 'USD';
    final amountFormatted = NumberFormat.currency(
      symbol: '\$',
      decimalDigits: 2,
    ).format(parsedAmount);

    DateTime? invoiceDate;
    final rawDateStr = inv['invoice_date'] ?? inv['created_at'];
    if (rawDateStr != null) {
      invoiceDate = DateTime.tryParse(rawDateStr.toString());
    }
    final dateFormatted = invoiceDate != null
        ? DateFormat('dd MMM yyyy').format(invoiceDate)
        : '—';

    return GestureDetector(
      onTap: () => _viewInvoiceDetails(inv),
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isDark ? CkBnk.bnk1 : CkColors.neutral0,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isDark ? CkColors.white10 : CkColors.neutral200!,
          ),
          boxShadow: [
            if (!isDark)
              BoxShadow(
                color: CkColors.neutral1000.withValues(alpha: 0.02),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
          ],
        ),
        child: Row(
          children: [
            // Icon
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isDark ? CkBnk.bnk2 : CkColors.neutral100,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: Icon(
                  HugeIcons.strokeRoundedReceiptDollar,
                  color: isDark ? CkColors.white70 : CkColors.neutral700,
                  size: 24,
                ),
              ),
            ),
            const SizedBox(width: 16),
            
            // Details
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    supplierName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: isDark ? CkColors.neutral0 : CkColors.black87,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    children: [
                      Text(
                        dateFormatted,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: isDark ? CkColors.white54 : CkColors.black54,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 4,
                        height: 4,
                        decoration: BoxDecoration(
                          color: isDark ? CkColors.white24 : CkColors.black26,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '#$invoiceNumber',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: isDark ? CkColors.white54 : CkColors.black54,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            
            // Amount
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  amountFormatted,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  currency,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? CkColors.white38 : CkColors.black38,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
