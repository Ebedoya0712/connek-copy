import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/api_config.dart';
import '../../../core/theme/app_tokens.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class ClientInvoicePdfPage extends StatefulWidget {
  final String quoteId;
  const ClientInvoicePdfPage({super.key, required this.quoteId});

  @override
  State<ClientInvoicePdfPage> createState() => _ClientInvoicePdfPageState();
}

class _ClientInvoicePdfPageState extends State<ClientInvoicePdfPage> {
  bool _opened = false;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _openPdf();
  }

  Future<void> _openPdf() async {
    setState(() { _loading = true; _error = null; });
    try {
      final url = Uri.parse('${ApiConfig.baseUrl}/quotes/${widget.quoteId}/pdf');
      final ok = await launchUrl(url, mode: LaunchMode.externalApplication);
      if (mounted) setState(() { _opened = ok; _loading = false; });
    } catch (e) {
      if (mounted) setState(() { _loading = false; _error = e.toString(); });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = Theme.of(context).scaffoldBackgroundColor;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;
    final subtle = isDark ? CkColors.white54 : CkColors.black38;

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        elevation: 0,
        leading: IconButton(
          icon: Icon(HugeIcons.strokeRoundedArrowLeft01, color: textColor),
          onPressed: () => context.pop(),
        ),
        title: Text(
          'Factura',
          style: TextStyle(
            fontSize: 17,
            fontWeight: FontWeight.w600,
            color: textColor,
          ),
        ),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: _loading
              ? Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const CircularProgressIndicator(),
                    const SizedBox(height: 20),
                    Text(
                      'Abriendo factura...',
                      style: TextStyle(fontSize: 15, color: subtle),
                    ),
                  ],
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _error != null
                          ? HugeIcons.strokeRoundedAlert01
                          : HugeIcons.strokeRoundedCheckmarkCircle01,
                      size: 56,
                      color: _error != null
                          ? CkColors.error500
                          : CkColors.info500,
                    ),
                    const SizedBox(height: 16),
                    Text(
                      _error != null
                          ? 'No se pudo abrir la factura'
                          : _opened
                              ? 'Factura abierta'
                              : 'No se pudo abrir',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: textColor,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      _error != null
                          ? 'Verifica tu conexión e intenta de nuevo.'
                          : 'La factura se abrió en tu navegador.',
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: subtle),
                    ),
                    const SizedBox(height: 28),
                    // Retry / download again button
                    GestureDetector(
                      onTap: _openPdf,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 24, vertical: 12),
                        decoration: BoxDecoration(
                          color: CkColors.info500,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              HugeIcons.strokeRoundedDownload01,
                              size: 18,
                              color: CkColors.neutral0,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              _error != null
                                  ? 'Reintentar'
                                  : 'Abrir de nuevo',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: CkColors.neutral0,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => context.pop(),
                      child: Text(
                        'Volver',
                        style: TextStyle(
                          fontSize: 14,
                          color: subtle,
                        ),
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
