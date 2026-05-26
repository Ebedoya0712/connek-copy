import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cached_network_image/cached_network_image.dart';
import '../../providers/business_provider.dart';
import '../../../../../core/theme/locale_provider.dart';
import 'business_employee_sheet.dart';
import 'business_employee_profile_sheet.dart';
import '../../../../office/staff/widgets/create_employee_wizard.dart';
import '../../../../office/staff/widgets/staff_status_badge.dart';
import '../../../../office/staff/widgets/invite_timeline_sheet.dart';
import '../../../../office/staff/providers/pending_invites_provider.dart';
import '../../../../office/services/office_staff_service.dart';
import '../services/business_resource_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

class BusinessEmployeesWidget extends ConsumerStatefulWidget {
  const BusinessEmployeesWidget({super.key});

  @override
  ConsumerState<BusinessEmployeesWidget> createState() =>
      _BusinessEmployeesWidgetState();
}

class _BusinessEmployeesWidgetState
    extends ConsumerState<BusinessEmployeesWidget> {
  String _copilotFilter = 'Todos';

  @override
  Widget build(BuildContext context) {
    final tAsync = ref.watch(translationProvider);
    final t = tAsync.value ?? {};
    final businessData = ref.watch(businessProvider);
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;

    // Mock/Real Data separation
    final allEmployees = businessData.maybeWhen(
      data: (data) => data.employees,
      orElse: () => <Map<String, dynamic>>[],
    );

    // Separate Copilots (Bots) and Staff (Humans)
    final copilots = allEmployees.where((e) => e['type'] != 'human').toList();
    final staff = allEmployees.where((e) => e['type'] == 'human').toList();

    return Scaffold(
      backgroundColor: Colors.transparent,
      body: SafeArea(
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header
            Text(
              t['business_employees_title'] ?? 'Empleados',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 24,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              t['business_employees_subtitle'] ??
                  'Ve y maneja a los empleados de tu negocio.',
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 14,
                color: isDark ? CkColors.neutral400 : CkColors.neutral600,
              ),
            ),
            const SizedBox(height: 24),

            // 1. Copilotos Section
            _buildSectionHeader(
              context,
              t['business_employees_copilots'] ?? 'Copilotos',
              showFilter: true,
            ),
            const SizedBox(height: 16),
            if (copilots.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 20),
                child: Center(
                  child: Text(
                    t['business_employees_empty_copilots'] ??
                        'No hay copilotos activos',
                  ),
                ),
              )
            else
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                clipBehavior: Clip.none,
                child: Row(
                  children: copilots.map((bot) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 12),
                      child: _buildCopilotCard(
                        context,
                        name: bot['name'] ?? 'Greg',
                        role: bot['role'] ?? 'Finanzas',
                        image:
                            bot['image'] ??
                            'assets/images/GREG_CARD_1.png', // Fallback to asset if remote null
                        isActive: bot['status'] == 'Activo',
                        id: bot['id'], // Pass ID if needed for navigation
                      ),
                    );
                  }).toList(),
                ),
              ),
            const SizedBox(height: 24),

            // 2. Promo Card
            _buildPromoCard(context, t),
            const SizedBox(height: 24),

            // 3. Staff Section
            Row(
              children: [
                Expanded(
                  child: _buildSectionHeader(
                    context,
                    t['business_employees_staff'] ?? 'Staff',
                    onAdd: () {
                      final bizId = businessData.maybeWhen(
                        data: (data) => data.businessProfile?['id'] as int?,
                        orElse: () => null,
                      );
                      if (bizId != null) {
                        showModalBottomSheet(
                          context: context,
                          isScrollControlled: true,
                          backgroundColor: Theme.of(context).colorScheme.surface,
                          builder: (_) => CreateEmployeeWizard(businessId: bizId),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
            // Pending-count pill
            Builder(builder: (_) {
              final bizId = businessData.maybeWhen(
                data: (data) => data.businessProfile?['id'] as int?,
                orElse: () => null,
              );
              if (bizId == null) return const SizedBox.shrink();
              return Consumer(builder: (_, ref, __) {
                final pending = ref.watch(pendingInvitesProvider(bizId)).valueOrNull ?? [];
                if (pending.isEmpty) return const SizedBox.shrink();
                return Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: CkColors.warning500.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: CkColors.warning500.withValues(alpha: 0.28),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(HugeIcons.strokeRoundedClock01,
                                size: 12, color: CkColors.warning500),
                            const SizedBox(width: 4),
                            Text(
                              '${pending.length} pendiente${pending.length == 1 ? '' : 's'}',
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: CkColors.warning700,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              });
            }),
            const SizedBox(height: 12),
            Consumer(builder: (_, ref, __) {
              final bizId = businessData.maybeWhen(
                data: (data) => data.businessProfile?['id'] as int?,
                orElse: () => null,
              );
              final pending = bizId == null
                  ? <Map<String, dynamic>>[]
                  : (ref.watch(pendingInvitesProvider(bizId)).valueOrNull ?? []);

              // Merge staff (employees) + pending invites into a single unified
              // grid. Dedupe by email — prefer the employee row when both exist
              // but preserve the invite's status so cards show the right badge.
              final merged = <Map<String, dynamic>>[];
              final seenEmails = <String>{};

              for (final e in staff) {
                final email = (e['email'] ?? '').toString().toLowerCase();
                final matchingInvite = email.isEmpty
                    ? null
                    : pending.cast<Map<String, dynamic>?>().firstWhere(
                        (p) => (p?['email'] ?? '').toString().toLowerCase() == email,
                        orElse: () => null,
                      );
                merged.add({
                  ...e,
                  '_kind': 'staff',
                  '_invite': matchingInvite,
                  '_invite_status': matchingInvite?['invite_status'] ?? 'active',
                });
                if (email.isNotEmpty) seenEmails.add(email);
              }

              // Add invites that have no matching employee row yet
              for (final p in pending) {
                final email = (p['email'] ?? '').toString().toLowerCase();
                if (email.isNotEmpty && seenEmails.contains(email)) continue;
                merged.add({
                  'id': p['id'],
                  'name': p['name'] ?? 'Invitación',
                  'role': p['role'] ?? 'Staff',
                  'email': p['email'],
                  'image': null,
                  '_kind': 'invite',
                  '_invite': p,
                  '_invite_status': p['invite_status'] ?? 'pending',
                });
              }

              if (merged.isEmpty) {
                return Padding(
                  padding: const EdgeInsets.only(top: 10, bottom: 20),
                  child: Text(
                    t['business_employees_coming_soon'] ?? 'Próximamente',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral500),
                  ),
                );
              }

              return GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 0.85,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: merged.length,
                itemBuilder: (context, index) {
                  final e = merged[index];
                  final businessId = bizId ?? 0;
                  final invite = e['_invite'] as Map<String, dynamic>?;
                  final inviteStatus = (e['_invite_status'] as String?) ?? 'active';

                  return GestureDetector(
                    onTap: () {
                      // Pending / expired / cancelled → show invite details
                      // (status + actions + timeline). Otherwise show regular
                      // employee profile.
                      if (invite != null) {
                        final staffId = (invite['id'] as num?)?.toInt() ?? 0;
                        _showInviteDetailsSheet(
                          context: context,
                          ref: ref,
                          invite: invite,
                          businessId: businessId,
                          staffId: staffId,
                        );
                        return;
                      }
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => BusinessEmployeeProfileSheet(
                          employee: e,
                          businessId: businessId,
                        ),
                      );
                    },
                    child: _buildStaffCard(
                      context,
                      name: e['name'] ?? 'Staff',
                      role: e['role'] ?? 'Empleado',
                      image:
                          e['image'] ??
                          'https://images.unsplash.com/photo-1494790108377-be9c29b29330?auto=format&fit=crop&q=80',
                      isActive: e['status'] == 'Activo',
                      id: e['id'],
                      inviteStatus: inviteStatus,
                    ),
                  );
                },
              );
            }),
            const SizedBox(height: 24),

            // 3b. Pending Invitations (compact list + "Ver todas")
            Builder(builder: (_) {
              final bizId = businessData.maybeWhen(
                data: (data) => data.businessProfile?['id'] as int?,
                orElse: () => null,
              );
              if (bizId == null) return const SizedBox.shrink();
              return Consumer(builder: (_, ref, __) {
                final asyncPending = ref.watch(pendingInvitesProvider(bizId));
                final pending = asyncPending.valueOrNull ?? [];
                if (pending.isEmpty) return const SizedBox.shrink();

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Invitaciones pendientes',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: textColor,
                          ),
                        ),
                        TextButton(
                          onPressed: () => context.push('/office/staff/pending'),
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          child: Text(
                            'Ver todas',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: CkColors.info500,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ...pending.take(3).map((inv) {
                      return _PendingInviteRow(
                        invite: inv,
                        businessId: bizId,
                      );
                    }),
                    const SizedBox(height: 24),
                  ],
                );
              });
            }),

            // 4. Resources Section
            _buildSectionHeader(
              context,
              t['business_employees_resources'] ?? 'Recursos',
              onAdd: () {
                showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (context) => const BusinessResourceSheet(),
                );
              },
            ),
            const SizedBox(height: 12),
            FutureBuilder<List<Map<String, dynamic>>>(
              future: ref
                  .read(businessRepositoryProvider)
                  .getResources(
                    businessData.maybeWhen(
                      data: (data) => data.businessProfile?['id'] ?? 0,
                      orElse: () => 0,
                    ),
                  ),
              builder: (context, snapshot) {
                final resources = snapshot.data ?? [];

                if (resources.isEmpty) {
                  return Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        t['business_employees_empty_resources'] ??
                            'No hay recursos registrados',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 14,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ),
                  );
                }

                return GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    childAspectRatio: 0.85,
                    crossAxisSpacing: 12,
                    mainAxisSpacing: 12,
                  ),
                  itemCount: resources.length,
                  itemBuilder: (context, index) {
                    final r = resources[index];
                    return _buildResourceCard(
                      context,
                      name: r['name'] ?? 'Recurso',
                      image:
                          r['profile_image'] ??
                          'https://images.unsplash.com/photo-1533473359331-0135ef1b58bf?auto=format&fit=crop&q=80',
                      type: r['resource_type'] ?? 'Sala',
                      isActive: r['active'] ?? true,
                      id: r['id'],
                      resource: r,
                    );
                  },
                );
              },
            ),

            const SizedBox(height: 80),
          ],
        ),
      ),
      ),
    );
  }

  Widget _buildSectionHeader(
    BuildContext context,
    String title, {
    bool showFilter = false,
    VoidCallback? onAdd,
  }) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final textColor = isDark ? CkColors.neutral0 : CkColors.neutral800;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              title,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: textColor,
              ),
            ),
            if (onAdd != null)
              InkWell(
                onTap: onAdd,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.white10 : CkColors.neutral0,
                    shape: BoxShape.circle,
                    border: Border.all(color: CkColors.neutral300!),
                  ),
                  child: Icon(HugeIcons.strokeRoundedAdd01, size: 16, color: CkColors.neutral600),
                ),
              ),
          ],
        ),
        if (showFilter) ...[
          const SizedBox(height: 12),
          const SizedBox(height: 12),
          // We need t here, but it's not passed.
          // Option 1: Pass t to _buildSectionHeader.
          // Option 2: Get ref again? No, not widget.
          // Let's modify _buildSectionHeader to accept 't' or use ConsumerWidget logic?
          // Easier: Pass t.
          // CHECK: I didn't pass t in the call sites above. This will probably break or I need to handle it.
          // Wait, I can't easily change the signature in this tool call without changing call sites in the same tool call if I change specific lines.
          // I will use `ref.watch` inside if I convert to widget or just pass it.
          // Actually, this method is inside State<ConsumerStatefulWidget>, so I can access `ref`.
          // Ah, I can just use `ref.read(translationProvider).value` or access `t` if I define it locally.
          // Accessing `ref` is possible.
          Consumer(
            builder: (context, ref, child) {
              final t = ref.watch(translationProvider).value ?? {};
              return Row(
                children: [
                  _buildFilterChip(t['business_filter_all'] ?? 'Todos'),
                  const SizedBox(width: 8),
                  _buildFilterChip(t['business_filter_active'] ?? 'Activos'),
                  const SizedBox(width: 8),
                  _buildFilterChip(
                    t['business_filter_inactive'] ?? 'Inactivos',
                  ),
                ],
              );
            },
          ),
        ],
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _copilotFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _copilotFilter = label),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? CkColors.info500 : CkColors.neutral200,
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(
          label,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            color: isSelected ? CkColors.neutral0 : CkColors.neutral700,
            fontWeight: FontWeight.w500,
            fontSize: 12,
          ),
        ),
      ),
    );
  }

  Widget _buildCopilotCard(
    BuildContext context, {
    required String name,
    required String role,
    required String image,
    required bool isActive,
    dynamic id,
  }) {
    ImageProvider imageProvider;
    if (image.startsWith('http')) {
      imageProvider = CachedNetworkImageProvider(image);
    } else {
      imageProvider = AssetImage(image) as ImageProvider;
    }

    return Container(
      width: 160,
      height: 200,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
      ),
      child: Stack(
        children: [
          // Gradient overlay
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  CkColors.neutral0.withValues(alpha: 0.0),
                  CkColors.neutral0.withValues(alpha: 0.9),
                ],
                stops: const [0.4, 0.9],
              ),
            ),
          ),

          // Top Labels
          Positioned(
            top: 12,
            left: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: CkBnk.bnk2,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    HugeIcons.strokeRoundedMoney01,
                    color: CkColors.warning500,
                    size: 10,
                  ), // Mock icon
                  const SizedBox(width: 4),
                  Text(
                    role,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.neutral0,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
          ),
          Positioned(
            top: 12,
            right: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: CkColors.success500, // Green for Active
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Activo',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  color: CkColors.neutral0,
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ),

          // Bottom Content
          Positioned(
            bottom: 12,
            left: 12,
            right: 12,
            child: Column(
              children: [
                Text(
                  name,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: CkColors.black87,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Container(
                        padding: const EdgeInsets.symmetric(vertical: 6),
                        decoration: BoxDecoration(
                          color: CkColors.neutral1000.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Entrenar',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: CkColors.black87,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(6),
                      decoration: BoxDecoration(
                        color: CkColors.neutral1000.withValues(alpha: 0.1),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedSettings01,
                        size: 16,
                        color: CkColors.black87,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStaffCard(
    BuildContext context, {
    required String name,
    required String role,
    required String image,
    required bool isActive,
    dynamic id,
    String inviteStatus = 'active',
  }) {
    return Container(
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [
          BoxShadow(
            color: CkColors.neutral1000.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Image Header
          Expanded(
            flex: 3,
            child: Container(
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(20),
                ),
                image: DecorationImage(
                  image: CachedNetworkImageProvider(image),
                  fit: BoxFit.cover,
                ),
              ),
              child: Stack(
                children: [
                  Positioned(
                    top: 10,
                    left: 10,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: CkColors.black87,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'Staff',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          color: CkColors.neutral0,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 10,
                    right: 10,
                    child: StaffStatusBadge(status: inviteStatus),
                  ),
                ],
              ),
            ),
          ),
          // Content
          Expanded(
            flex: 2,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          name,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: CkColors.black87,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        Text(
                          role, // e.g., Plomero
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: CkColors.neutral600,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      showModalBottomSheet(
                        context: context,
                        isScrollControlled: true,
                        backgroundColor: Colors.transparent,
                        builder: (context) => BusinessEmployeeSheet(
                          employeeToEdit: {
                            'id': id,
                            'name': name,
                            'role': role,
                            'image': image,
                            'status': isActive ? 'Activo' : 'Inactivo',
                          },
                        ),
                      );
                    },
                    child: Container(
                      padding: const EdgeInsets.all(8),
                      decoration: const BoxDecoration(
                        color: CkColors.neutral100,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        HugeIcons.strokeRoundedEdit01,
                        size: 16,
                        color: CkColors.black87,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResourceCard(
    BuildContext context, {
    required String name,
    required String image,
    required String type,
    required bool isActive,
    required int id,
    required Map<String, dynamic> resource,
  }) {
    // 1. Resolve ImageProvider
    ImageProvider imageProvider;
    if (image.startsWith('http')) {
      imageProvider = CachedNetworkImageProvider(image);
    } else {
      imageProvider = AssetImage(image) as ImageProvider;
    }

    return InkWell(
      onTap: () {
        showModalBottomSheet(
          context: context,
          isScrollControlled: true,
          backgroundColor: Colors.transparent,
          builder: (context) => BusinessResourceSheet(resourceToEdit: resource),
        );
      },
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          image: DecorationImage(image: imageProvider, fit: BoxFit.cover),
        ),
        child: Stack(
          children: [
            // Gradient
            Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, CkColors.neutral1000.withValues(alpha: 0.7)],
                  stops: const [0.6, 1.0],
                ),
              ),
            ),

            // Label
            Positioned(
              top: 10,
              left: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: CkColors.black87,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  'Recurso',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),

            // Content using Stack for overlay button
            Positioned(
              bottom: 12,
              left: 12,
              right: 12,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Expanded(
                    child: Text(
                      name,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        color: CkColors.neutral0,
                        fontWeight: FontWeight.bold,
                        fontSize: 13,
                      ),
                      maxLines: 2,
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: CkColors.neutral0.withValues(alpha: 0.3),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      HugeIcons.strokeRoundedEdit01,
                      size: 16,
                      color: CkColors.neutral0,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPromoCard(BuildContext context, Map<String, dynamic> t) {
    return Container(
      width: double.infinity,
      height: 160,
      decoration: BoxDecoration(
        color: CkColors.primary900, // Dark blue
        borderRadius: BorderRadius.circular(20),
        image: const DecorationImage(
          image: NetworkImage(
            'https://images.unsplash.com/photo-1557804506-669a67965ba0?auto=format&fit=crop&q=80',
          ), // Abstract/Tech bg
          fit: BoxFit.cover,
          opacity: 0.3,
        ),
      ),
      // To match the exact design with the phone mockup, we would need a custom asset.
      // Using a text-based approximation for now.
      child: Stack(
        children: [
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  t['business_promo_title'] ?? '¡Expandimos tu\nexperiencia!',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    color: CkColors.neutral0,
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    height: 1.1,
                  ),
                ),
                const SizedBox(height: 8),
                SizedBox(
                  width: 200,
                  child: Text(
                    t['business_promo_subtitle'] ??
                        'Ahora puedes controlar a tus bots con mas opciones en la oficina Connek.',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: CkColors.white70,
                      fontSize: 10,
                    ),
                  ),
                ),
                const Spacer(),
                ElevatedButton(
                  onPressed: () {
                    // Navigate to Office
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: CkColors.info500,
                    foregroundColor: CkColors.neutral0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 20,
                      vertical: 0,
                    ),
                    visualDensity: VisualDensity.compact,
                  ),
                  child: Text(
                    t['business_promo_button'] ?? 'Ir a tu oficina',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
          // Phone mockup placeholder (would be an image asset ideally)
        ],
      ),
    );
  }
}

// ─── Invite details bottom sheet (for tapping a pending staff card) ───────

void _showInviteDetailsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required Map<String, dynamic> invite,
  required int businessId,
  required int staffId,
}) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => _InviteDetailsSheet(
      invite: invite,
      businessId: businessId,
      staffId: staffId,
    ),
  );
}

class _InviteDetailsSheet extends ConsumerWidget {
  final Map<String, dynamic> invite;
  final int businessId;
  final int staffId;

  const _InviteDetailsSheet({
    required this.invite,
    required this.businessId,
    required this.staffId,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = (invite['name'] ?? 'Invitación').toString();
    final email = (invite['email'] ?? '').toString();
    final role = (invite['role'] ?? 'Staff').toString();
    final status = (invite['invite_status'] ?? 'pending').toString();
    final daysLeft = invite['days_until_expiry'];
    final daysSince = invite['days_since_sent'];
    final resendCount = invite['resend_count'] ?? 0;

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.4,
      maxChildSize: 0.95,
      expand: false,
      builder: (_, controller) {
        return Container(
          decoration: const BoxDecoration(
            color: CkColors.neutral0,
            borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          ),
          child: Column(
            children: [
              // Drag handle
              Container(
                margin: const EdgeInsets.only(top: 12),
                width: 44,
                height: 4,
                decoration: BoxDecoration(
                  color: CkColors.neutral300,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 16),
              // Header: avatar + name + badge
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    CircleAvatar(
                      radius: 26,
                      backgroundColor: CkColors.neutral100,
                      child: Text(
                        name.isNotEmpty ? name[0].toUpperCase() : '?',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: CkColors.black87,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: CkColors.black87,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              StaffStatusBadge(status: status),
                            ],
                          ),
                          Text(
                            role,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              color: CkColors.neutral600,
                            ),
                          ),
                          if (email.isNotEmpty)
                            Text(
                              email,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 12,
                                color: CkColors.neutral500,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Meta stats
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (daysSince != null)
                      _metaChip(
                        icon: HugeIcons.strokeRoundedSent,
                        label: 'Enviada hace $daysSince d',
                      ),
                    if (daysLeft != null && status == 'pending')
                      _metaChip(
                        icon: HugeIcons.strokeRoundedClock01,
                        label: 'Expira en $daysLeft d',
                        color: CkColors.warning500,
                      ),
                    if (resendCount > 0)
                      _metaChip(
                        icon: HugeIcons.strokeRoundedRefresh,
                        label: 'Reenviada ${resendCount}x',
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Actions
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _actionBtn(
                      icon: HugeIcons.strokeRoundedRefresh,
                      label: 'Reenviar',
                      color: CkColors.info500,
                      onTap: () => _resend(context, ref),
                    ),
                    _actionBtn(
                      icon: HugeIcons.strokeRoundedCancel01,
                      label: 'Cancelar',
                      color: CkColors.error500,
                      onTap: () => _cancel(context, ref),
                    ),
                    _actionBtn(
                      icon: HugeIcons.strokeRoundedCopy01,
                      label: 'Copiar código',
                      color: CkColors.success500,
                      onTap: () => _copyCode(context, ref),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              // Timeline header
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Row(
                  children: [
                    const Icon(HugeIcons.strokeRoundedTimeQuarter, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      'Historial',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: CkColors.black87,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              // Timeline events
              Expanded(
                child: FutureBuilder<List<Map<String, dynamic>>>(
                  future: ref.read(officeStaffServiceProvider).getInviteEvents(staffId),
                  builder: (_, snap) {
                    if (snap.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final events = snap.data ?? [];
                    if (events.isEmpty) {
                      return Center(
                        child: Text(
                          'Sin eventos registrados',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral600),
                        ),
                      );
                    }
                    return ListView.separated(
                      controller: controller,
                      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                      itemCount: events.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (_, i) => _timelineTile(events[i]),
                    );
                  },
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _metaChip({required IconData icon, required String label, Color? color}) {
    final c = color ?? CkColors.neutral700!;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: c.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: c),
          const SizedBox(width: 4),
          Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 11, fontWeight: FontWeight.w600, color: c)),
        ],
      ),
    );
  }

  Widget _actionBtn({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600, color: color)),
          ],
        ),
      ),
    );
  }

  Widget _timelineTile(Map<String, dynamic> event) {
    final type = (event['event_type'] ?? '').toString();
    final label = _labelForType(type);
    final when = _formatRelative(event['created_at']);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.neutral50,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.neutral200!),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: CkColors.black87,
              ),
            ),
          ),
          Text(
            when,
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              fontSize: 11,
              color: CkColors.neutral600,
            ),
          ),
        ],
      ),
    );
  }

  String _labelForType(String t) {
    switch (t) {
      case 'sent': return '📤 Enviada';
      case 'resent': return '🔄 Reenviada';
      case 'reminder_sent': return '📨 Recordatorio enviado';
      case 'opened': return '👁️ Correo abierto';
      case 'code_sent': return '🔢 Código enviado';
      case 'code_failed': return '⚠️ Código incorrecto';
      case 'accepted': return '✅ Aceptada';
      case 'cancelled': return '❌ Cancelada';
      case 'expired': return '⏰ Expirada';
      default: return t;
    }
  }

  String _formatRelative(dynamic raw) {
    if (raw == null) return '';
    DateTime? dt;
    try {
      dt = DateTime.parse(raw.toString()).toLocal();
    } catch (_) {
      return raw.toString();
    }
    final diff = DateTime.now().difference(dt);
    if (diff.inSeconds < 60) return 'hace unos segundos';
    if (diff.inMinutes < 60) return 'hace ${diff.inMinutes} min';
    if (diff.inHours < 24) return 'hace ${diff.inHours} h';
    if (diff.inDays < 30) return 'hace ${diff.inDays} d';
    return '${dt.day}/${dt.month}/${dt.year}';
  }

  Future<void> _resend(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).resendInvite(staffId);
    if (res['success'] == true) {
      ref.invalidate(pendingInvitesProvider(businessId));
      messenger.showSnackBar(const SnackBar(content: Text('Invitación reenviada')));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(res['error']?.toString() ?? 'Error al reenviar')));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancelar invitación'),
        content: const Text('Esta acción no se puede deshacer. ¿Seguro?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Cancelar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (ok != true) return;
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).cancelInvite(staffId);
    if (res['success'] == true) {
      ref.read(cancelledStaffIdsProvider.notifier).markCancelled(staffId);
      ref.invalidate(pendingInvitesProvider(businessId));
      if (context.mounted) Navigator.pop(context);
      messenger.showSnackBar(const SnackBar(content: Text('Invitación cancelada')));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(res['error']?.toString() ?? 'Error al cancelar')));
    }
  }

  Future<void> _copyCode(BuildContext context, WidgetRef ref) async {
    final messenger = ScaffoldMessenger.of(context);
    final res = await ref.read(officeStaffServiceProvider).getInviteCode(staffId);
    if (res['success'] == true) {
      final code = (res['data'] as Map?)?['code']?.toString() ?? '';
      if (code.isEmpty) {
        messenger.showSnackBar(const SnackBar(content: Text('No hay código activo')));
        return;
      }
      await Clipboard.setData(ClipboardData(text: code));
      messenger.showSnackBar(SnackBar(content: Text('Código $code copiado')));
    } else {
      messenger.showSnackBar(SnackBar(content: Text(res['error']?.toString() ?? 'No se pudo obtener el código')));
    }
  }
}

// ─── Pending invite compact row ────────────────────────────────────────────

class _PendingInviteRow extends ConsumerWidget {
  final Map<String, dynamic> invite;
  final int businessId;

  const _PendingInviteRow({required this.invite, required this.businessId});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final name = (invite['name'] ?? 'Invitación').toString();
    final email = (invite['email'] ?? '').toString();
    final role = (invite['role'] ?? 'Staff').toString();
    final status = (invite['invite_status'] ?? 'pending').toString();
    final daysLeft = invite['days_until_expiry'];
    final daysSince = invite['days_since_sent'];
    final staffId = (invite['id'] as num?)?.toInt() ?? 0;

    final subtitle = <String>[];
    if (daysSince != null) subtitle.add('Enviada hace $daysSince d');
    if (daysLeft != null && status == 'pending') subtitle.add('Expira en $daysLeft d');

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.neutral0,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: CkColors.neutral200!),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 18,
                backgroundColor: CkColors.neutral100,
                child: Text(
                  name.isNotEmpty ? name[0].toUpperCase() : '?',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontWeight: FontWeight.w700,
                    color: CkColors.black87,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: CkColors.black87,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        StaffStatusBadge(status: status, fontSize: 9),
                      ],
                    ),
                    if (email.isNotEmpty)
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 12,
                          color: CkColors.neutral600,
                        ),
                      ),
                    Text(
                      [role, ...subtitle].join(' · '),
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 11,
                        color: CkColors.neutral500,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _actionChip(
                icon: HugeIcons.strokeRoundedRefresh,
                label: 'Reenviar',
                color: CkColors.info500,
                onTap: () => _resend(context, ref, staffId),
              ),
              _actionChip(
                icon: HugeIcons.strokeRoundedCancel01,
                label: 'Cancelar',
                color: CkColors.error500,
                onTap: () => _cancel(context, ref, staffId),
              ),
              _actionChip(
                icon: HugeIcons.strokeRoundedClock01,
                label: 'Historial',
                color: CkColors.secondary500,
                onTap: () => InviteTimelineSheet.show(context, staffId: staffId, title: name),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionChip({
    required IconData icon,
    required String label,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: color.withValues(alpha: 0.25)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: color),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: color,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _resend(BuildContext context, WidgetRef ref, int staffId) async {
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(officeStaffServiceProvider);
    final res = await svc.resendInvite(staffId);
    if (res['success'] == true) {
      ref.invalidate(pendingInvitesProvider(businessId));
      messenger.showSnackBar(const SnackBar(content: Text('Invitación reenviada')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al reenviar'),
      ));
    }
  }

  Future<void> _cancel(BuildContext context, WidgetRef ref, int staffId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Cancelar invitación'),
        content: const Text('Esta acción no se puede deshacer. ¿Seguro?'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('No')),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Cancelar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    if (!context.mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    final svc = ref.read(officeStaffServiceProvider);
    final res = await svc.cancelInvite(staffId);
    if (res['success'] == true) {
      ref.read(cancelledStaffIdsProvider.notifier).markCancelled(staffId);
      ref.invalidate(pendingInvitesProvider(businessId));
      messenger.showSnackBar(const SnackBar(content: Text('Invitación cancelada')));
    } else {
      messenger.showSnackBar(SnackBar(
        content: Text(res['error']?.toString() ?? 'Error al cancelar'),
      ));
    }
  }
}

