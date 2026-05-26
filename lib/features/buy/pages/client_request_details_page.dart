import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:intl/intl.dart';
import '../../../core/theme/app_tokens.dart';
import '../models/service_request_model.dart';
import '../providers/client_requests_provider.dart';
import '../services/client_requests_service.dart';
import '../../../core/services/wallet_service.dart';
import '../../settings/providers/profile_provider.dart';
import '../providers/wallet_provider.dart';
import '../../../core/theme/locale_provider.dart';
import '../../../core/ui/componentes/widgets/app_dialog.dart';
import '../../../core/utils/display.dart';
import '../../../core/ui/componentes/widgets/file_upload_widget.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dart:convert';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

final _clientRequestDetailsProvider =
    FutureProvider.family<ServiceRequest?, int>((ref, requestId) async {
      final service = ref.read(clientRequestsServiceProvider);
      return service.fetchRequestDetails(requestId);
    });

class ClientRequestDetailsPage extends ConsumerStatefulWidget {
  final ServiceRequest request;
  final bool inSheet;

  const ClientRequestDetailsPage({super.key, required this.request, this.inSheet = false});

  @override
  ConsumerState<ClientRequestDetailsPage> createState() =>
      _ClientRequestDetailsPageState();
}

class _ClientRequestDetailsPageState
    extends ConsumerState<ClientRequestDetailsPage> {
  bool _isActing = false;
  final _supabase = Supabase.instance.client;

  @override
  void initState() {
    super.initState();
    Future.microtask(() => ref.invalidate(_clientRequestDetailsProvider(widget.request.id)));
  }

  /// After a file is uploaded, append its filename to the DB `files` column.
  Future<void> _syncFilesToDb(int requestId, List<PickedFileData> files) async {
    // Only care about newly uploaded files
    final newUploaded = files.where((f) => f.isUploaded).toList();
    if (newUploaded.isEmpty) return;

    try {
      final row = await _supabase
          .from('requests')
          .select('files')
          .eq('id', requestId)
          .maybeSingle();

      List<String> existing = [];
      if (row != null && row['files'] != null) {
        final raw = row['files'];
        if (raw is List) {
          existing = raw.map((e) => e.toString()).toList();
        } else if (raw is String && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            existing = decoded.map((e) => e.toString()).toList();
          }
        }
      }

      // Extract just the filename from the uploaded URL path
      for (final f in newUploaded) {
        final url = f.uploadedUrl!;
        final filename = Uri.parse(url).pathSegments.last;
        if (!existing.contains(filename)) {
          existing.add(filename);
        }
      }

      await _supabase
          .from('requests')
          .update({'files': jsonEncode(existing)})
          .eq('id', requestId);
    } catch (e) {
      debugPrint('_syncFilesToDb error: $e');
    }
  }

  /// Remove a file from storage and from the DB `files` column.
  Future<void> _removeFileFromDb(ServiceRequest request, String url) async {
    try {
      // Extract storage path from full URL
      final uri = Uri.parse(url);
      final segments = uri.pathSegments;
      // URL: .../storage/v1/object/public/client/{path...}
      final bucketIndex = segments.indexOf('client');
      if (bucketIndex < 0) return;
      final storagePath = segments.sublist(bucketIndex + 1).join('/');
      final filename = segments.last;

      // Delete from storage
      await _supabase.storage.from('client').remove([storagePath]);

      // Update DB
      final row = await _supabase
          .from('requests')
          .select('files')
          .eq('id', request.id)
          .maybeSingle();

      List<String> existing = [];
      if (row != null && row['files'] != null) {
        final raw = row['files'];
        if (raw is List) {
          existing = raw.map((e) => e.toString()).toList();
        } else if (raw is String && raw.isNotEmpty) {
          final decoded = jsonDecode(raw);
          if (decoded is List) {
            existing = decoded.map((e) => e.toString()).toList();
          }
        }
      }

      existing.remove(filename);

      await _supabase
          .from('requests')
          .update({'files': jsonEncode(existing)})
          .eq('id', request.id);
    } catch (e) {
      debugPrint('_removeFileFromDb error: $e');
    }
  }

  Future<void> _accept(Quote q, Map<String, String> t) async {
    setState(() => _isActing = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final ok = await service.acceptProposal(q.id);
      if (!mounted) return;
      if (ok) {
        try {
          final profileState = ref.read(profileProvider);
          final clientId = profileState.value?.id;
          if (clientId != null && q.businessId != null) {
            final walletService = ref.read(walletServiceProvider);
            final methods = await walletService.getPaymentMethods(
              clientId: clientId,
            );

            final typedMethods = methods
                .whereType<Map>()
                .map((m) => Map<String, dynamic>.from(m))
                .toList();

            final defaultMethod = typedMethods.firstWhere(
              (m) => m['default_method'] == true,
              orElse: () => typedMethods.isNotEmpty ? typedMethods.first : {},
            );

            final paymentMethodId = defaultMethod['id'] as int?;

            if (paymentMethodId != null) {
              await walletService.chargePurchase(
                clientId: clientId,
                businessId: q.businessId!,
                serviceId: q.serviceId,
                amountCents: (q.amount * 100).round(),
                paymentMethodId: paymentMethodId,
                description: q.description.isNotEmpty
                    ? q.description
                    : (t['request_detail_service_purchase'] ?? 'Service purchase'),
              );

              ref.invalidate(walletProvider);
            } else {
              if (!mounted) return;
              showAppDialog(
                context: context,
                title: t['request_detail_accepted_title'] ?? 'Offer Accepted',
                description: t['request_detail_accepted_no_payment'] ??
                    'Offer accepted, but no payment method found. Add one in your Wallet.',
                icon: HugeIcons.strokeRoundedAlert01,
              );
            }
          }
        } catch (e) {
          if (!mounted) return;
          showAppDialog(
            context: context,
            title: t['request_detail_accepted_title'] ?? 'Offer Accepted',
            description: '${t['request_detail_accepted_payment_failed'] ?? 'Offer accepted, but payment failed'}: $e',
            icon: HugeIcons.strokeRoundedAlert01,
          );
        }

        ref.invalidate(clientRequestsProvider);
        ref.invalidate(clientQuotesProvider);
        ref.invalidate(_clientRequestDetailsProvider(widget.request.id));

        if (!mounted) return;
        showAppDialog(
          context: context,
          title: t['request_detail_accepted_title'] ?? 'Offer Accepted',
          description: t['request_detail_accepted'] ?? 'The offer has been accepted successfully.',
          icon: HugeIcons.strokeRoundedCheckmarkCircle01,
        );
      } else {
        showAppDialog(
          context: context,
          title: t['error'] ?? 'Error',
          description: t['request_detail_accept_failed'] ?? 'Could not accept the offer.',
          icon: HugeIcons.strokeRoundedAlert01,
          destructive: true,
        );
      }
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _decline(Quote q, Map<String, String> t) async {
    setState(() => _isActing = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final ok = await service.declineProposal(q.id);
      if (!mounted) return;
      if (ok) {
        ref.invalidate(clientRequestsProvider);
        ref.invalidate(clientQuotesProvider);
        ref.invalidate(_clientRequestDetailsProvider(widget.request.id));

        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(t['request_detail_declined'] ?? 'Offer declined.'),
          ),
        );
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t['request_detail_decline_failed'] ?? 'Could not decline the offer.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  Future<void> _completeRequest(int requestId, Map<String, String> t) async {
    setState(() => _isActing = true);
    try {
      final service = ref.read(clientRequestsServiceProvider);
      final ok = await service.completeRequest(requestId);
      if (!mounted) return;
      if (ok) {
        ref.invalidate(clientRequestsProvider);
        ref.invalidate(clientQuotesProvider);
        ref.invalidate(_clientRequestDetailsProvider(widget.request.id));
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t['request_detail_completed'] ?? 'Request completed.',
            ),
            backgroundColor: CkColors.success500,
          ),
        );
      } else {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t['request_detail_complete_failed'] ?? 'Could not complete the request.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  void _confirmDelete(ServiceRequest request, Map<String, dynamic> t) {
    showAppDialog(
      context: context,
      title: t['request_delete_title'] ?? 'Delete Request',
      description: t['request_delete_description'] ??
          'This will permanently delete this request. This action cannot be undone.',
      okText: t['request_delete_confirm'] ?? 'Delete',
      cancelText: t['request_delete_cancel'] ?? 'Cancel',
      destructive: true,
      icon: HugeIcons.strokeRoundedDelete01,
      okCallback: () async {
        final service = ref.read(clientRequestsServiceProvider);
        final success = await service.deleteRequest(request.id);
        if (!mounted) return;
        if (success) {
          ref.invalidate(clientRequestsProvider);
          ref.invalidate(clientQuotesProvider);
          Navigator.of(context).pop(); // close the sheet
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(t['request_deleted'] ?? 'Request deleted.'),
            ),
          );
        } else {
          ScaffoldMessenger.maybeOf(context)?.showSnackBar(
            SnackBar(
              content: Text(
                t['request_delete_error'] ?? 'Could not delete request.',
              ),
            ),
          );
        }
      },
    );
  }

  Future<void> _payQuote(Quote q, Map<String, String> t) async {
    setState(() => _isActing = true);
    try {
      final profileState = ref.read(profileProvider);
      final clientId = profileState.value?.id;
      if (clientId == null || q.businessId == null) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t['request_detail_pay_error'] ?? 'Missing account information.',
            ),
          ),
        );
        return;
      }

      final walletService = ref.read(walletServiceProvider);
      final methods = await walletService.getPaymentMethods(clientId: clientId);
      final typedMethods = methods
          .whereType<Map>()
          .map((m) => Map<String, dynamic>.from(m))
          .toList();

      final defaultMethod = typedMethods.firstWhere(
        (m) => m['default_method'] == true,
        orElse: () => typedMethods.isNotEmpty ? typedMethods.first : {},
      );

      final paymentMethodId = defaultMethod['id'] as int?;

      if (paymentMethodId == null) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          SnackBar(
            content: Text(
              t['request_detail_no_payment_method'] ??
                  'No payment method found. Add one in your Wallet.',
            ),
          ),
        );
        return;
      }

      await walletService.chargePurchase(
        clientId: clientId,
        businessId: q.businessId!,
        serviceId: q.serviceId,
        amountCents: (q.amount * 100).round(),
        paymentMethodId: paymentMethodId,
        description: q.description.isNotEmpty
            ? q.description
            : (t['request_detail_service_purchase'] ?? 'Service purchase'),
      );

      ref.invalidate(walletProvider);
      ref.invalidate(clientRequestsProvider);
      ref.invalidate(clientQuotesProvider);
      ref.invalidate(_clientRequestDetailsProvider(widget.request.id));

      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(t['request_detail_payment_success'] ?? 'Payment successful.'),
          backgroundColor: CkColors.success500,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            '${t['request_detail_payment_failed'] ?? 'Payment failed'}: $e',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final t = ref.watch(translationProvider).valueOrNull ?? const {};
    // Get quotes from the dedicated quotes provider
    final allQuotes = ref.watch(clientQuotesProvider).valueOrNull ?? [];
    final detailsAsync = ref.watch(
      _clientRequestDetailsProvider(widget.request.id),
    );

    final bgColor = theme.scaffoldBackgroundColor;

    final body = Stack(
        children: [
          // Background Mesh Accents (Ultra-Premium touch)
          Positioned(
            top: -100,
            left: -50,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: CkColors.info500.withValues(alpha: isDark ? 0.06 : 0.03),
              ),
            ),
          ),
          Positioned(
            bottom: -50,
            right: -50,
            child: Container(
              width: 250,
              height: 250,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.primary(context).withValues(alpha: isDark ? 0.04 : 0.02),
              ),
            ),
          ),

          detailsAsync.when(
            data: (req) {
              final request = req ?? widget.request;
          // Use quotes from /quotes/client endpoint, filtered to this request
          // Match by requestId or by leadId (from the request's proposals)
          final proposalLeadIds = request.proposals.map((p) => p.leadId).toSet();
          final quotesForRequest = allQuotes
              .where((q) =>
                  q.requestId == widget.request.id ||
                  proposalLeadIds.contains(q.leadId))
              .toList();
          // Fall back to request.proposals if the quotes provider hasn't loaded yet
          final rawOffers = quotesForRequest.isNotEmpty
              ? quotesForRequest
              : request.proposals;
          final offers = rawOffers
              .where((q) {
                final s = q.status.toLowerCase();
                return s != 'cancelled' && s != 'canceled';
              })
              .toList()
            ..sort((a, b) {
              final aDeclined = a.status.toLowerCase() == 'declined' || a.status.toLowerCase() == 'rejected';
              final bDeclined = b.status.toLowerCase() == 'declined' || b.status.toLowerCase() == 'rejected';
              if (aDeclined && !bDeclined) return 1;
              if (!aDeclined && bDeclined) return -1;
              return 0;
            });
          final isCompleted = request.status.toLowerCase() == 'completed';

          return Column(
            children: [
              if (!widget.inSheet) ...[
                // Spacer top for Scaffold
                const SizedBox(height: 140),
                // Header with BackButton
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Row(
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          color: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral1000.withValues(alpha: 0.03),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: IconButton(
                          icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, size: 18),
                          onPressed: () => Navigator.of(context).pop(),
                          color: AppColors.primary(context),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Text(
                        t['request_detail_job'] ?? 'Job Details',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: AppTypography.textXl,
                          fontWeight: AppTypography.bold,
                          color: AppColors.primary(context),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.only(
                    left: 16,
                    right: 16,
                    top: 20,
                    bottom: 80,
                  ),
                  children: [
                    // ── Job details card ──────────────────────────────────────
                    // ── Job details card (Premium Redesign) ──────────────────
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(24),
                        gradient: LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: isDark
                              ? [
                                  CkColors.neutral0.withValues(alpha: 0.05),
                                  CkColors.neutral0.withValues(alpha: 0.02),
                                ]
                              : [
                                  CkColors.neutral0,
                                  CkColors.neutral0.withValues(alpha: 0.8),
                                ],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: CkColors.neutral1000.withValues(alpha: isDark ? 0.3 : 0.05),
                            blurRadius: 20,
                            offset: const Offset(0, 8),
                          ),
                        ],
                        border: Border.all(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.1)
                              : CkColors.neutral1000.withValues(alpha: 0.05),
                        ),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(24),
                        child: Stack(
                          children: [
                            // Background Accent Blur
                            Positioned(
                              top: -30,
                              right: -30,
                              child: Container(
                                width: 120,
                                height: 120,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: CkColors.info500.withValues(alpha: 0.08),
                                ),
                              ),
                            ),
                            Positioned(
                              bottom: -40,
                              left: -20,
                              child: Container(
                                width: 100,
                                height: 100,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.primary(context).withValues(alpha: 0.05),
                                ),
                              ),
                            ),
                            Padding(
                              padding: const EdgeInsets.all(24),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment: CrossAxisAlignment.center,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: CkColors.info500.withValues(alpha: 0.15),
                                          borderRadius: BorderRadius.circular(16),
                                          boxShadow: [
                                            BoxShadow(
                                              color: CkColors.info500.withValues(alpha: 0.2),
                                              blurRadius: 10,
                                              offset: const Offset(0, 4),
                                            ),
                                          ],
                                        ),
                                        child: const Icon(
                                          HugeIcons.strokeRoundedBriefcase01,
                                          size: 22,
                                          color: CkColors.info500,
                                        ),
                                      ),
                                      const SizedBox(width: 16),
                                      Expanded(
                                        child: Text(
                                          request.title.isNotEmpty ? request.title : (t['request_detail_job'] ?? 'Job'),
                                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                            fontSize: 20,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.primary(context),
                                            height: 1.2,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 20),
                                  Text(
                                    request.message,
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 14,
                                      height: 1.6,
                                      color: AppColors.primary(context).withValues(alpha: 0.8),
                                    ),
                                  ),
                                  if (!isCompleted) ...[
                                    const SizedBox(height: 16),
                                    FileUploadWidget(
                                      mediaOnly: true,
                                      maxFiles: 5,
                                      bucket: 'client',
                                      pathPrefix: request.oboBusinessId != null
                                          ? '${request.clientId}/business/${request.oboBusinessId}/requests/${request.id}'
                                          : '${request.clientId}/requests/${request.id}',
                                      autoUpload: true,
                                      initialUrls: request.fileUrls
                                          .map((f) => request.resolveFileUrl(f))
                                          .toList(),
                                      onChanged: (files) => _syncFilesToDb(request.id, files),
                                      onRemoveUrl: (url) => _removeFileFromDb(request, url),
                                    ),
                                  ],
                                  const SizedBox(height: 24),
                                  Row(
                                    children: [
                                      _buildBetterBadge(
                                        label: request.status.toUpperCase(),
                                        color: CkColors.info500,
                                        iconSize: 6,
                                        isDark: isDark,
                                      ),
                                      const SizedBox(width: 12),
                                      _buildBetterBadge(
                                        label: request.amount > 0
                                            ? '${t['request_detail_max_budget'] ?? 'Max:'} \$${request.amount.toStringAsFixed(0)}'
                                            : (t['request_detail_no_budget'] ?? 'No budget'),
                                        color: CkColors.success500,
                                        icon: HugeIcons.strokeRoundedMoney01,
                                        isDark: isDark,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),
                                  Row(
                                    children: [
                                      Icon(
                                        HugeIcons.strokeRoundedCalendar01,
                                        size: 14,
                                        color: AppColors.muted(context),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        '${t['request_detail_created'] ?? 'Created'}: ${DateFormat('d MMM yyyy, h:mm a').format(request.createdAt.toLocal())}',
                                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                          fontSize: 12,
                                          color: AppColors.muted(context),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                // ── Offers section ────────────────────────────────────────
                const SizedBox(height: AppSpacing.px16),
                Row(
                  children: [
                    Text(
                      t['request_detail_offers'] ?? 'Offers',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textLg,
                        fontWeight: AppTypography.bold,
                        color: AppColors.primary(context),
                      ),
                    ),
                    if (offers.isNotEmpty) ...[
                      const SizedBox(width: AppSpacing.px8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.px8,
                          vertical: AppSpacing.px2,
                        ),
                        decoration: BoxDecoration(
                          color: isDark
                              ? CkColors.neutral0.withValues(alpha: 0.08)
                              : CkColors.neutral1000.withValues(alpha: 0.06),
                          borderRadius: BorderRadius.circular(AppRadius.full),
                        ),
                        child: Text(
                          '${offers.length}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: AppTypography.textXs,
                            fontWeight: AppTypography.bold,
                            color: AppColors.muted(context),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: AppSpacing.px10),
                if (offers.isEmpty)
                  _buildEmptyOfferState(context, isDark, t)
                else
                  ...offers.map((q) => _offerTile(theme, q, t)),

                // ── Pay / Mark as completed ───────────────────────────────
                if (!isCompleted) ...[
                  const SizedBox(height: 32),
                  if (offers.any((q) {
                    final s = q.status.toLowerCase();
                    // The client can pay as soon as a business has accepted the
                    // job (or sent a quote). One tap = pay; no need to "accept
                    // the quote" first — paying is the strongest acceptance.
                    return s == 'accepted' ||
                        s == 'pending' ||
                        s == 'sent';
                  }))
                    _PayButton(
                      quote: offers.firstWhere((q) {
                        final s = q.status.toLowerCase();
                        return s == 'accepted' ||
                            s == 'pending' ||
                            s == 'sent';
                      }),
                      isActing: _isActing,
                      onPay: (q) => _payQuote(q, t),
                      t: t,
                    )
                  else
                    // Premium Complete Button
                    GestureDetector(
                      onTap: _isActing ? null : () => _completeRequest(request.id, t),
                      child: Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [CkColors.info500, CkColors.info600],
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                          ),
                          borderRadius: BorderRadius.circular(16),
                          boxShadow: [
                            BoxShadow(
                              color: CkColors.info500.withValues(alpha: 0.3),
                              blurRadius: 12,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Center(
                          child: _isActing
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: CkColors.neutral0,
                                  ),
                                )
                              : Row(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: CkColors.neutral0, size: 20),
                                    const SizedBox(width: 8),
                                    Text(
                                      t['request_detail_mark_completed'] ?? 'Mark as completed',
                                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: CkColors.neutral0,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                ],
                const SizedBox(height: 24),

                // ── Delete request ──────────────────────────────────────
                GestureDetector(
                  onTap: () => _confirmDelete(request, t),
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: CkColors.error500.withValues(alpha: 0.3),
                      ),
                      color: CkColors.error500.withValues(alpha: isDark ? 0.08 : 0.04),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          t['request_delete_title'] ?? 'Delete Request',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: CkColors.error500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),

                const SizedBox(height: 40),
                ],
              ),
            ),
          ]);
        },
        error: (e, s) => Center(child: Text('Error: $e')),
        loading: () => const Center(child: CircularProgressIndicator()),
      ),
    ],
  );

    if (widget.inSheet) {
      return Material(
        color: bgColor,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Center(
              child: Container(
                margin: const EdgeInsets.only(top: 12, bottom: 8),
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: isDark ? CkColors.white24 : CkColors.black26,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 8),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  t['request_detail_job'] ?? 'Job Details',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: isDark ? CkColors.neutral0 : CkColors.black87,
                  ),
                ),
              ),
            ),
            Expanded(child: body),
          ],
        ),
      );
    }

    return Scaffold(
      backgroundColor: bgColor,
      body: body,
    );
}




  Widget _offerTile(ThemeData theme, Quote quote, Map<String, String> t) {
    final isDark = theme.brightness == Brightness.dark;
    final status = quote.status.toLowerCase();
    final isPending = status == 'pending';
    final isAccepted = status == 'accepted';
    final isDeclined = status == 'declined' || status == 'rejected';

    Color statusColor;
    String statusLabel;
    if (isAccepted) {
      statusColor = CkColors.success500;
      statusLabel = t['request_detail_status_accepted'] ?? 'Accepted';
    } else if (isDeclined) {
      statusColor = CkColors.error500;
      statusLabel = t['request_detail_status_declined'] ?? 'Declined';
    } else {
      statusColor = CkColors.warning500;
      statusLabel = t['request_detail_status_pending'] ?? 'Pending';
    }

    return Opacity(
      opacity: isDeclined ? 0.7 : 1.0,
      child: Container(
        margin: const EdgeInsets.only(bottom: 16),
        decoration: BoxDecoration(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral0,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(
            color: isAccepted 
                ? CkColors.success500.withValues(alpha: 0.3)
                : (isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral1000.withValues(alpha: 0.05)),
          ),
          boxShadow: [
            BoxShadow(
              color: CkColors.neutral1000.withValues(alpha: isDark ? 0.2 : 0.05),
              blurRadius: 16,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // TOP SECTION: Header Info
              Padding(
                padding: const EdgeInsets.all(20),
                child: Row(
                  children: [
                    // Avatar with status ring
                    Container(
                      width: 52,
                      height: 52,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: statusColor.withValues(alpha: 0.3), width: 1.5),
                      ),
                      child: CircleAvatar(
                        backgroundColor: isDark ? CkColors.neutral0.withValues(alpha: 0.05) : CkColors.neutral1000.withValues(alpha: 0.05),
                        backgroundImage: quote.businessImageUrl != null ? NetworkImage(quote.businessImageUrl!) : null,
                        child: quote.businessImageUrl == null
                            ? Icon(HugeIcons.strokeRoundedStore01, color: AppColors.muted(context), size: 24)
                            : null,
                      ),
                    ),
                    const SizedBox(width: 14),
                    
                    // Text Info
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            quote.businessName,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 18,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primary(context),
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                statusLabel.toUpperCase(),
                                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                  fontSize: 10,
                                  fontWeight: FontWeight.w900,
                                  color: statusColor,
                                  letterSpacing: 0.8,
                                ),
                              ),
                            ],
                          ),
                          if (isPending && quote.expiring != null) ...[
                            const SizedBox(height: 4),
                            Row(
                              children: [
                                Icon(
                                  HugeIcons.strokeRoundedCalendar01,
                                  size: 11,
                                  color: AppColors.muted(context),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  '${t['expires_on'] ?? 'Expires'} ${formatDisplayDate(quote.expiring!, locale: ref.watch(localeProvider))}',
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 10,
                                    color: AppColors.muted(context),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Amount
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '\$${quote.amount.toStringAsFixed(0)}',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 24,
                            fontWeight: FontWeight.w900,
                            color: isAccepted ? CkColors.success500 : AppColors.primary(context),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // DESCRIPTION
              if (quote.description.trim().isNotEmpty) ...[
                Container(
                  margin: const EdgeInsets.symmetric(horizontal: 16),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.neutral0.withValues(alpha: 0.02) : CkColors.neutral100.withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    quote.description,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: AppColors.primary(context).withValues(alpha: 0.8),
                      height: 1.5,
                    ),
                    maxLines: 6,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(height: 16),
              ],

              // ACTIONS
              if (isPending) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  child: Row(
                    children: [
                      // Decline
                      Expanded(
                        flex: 1,
                        child: TextButton(
                          onPressed: _isActing ? null : () => _decline(quote, t),
                          style: TextButton.styleFrom(
                            foregroundColor: CkColors.neutral500,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: AppColors.outline(context).withValues(alpha: 0.5)),
                            ),
                          ),
                          child: Text(
                            t['request_detail_decline'] ?? 'Decline',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // Accept
                      Expanded(
                        flex: 2,
                        child: Container(
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [CkColors.primary500, CkColors.primary700],
                            ),
                            borderRadius: BorderRadius.circular(14),
                            boxShadow: [
                              BoxShadow(
                                color: CkColors.primary500.withValues(alpha: 0.3),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          child: ElevatedButton(
                            onPressed: _isActing ? null : () => _accept(quote, t),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.transparent,
                              foregroundColor: CkColors.neutral0,
                              shadowColor: Colors.transparent,
                              padding: const EdgeInsets.symmetric(vertical: 14),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            child: _isActing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.5,
                                      color: CkColors.neutral0,
                                    ),
                                  )
                                : Text(
                                    t['request_detail_accept'] ?? 'Accept',
                                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                      fontSize: 14,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );

  }

  Widget _buildEmptyOfferState(BuildContext context, bool isDark, Map<String, String> t) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 24),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withValues(alpha: 0.03) : CkColors.neutral1000.withValues(alpha: 0.02),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(
          color: isDark ? CkColors.neutral0.withValues(alpha: 0.08) : CkColors.neutral1000.withValues(alpha: 0.05),
        ),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: CkColors.info500.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              HugeIcons.strokeRoundedHourglass,
              size: 40,
              color: CkColors.info500,
            ),
          ),
          const SizedBox(height: 24),
          Text(
            t['request_detail_waiting_offers'] ?? 'Waiting for offers...',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: AppColors.primary(context),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            t['request_detail_no_offers_subtitle'] ?? 'We notify top businesses about your job. You will see their proposals here.',
            textAlign: TextAlign.center,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 14,
              color: AppColors.muted(context),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBetterBadge({
    required String label,
    required Color color,
    IconData? icon,
    double iconSize = 12,
    required bool isDark,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: color.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: iconSize, color: color),
            const SizedBox(width: 6),
          ] else ...[
            Container(
              width: iconSize,
              height: iconSize,
              decoration: BoxDecoration(
                color: color,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                    color: color.withValues(alpha: 0.4),
                    blurRadius: 4,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
          ],
          Text(
            label,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: color,
              letterSpacing: 0.4,
            ),
          ),
        ],
      ),
    );
  }
}

class _PayButton extends StatelessWidget {
  final Quote quote;
  final bool isActing;
  final void Function(Quote) onPay;
  final Map<String, String> t;

  const _PayButton({
    required this.quote,
    required this.isActing,
    required this.onPay,
    required this.t,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: isActing ? null : () => onPay(quote),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.px14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [CkColors.success500, CkColors.success600],
          ),
          borderRadius: BorderRadius.circular(AppRadius.lg),
          boxShadow: [
            BoxShadow(
              color: CkColors.success500.withValues(alpha: 0.3),
              blurRadius: 12,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Center(
          child: isActing
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2.5,
                    color: CkColors.neutral0,
                  ),
                )
              : Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      HugeIcons.strokeRoundedCreditCard,
                      size: 20,
                      color: CkColors.neutral0,
                    ),
                    const SizedBox(width: AppSpacing.px8),
                    Text(
                      '${t['request_detail_pay'] ?? 'Pay'} \$${quote.amount.toStringAsFixed(0)}',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: AppTypography.textMd,
                        fontWeight: AppTypography.bold,
                        color: CkColors.neutral0,
                      ),
                    ),
                  ],
                ),
        ),
      ),
    );
  }
}
