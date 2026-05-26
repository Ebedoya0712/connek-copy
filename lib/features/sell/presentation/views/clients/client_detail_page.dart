// ignore_for_file: deprecated_member_use
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:url_launcher/url_launcher.dart';
import 'package:font_awesome_flutter/font_awesome_flutter.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:connek_frontend/core/ui/ui.dart';
import '../finances/business_invoice_sheet.dart';
import '../../providers/business_provider.dart';
import '../../../../../features/leads/models/lead_model.dart';
import '../calls/sheets/schedule_call_sheet.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─────────────────────────────────────────────────────────────────────────────
// Color constants
// ─────────────────────────────────────────────────────────────────────────────
const _kIndigo = CkColors.primary500;
const _kPurple = CkColors.secondary600;
const _kGreen = CkColors.success500;
const _kAmber = CkColors.warning400;
const _kRed = CkColors.error500;
const _kSurfaceDark = CkBnk.bnk2;
const _kBgDark = CkBnk.bnk1;
const _kBgLight = CkColors.neutral100;

// ─────────────────────────────────────────────────────────────────────────────
// Data constants
// ─────────────────────────────────────────────────────────────────────────────
const _kSources = [
  'Referido',
  'Redes Sociales',
  'Google / Web',
  'Directo',
  'Lead',
  'Evento',
  'Otra',
];

const _kLanguages = ['Español', 'English', 'Português', 'Français'];

const _kAvailableTags = [
  '🔥 Hot Lead',
  '⭐ VIP',
  '🆕 Nuevo',
  '🔄 Regular',
  '⚠️ En riesgo',
  '💎 Leal',
  '🎯 Potencial',
  '⏰ Seguimiento',
];

// ─────────────────────────────────────────────────────────────────────────────
// Social platform catalogue
// ─────────────────────────────────────────────────────────────────────────────

class _Platform {
  final String name;
  final Widget icon;
  final Color color;
  final String Function(String handle) buildUrl;
  const _Platform({required this.name, required this.icon, required this.color, required this.buildUrl});
}

final _kPlatforms = <_Platform>[
  _Platform(
    name: 'Instagram', color: CkColors.error500,
    icon: const FaIcon(HugeIcons.strokeRoundedInstagram, size: 16, color: CkColors.error500),
    buildUrl: (h) => 'https://instagram.com/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'TikTok', color: CkColors.neutral1000,
    icon: const FaIcon(HugeIcons.strokeRoundedTiktok, size: 16, color: CkColors.neutral1000),
    buildUrl: (h) => 'https://tiktok.com/@${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'Facebook', color: CkColors.info600,
    icon: const FaIcon(HugeIcons.strokeRoundedFacebook01, size: 16, color: CkColors.info600),
    buildUrl: (h) => 'https://facebook.com/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'Twitter / X', color: CkColors.info500,
    icon: const FaIcon(FontAwesomeIcons.xTwitter, size: 16, color: CkColors.info500),
    buildUrl: (h) => 'https://x.com/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'YouTube', color: CkColors.error500,
    icon: const FaIcon(FontAwesomeIcons.youtube, size: 16, color: CkColors.error500),
    buildUrl: (h) => 'https://youtube.com/@${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'LinkedIn', color: const Color(0xFF0077B5),
    icon: const FaIcon(HugeIcons.strokeRoundedLinkedin01, size: 16, color: Color(0xFF0077B5)),
    buildUrl: (h) => h.startsWith('http') ? h : 'https://linkedin.com/in/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'WhatsApp', color: CkColors.success500,
    icon: const FaIcon(HugeIcons.strokeRoundedWhatsapp, size: 16, color: CkColors.success500),
    buildUrl: (h) => 'https://wa.me/${h.replaceAll(RegExp(r'[^\d+]'), '')}',
  ),
  _Platform(
    name: 'Telegram', color: const Color(0xFF0088CC),
    icon: const FaIcon(FontAwesomeIcons.telegram, size: 16, color: Color(0xFF0088CC)),
    buildUrl: (h) => 'https://t.me/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'Pinterest', color: CkColors.error600,
    icon: const FaIcon(FontAwesomeIcons.pinterest, size: 16, color: CkColors.error600),
    buildUrl: (h) => 'https://pinterest.com/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'Snapchat', color: const Color(0xFFFFFC00),
    icon: const FaIcon(FontAwesomeIcons.snapchat, size: 16, color: Color(0xFFFFFC00)),
    buildUrl: (h) => 'https://snapchat.com/add/${h.replaceAll('@', '')}',
  ),
  _Platform(
    name: 'Sitio Web', color: CkColors.info500,
    icon: const Icon(HugeIcons.strokeRoundedGlobe, size: 16, color: CkColors.info500),
    buildUrl: (h) => h.startsWith('http') ? h : 'https://$h',
  ),
  _Platform(
    name: 'Otra Red', color: CkColors.neutral500,
    icon: const Icon(HugeIcons.strokeRoundedLink01, size: 16, color: CkColors.neutral500),
    buildUrl: (h) => h.startsWith('http') ? h : 'https://$h',
  ),
];

_Platform _platformByName(String name) =>
    _kPlatforms.firstWhere((p) => p.name == name, orElse: () => _kPlatforms.last);

// ─────────────────────────────────────────────────────────────────────────────
// Data models
// ─────────────────────────────────────────────────────────────────────────────

class _SocialLink {
  String platform;
  String handle;
  _SocialLink({required this.platform, required this.handle});

  Map<String, dynamic> toJson() => {'platform': platform, 'handle': handle};
  factory _SocialLink.fromJson(Map<String, dynamic> j) =>
      _SocialLink(platform: j['platform']?.toString() ?? '', handle: j['handle']?.toString() ?? '');

  _SocialLink copy() => _SocialLink(platform: platform, handle: handle);
}

class _CustomField {
  String label;
  String value;
  _CustomField({required this.label, required this.value});

  Map<String, dynamic> toJson() => {'label': label, 'value': value};
  factory _CustomField.fromJson(Map<String, dynamic> j) =>
      _CustomField(label: j['label']?.toString() ?? '', value: j['value']?.toString() ?? '');

  _CustomField copy() => _CustomField(label: label, value: value);
}

// ─────────────────────────────────────────────────────────────────────────────
// ClientDetailPage
// ─────────────────────────────────────────────────────────────────────────────

class ClientDetailPage extends ConsumerStatefulWidget {
  final Map<String, dynamic> client;
  final bool isNew;

  const ClientDetailPage({super.key, required this.client, this.isNew = false});

  @override
  ConsumerState<ClientDetailPage> createState() => _ClientDetailPageState();
}

class _ClientDetailPageState extends ConsumerState<ClientDetailPage>
    with TickerProviderStateMixin {
  bool get _isNew => widget.isNew;

  // ── Mode ────────────────────────────────────────────────────────────────────
  bool _editMode = false;
  bool _saving = false;

  // ── Interactive state (works in both modes) ──────────────────────────────
  int _satisfactionScore = 0;
  final Set<String> _tags = {};
  DateTime? _followUpDate;

  // ── Edit-only fields ─────────────────────────────────────────────────────
  DateTime? _birthday;
  String? _source;
  String? _preferredLanguage;

  // ── Text controllers ─────────────────────────────────────────────────────
  late TextEditingController _firstNameCtrl;
  late TextEditingController _lastNameCtrl;
  late TextEditingController _companyCtrl;
  late TextEditingController _phoneCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _cityCtrl;
  late TextEditingController _countryCtrl;
  late TextEditingController _addressCtrl;
  late TextEditingController _notesCtrl;

  // ── Dynamic lists ────────────────────────────────────────────────────────
  List<_SocialLink> _socialLinks = [];
  List<_CustomField> _customFields = [];
  // Original copies for discard
  late List<_SocialLink> _origSocialLinks;
  late List<_CustomField> _origCustomFields;

  // ── Client Projects ───────────────────────────────────────────────────────
  List<Map<String, dynamic>> _projects = [];
  bool _loadingProjects = false;
  int? _expandedProjectId;
  // milestoneId → milestones list
  final Map<int, List<Map<String, dynamic>>> _milestones = {};
  final Map<int, bool> _loadingMilestones = {};

  // ── Notes inline editing ─────────────────────────────────────────────────
  bool _savingNotes = false;
  bool _editingNotes = false;

  // ── Bottom Tabs ──────────────────────────────────────────────────────────
  int _currentTabIndex = 0;
  bool _uploadingFile = false;

  // ── Scroll controller for collapsed title ───────────────────────────────
  final ScrollController _scrollController = ScrollController();

  // ── Original values for discard check ───────────────────────────────────
  late String _origFirst;
  late String _origLast;
  late String _origCompany;
  late String _origPhone;
  late String _origEmail;
  late String _origCity;
  late String _origCountry;
  late String _origAddress;

  @override
  void initState() {
    super.initState();
    final c = widget.client;

    _origFirst = c['first_name']?.toString() ?? '';
    _origLast = c['last_name']?.toString() ?? '';
    _origCompany = (c['company'] ?? c['organization'])?.toString() ?? '';
    _origPhone = c['phone']?.toString() ?? '';
    _origEmail = c['email']?.toString() ?? '';
    _origCity = c['city']?.toString() ?? '';
    _origCountry = c['country']?.toString() ?? '';
    _origAddress = c['address']?.toString() ?? '';

    _firstNameCtrl = TextEditingController(text: _origFirst);
    _lastNameCtrl = TextEditingController(text: _origLast);
    _companyCtrl = TextEditingController(text: _origCompany);
    _phoneCtrl = TextEditingController(text: _origPhone);
    _emailCtrl = TextEditingController(text: _origEmail);
    _cityCtrl = TextEditingController(text: _origCity);
    _countryCtrl = TextEditingController(text: _origCountry);
    _addressCtrl = TextEditingController(text: _origAddress);
    _notesCtrl = TextEditingController(
        text: c['greg_summary']?.toString() ?? '');

    // Parse satisfaction_score
    final score = c['satisfaction_score'];
    if (score != null) {
      _satisfactionScore = (score is int)
          ? score.clamp(0, 5)
          : int.tryParse(score.toString())?.clamp(0, 5) ?? 0;
    }

    // Parse tags
    final rawTags = c['tags'];
    if (rawTags is String && rawTags.trim().isNotEmpty) {
      _tags.addAll(rawTags.split(',').map((t) => t.trim()).where((t) => t.isNotEmpty));
    } else if (rawTags is List) {
      _tags.addAll(rawTags.map((t) => t.toString()));
    }

    // Parse follow_up_date
    final fud = c['follow_up_date'];
    if (fud != null) {
      _followUpDate = DateTime.tryParse(fud.toString());
    }

    // Parse birthday — DB column is 'dob', payload key is 'birthday'
    final bday = c['dob'] ?? c['birthday'];
    if (bday != null) {
      _birthday = DateTime.tryParse(bday.toString());
    }

    // Source & language
    _source = c['source']?.toString();
    if (_source != null && !_kSources.contains(_source)) _source = null;
    _preferredLanguage = c['preferred_language']?.toString();
    if (_preferredLanguage != null && !_kLanguages.contains(_preferredLanguage)) {
      _preferredLanguage = null;
    }

    // Parse social_links (JSON array or migrate from old flat fields)
    final rawSocial = c['social_links'];
    if (rawSocial is String && rawSocial.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawSocial) as List;
        _socialLinks = decoded.map((e) => _SocialLink.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {}
    } else if (rawSocial is List) {
      _socialLinks = rawSocial.map((e) => _SocialLink.fromJson(e as Map<String, dynamic>)).toList();
    }
    // Migrate old flat fields when social_links is absent
    if (_socialLinks.isEmpty) {
      final ig = c['instagram']?.toString() ?? '';
      final li = c['linkedin']?.toString() ?? '';
      final ws = c['website']?.toString() ?? '';
      if (ig.isNotEmpty) _socialLinks.add(_SocialLink(platform: 'Instagram', handle: ig));
      if (li.isNotEmpty) _socialLinks.add(_SocialLink(platform: 'LinkedIn', handle: li));
      if (ws.isNotEmpty) _socialLinks.add(_SocialLink(platform: 'Sitio Web', handle: ws));
    }

    // Parse custom_fields
    final rawCustom = c['custom_fields'];
    if (rawCustom is String && rawCustom.trim().isNotEmpty) {
      try {
        final decoded = jsonDecode(rawCustom) as List;
        _customFields = decoded.map((e) => _CustomField.fromJson(e as Map<String, dynamic>)).toList();
      } catch (_) {}
    } else if (rawCustom is List) {
      _customFields = rawCustom.map((e) => _CustomField.fromJson(e as Map<String, dynamic>)).toList();
    }

    _origSocialLinks = _socialLinks.map((s) => s.copy()).toList();
    _origCustomFields = _customFields.map((f) => f.copy()).toList();

    if (widget.isNew) _editMode = true;

    if (!widget.isNew) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _loadProjects());
    }
  }

  @override
  void dispose() {
    _firstNameCtrl.dispose();
    _lastNameCtrl.dispose();
    _companyCtrl.dispose();
    _phoneCtrl.dispose();
    _emailCtrl.dispose();
    _cityCtrl.dispose();
    _countryCtrl.dispose();
    _addressCtrl.dispose();
    _notesCtrl.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  // ── Helpers ──────────────────────────────────────────────────────────────

  String get _name {
    final first = widget.client['first_name']?.toString() ?? '';
    final last = widget.client['last_name']?.toString() ?? '';
    final full = '$first $last'.trim();
    if (full.isNotEmpty) return full;
    return widget.client['name']?.toString() ?? widget.client['full_name']?.toString() ?? '';
  }

  String get _initials {
    final first = (widget.client['first_name'] ?? '').toString();
    final last = (widget.client['last_name'] ?? '').toString();
    final f = first.isNotEmpty ? first[0].toUpperCase() : '';
    final l = last.isNotEmpty ? last[0].toUpperCase() : '';
    return '$f$l';
  }

  String? get _imageUrl {
    for (final key in ['profile_url', 'avatar_url', 'image_url', 'photo_url', 'avatar', 'image']) {
      final v = widget.client[key];
      if (v is String && v.trim().isNotEmpty) return v;
    }
    return null;
  }

  bool get _isRegisteredUser {
    final uid = widget.client['user_id'];
    return uid != null && uid.toString().isNotEmpty;
  }

  String? get _clientSince {
    final raw = widget.client['created_at']?.toString();
    if (raw == null) return null;
    final dt = DateTime.tryParse(raw);
    if (dt == null) return null;
    return _formatDate(dt);
  }

  String? get _phone => _phoneCtrl.text.trim().isNotEmpty ? _phoneCtrl.text.trim() : null;
  String? get _email => _emailCtrl.text.trim().isNotEmpty ? _emailCtrl.text.trim() : null;

  bool get _hasChanges {
    if (_firstNameCtrl.text.trim() != _origFirst) return true;
    if (_lastNameCtrl.text.trim() != _origLast) return true;
    if (_companyCtrl.text.trim() != _origCompany) return true;
    if (_phoneCtrl.text.trim() != _origPhone) return true;
    if (_emailCtrl.text.trim() != _origEmail) return true;
    if (_cityCtrl.text.trim() != _origCity) return true;
    if (_countryCtrl.text.trim() != _origCountry) return true;
    if (_addressCtrl.text.trim() != _origAddress) return true;
    if (_socialLinks.length != _origSocialLinks.length) return true;
    for (var i = 0; i < _socialLinks.length; i++) {
      if (_socialLinks[i].platform != _origSocialLinks[i].platform ||
          _socialLinks[i].handle != _origSocialLinks[i].handle) return true;
    }
    if (_customFields.length != _origCustomFields.length) return true;
    for (var i = 0; i < _customFields.length; i++) {
      if (_customFields[i].label != _origCustomFields[i].label ||
          _customFields[i].value != _origCustomFields[i].value) return true;
    }
    return false;
  }

  List<Lead> _getClientLeads(List<Lead> allLeads) {
    final phone = _origPhone;
    final nameLower = _name.trim().toLowerCase();

    return allLeads.where((lead) {
      if (phone.isNotEmpty && lead.clientPhone != null) {
        final cleanA = phone.replaceAll(RegExp(r'[^\d]'), '');
        final cleanB = lead.clientPhone!.replaceAll(RegExp(r'[^\d]'), '');
        if (cleanA.isNotEmpty && cleanB.isNotEmpty && cleanA == cleanB) return true;
      }
      if (nameLower.isNotEmpty) {
        final leadName =
            '${lead.clientFirstName} ${lead.clientLastName}'.trim().toLowerCase();
        if (leadName.isNotEmpty && leadName == nameLower) return true;
      }
      return false;
    }).toList();
  }

  String _formatDate(DateTime date) {
    const months = [
      'Ene', 'Feb', 'Mar', 'Abr', 'May', 'Jun',
      'Jul', 'Ago', 'Sep', 'Oct', 'Nov', 'Dic',
    ];
    return '${date.day} ${months[date.month - 1]} ${date.year}';
  }

  int _calcAge(DateTime birthday) {
    final now = DateTime.now();
    int age = now.year - birthday.year;
    if (now.month < birthday.month ||
        (now.month == birthday.month && now.day < birthday.day)) {
      age--;
    }
    return age;
  }

  Color _statusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'converted':
        return _kGreen;
      case 'cancelled':
      case 'canceled':
        return _kRed;
      default:
        return _kAmber;
    }
  }

  String _statusLabel(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'converted':
        return 'Completado';
      case 'cancelled':
      case 'canceled':
        return 'Cancelado';
      case 'pending':
        return 'Pendiente';
      case 'in_progress':
        return 'En proceso';
      default:
        return status;
    }
  }

  String _formatCurrency(int cents) {
    final amount = cents / 100;
    if (amount >= 1000) {
      return '\$${(amount / 1000).toStringAsFixed(1)}k';
    }
    return '\$${amount.toStringAsFixed(0)}';
  }

  // ── Launch helpers ────────────────────────────────────────────────────────

  Future<void> _launch(String url) async {
    final uri = Uri.parse(url);
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri, mode: LaunchMode.externalApplication);
    }
  }

  void _copyToClipboard(String text, String label) {
    Clipboard.setData(ClipboardData(text: text));
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$label copiado'),
        backgroundColor: _kIndigo,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  // ── Projects ──────────────────────────────────────────────────────────────

  Future<void> _loadProjects() async {
    if (!mounted) return;
    final businessClientId = widget.client['id'];
    if (businessClientId == null) return;
    final businessId = ref.read(businessProvider).value?.businessProfile?['id'];
    if (businessId == null) return;
    setState(() => _loadingProjects = true);
    final repo = ref.read(businessRepositoryProvider);
    final projects = await repo.getClientProjects(
      businessId is int ? businessId : int.tryParse(businessId.toString()) ?? 0,
      businessClientId is int ? businessClientId : int.tryParse(businessClientId.toString()) ?? 0,
    );
    if (mounted) setState(() { _projects = projects; _loadingProjects = false; });
  }

  Future<void> _loadMilestones(int projectId) async {
    if (!mounted) return;
    setState(() => _loadingMilestones[projectId] = true);
    final repo = ref.read(businessRepositoryProvider);
    final list = await repo.getProjectMilestones(projectId);
    if (mounted) setState(() { _milestones[projectId] = list; _loadingMilestones[projectId] = false; });
  }

  Future<void> _toggleMilestone(int projectId, Map<String, dynamic> m) async {
    final repo = ref.read(businessRepositoryProvider);
    final mid = m['id'] as int;
    final current = m['is_completed'] as bool? ?? false;
    // Optimistic update
    setState(() {
      final list = _milestones[projectId];
      if (list != null) {
        final idx = list.indexWhere((x) => x['id'] == mid);
        if (idx >= 0) list[idx] = {...list[idx], 'is_completed': !current};
      }
    });
    final result = await repo.toggleMilestone(projectId, mid, current);
    if (result == null && mounted) {
      // Revert on failure
      setState(() {
        final list = _milestones[projectId];
        if (list != null) {
          final idx = list.indexWhere((x) => x['id'] == mid);
          if (idx >= 0) list[idx] = {...list[idx], 'is_completed': current};
        }
      });
    }
  }

  Future<void> _showCreateProjectDialog() async {
    final businessId = ref.read(businessProvider).value?.businessProfile?['id'];
    if (businessId == null) return;
    final businessClientId = widget.client['id'];
    if (businessClientId == null) return;

    String name = '';
    String emoji = '📁';
    String color = '#6366F1';

    const emojis = ['📁','🏠','🛁','🔧','🎨','🏗️','🌿','⚡','🚀','🛠️','💡','🔑'];
    const colors = ['#6366F1','#8B5CF6','#EC4899','#EF4444','#F59E0B','#10B981','#3B82F6','#06B6D4'];

    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? CkColors.neutral800 : CkColors.neutral0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Nuevo Proyecto', style: TextStyle(fontWeight: FontWeight.bold)),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    hintText: 'Nombre del proyecto',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (v) => name = v,
                ),
                const SizedBox(height: 16),
                const Text('Ícono', style: TextStyle(fontSize: 12, color: CkColors.neutral500)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: emojis.map((e) => GestureDetector(
                    onTap: () => setDlg(() => emoji = e),
                    child: Container(
                      width: 40, height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: emoji == e ? _kIndigo.withOpacity(0.2) : Colors.transparent,
                        border: Border.all(
                          color: emoji == e ? _kIndigo : CkColors.neutral500.withOpacity(0.3),
                          width: emoji == e ? 2 : 1,
                        ),
                      ),
                      child: Center(child: Text(e, style: const TextStyle(fontSize: 18))),
                    ),
                  )).toList(),
                ),
                const SizedBox(height: 16),
                const Text('Color', style: TextStyle(fontSize: 12, color: CkColors.neutral500)),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: colors.map((c) {
                    final col = Color(int.parse(c.replaceFirst('#', '0xFF')));
                    return GestureDetector(
                      onTap: () => setDlg(() => color = c),
                      child: Container(
                        width: 32, height: 32,
                        decoration: BoxDecoration(
                          color: col, shape: BoxShape.circle,
                          border: Border.all(
                            color: color == c ? CkColors.neutral0 : Colors.transparent,
                            width: 3,
                          ),
                          boxShadow: color == c ? [BoxShadow(color: col.withOpacity(0.5), blurRadius: 6)] : null,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                if (name.trim().isEmpty) return;
                Navigator.pop(ctx);
                final repo = ref.read(businessRepositoryProvider);
                final result = await repo.createClientProject({
                  'business_id': businessId is int ? businessId : int.tryParse(businessId.toString()),
                  'business_client_id': businessClientId is int ? businessClientId : int.tryParse(businessClientId.toString()),
                  'name': name.trim(),
                  'cover_emoji': emoji,
                  'color': color,
                });
                if (result != null && mounted) {
                  setState(() => _projects.insert(0, result));
                }
              },
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _deleteProject(Map<String, dynamic> project) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Eliminar proyecto'),
        content: Text('¿Eliminar "${project['name']}"? Esta acción no se puede deshacer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancelar')),
          TextButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Eliminar', style: TextStyle(color: CkColors.error500)),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    final repo = ref.read(businessRepositoryProvider);
    final ok = await repo.deleteClientProject(project['id'] as int);
    if (ok && mounted) {
      setState(() => _projects.removeWhere((p) => p['id'] == project['id']));
    }
  }

  // ── Save / Delete ─────────────────────────────────────────────────────────

  Map<String, dynamic> _buildPayload() => {
    'first_name': _firstNameCtrl.text.trim(),
    'last_name': _lastNameCtrl.text.trim(),
    if (_companyCtrl.text.trim().isNotEmpty) 'company': _companyCtrl.text.trim(),
    if (_phoneCtrl.text.trim().isNotEmpty) 'phone': _phoneCtrl.text.trim(),
    if (_emailCtrl.text.trim().isNotEmpty) 'email': _emailCtrl.text.trim(),
    if (_cityCtrl.text.trim().isNotEmpty) 'city': _cityCtrl.text.trim(),
    if (_countryCtrl.text.trim().isNotEmpty) 'country': _countryCtrl.text.trim(),
    if (_addressCtrl.text.trim().isNotEmpty) 'address': _addressCtrl.text.trim(),
    'social_links': jsonEncode(_socialLinks.map((s) => s.toJson()).toList()),
    'custom_fields': jsonEncode(_customFields.map((f) => f.toJson()).toList()),
    'greg_summary': _notesCtrl.text.trim(),
    if (_birthday != null) 'birthday': _birthday!.toIso8601String().split('T').first,
    if (_source != null) 'source': _source,
    if (_preferredLanguage != null) 'preferred_language': _preferredLanguage,
    'satisfaction_score': _satisfactionScore > 0 ? _satisfactionScore : null,
    if (_tags.isNotEmpty) 'tags': _tags.join(','),
    if (_followUpDate != null) 'follow_up_date': _followUpDate!.toIso8601String().split('T').first,
  };

  Future<void> _saveAll() async {
    final firstName = _firstNameCtrl.text.trim();
    if (firstName.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('El nombre es requerido')),
      );
      return;
    }

    setState(() => _saving = true);
    final repo = ref.read(businessRepositoryProvider);

    // ── CREATE ──────────────────────────────────────────────────────────────
    if (_isNew) {
      final businessData = ref.read(businessProvider).value;
      final businessId = businessData?.businessProfile?['id'];
      if (businessId == null) {
        setState(() => _saving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No se encontró el negocio')),
        );
        return;
      }

      final payload = _buildPayload()..['business_id'] = businessId;
      final result = await repo.createBusinessClient(payload);

      if (mounted) {
        setState(() => _saving = false);
        if (result != null) {
          ref.invalidate(businessProvider);
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: const Text('Cliente creado'),
              backgroundColor: _kGreen,
              behavior: SnackBarBehavior.floating,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
            ),
          );
        } else {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Error creando cliente')),
          );
        }
      }
      return;
    }

    // ── UPDATE ──────────────────────────────────────────────────────────────
    final rawId = widget.client['business_client_id'] ?? widget.client['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) {
      setState(() => _saving = false);
      return;
    }

    await repo.updateBusinessClient(id, _buildPayload());

    if (mounted) {
      setState(() {
        _saving = false;
        _editMode = false;
        _origFirst = _firstNameCtrl.text.trim();
        _origLast = _lastNameCtrl.text.trim();
        _origCompany = _companyCtrl.text.trim();
        _origPhone = _phoneCtrl.text.trim();
        _origEmail = _emailCtrl.text.trim();
        _origCity = _cityCtrl.text.trim();
        _origCountry = _countryCtrl.text.trim();
        _origAddress = _addressCtrl.text.trim();
        _origSocialLinks = _socialLinks.map((s) => s.copy()).toList();
        _origCustomFields = _customFields.map((f) => f.copy()).toList();
      });
      ref.invalidate(businessProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Cambios guardados'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  Future<void> _saveNotes() async {
    setState(() => _savingNotes = true);
    final rawId = widget.client['business_client_id'] ?? widget.client['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) {
      setState(() => _savingNotes = false);
      return;
    }
    final repo = ref.read(businessRepositoryProvider);
    await repo.updateBusinessClient(id, {'greg_summary': _notesCtrl.text.trim()});
    if (mounted) {
      setState(() {
        _savingNotes = false;
        _editingNotes = false;
      });
      ref.invalidate(businessProvider);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Notas guardadas'),
          backgroundColor: _kGreen,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
        ),
      );
    }
  }

  Future<void> _deleteClient() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        backgroundColor: Theme.of(context).brightness == Brightness.dark
            ? _kSurfaceDark
            : CkColors.neutral0,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: _kRed.withOpacity(0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(HugeIcons.strokeRoundedLink01, color: _kRed, size: 20),
            ),
            const SizedBox(width: 12),
            Text(
              'Desvincular cliente',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700, fontSize: 17),
            ),
          ],
        ),
        content: Text(
          '¿Deseas desvincular a $_name de tu negocio? El cliente no será eliminado del sistema.',
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, height: 1.6, color: CkColors.neutral600),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text('Cancelar',
                style: TextStyle(fontFamily: 'GoogleSansFlex', color: CkColors.neutral600, fontWeight: FontWeight.w500)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: _kRed,
              foregroundColor: CkColors.neutral0,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
              elevation: 0,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text('Desvincular', style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600)),
          ),
        ],
      ),
    );

    if (confirm != true || !mounted) return;

    final rawId = widget.client['business_client_id'] ?? widget.client['id'];
    final id = rawId is int ? rawId : int.tryParse(rawId.toString());
    if (id == null) return;

    final repo = ref.read(businessRepositoryProvider);
    final success = await repo.deleteBusinessClient(id);

    if (mounted) {
      if (success) {
        ref.invalidate(businessProvider);
        Navigator.of(context).pop();
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('Cliente desvinculado'),
            backgroundColor: _kGreen,
            behavior: SnackBarBehavior.floating,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Error al desvincular el cliente')),
        );
      }
    }
  }

  Future<bool> _onWillPop() async {
    if (_editMode && _hasChanges) {
      final result = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? _kSurfaceDark
              : CkColors.neutral0,
          title: Text('¿Descartar cambios?',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w700)),
          content: Text(
            'Tienes cambios sin guardar. ¿Deseas descartarlos?',
            style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral600, height: 1.5),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text('Seguir editando',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: _kIndigo, fontWeight: FontWeight.w600)),
            ),
            TextButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('Descartar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', color: _kRed, fontWeight: FontWeight.w500)),
            ),
          ],
        ),
      );
      return result ?? false;
    }
    return true;
  }

  void _toggleEditMode() {
    if (_editMode) {
      // Cancel edit — show discard dialog if changes
      if (_hasChanges) {
        _onWillPop().then((discard) {
          if (discard && mounted) {
            // Reset controllers to original
            _firstNameCtrl.text = _origFirst;
            _lastNameCtrl.text = _origLast;
            _companyCtrl.text = _origCompany;
            _phoneCtrl.text = _origPhone;
            _emailCtrl.text = _origEmail;
            _cityCtrl.text = _origCity;
            _countryCtrl.text = _origCountry;
            _addressCtrl.text = _origAddress;
            _socialLinks = _origSocialLinks.map((s) => s.copy()).toList();
            _customFields = _origCustomFields.map((f) => f.copy()).toList();
            setState(() => _editMode = false);
          }
        });
      } else {
        setState(() => _editMode = false);
      }
    } else {
      setState(() => _editMode = true);
    }
  }

  // ── Date picker helpers ───────────────────────────────────────────────────

  Future<void> _pickBirthday() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _birthday ?? DateTime(now.year - 25),
      firstDate: DateTime(1920),
      lastDate: now,
      helpText: 'Fecha de nacimiento',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(primary: _kIndigo),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _birthday = picked);
  }

  Future<void> _pickFollowUp() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _followUpDate ?? now.add(const Duration(days: 7)),
      firstDate: now.subtract(const Duration(days: 365)),
      lastDate: now.add(const Duration(days: 365 * 3)),
      helpText: 'Fecha de seguimiento',
      builder: (ctx, child) => Theme(
        data: Theme.of(ctx).copyWith(
          colorScheme: const ColorScheme.dark(primary: _kGreen),
        ),
        child: child!,
      ),
    );
    if (picked != null) setState(() => _followUpDate = picked);
  }

  // ── Build ─────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final businessData = ref.watch(businessProvider).value;
    final allLeads = businessData?.recentLeads ?? [];
    final clientLeads = _getClientLeads(allLeads);

    return PopScope(
      canPop: _isNew || !_editMode || !_hasChanges,
      onPopInvoked: (didPop) async {
        if (!didPop && _editMode && _hasChanges && !_isNew) {
          final discard = await _onWillPop();
          if (discard && mounted) Navigator.of(context).pop();
        }
      },
      child: Scaffold(
        backgroundColor: isDark ? _kBgDark : _kBgLight,
        // App bar simple — back + name + edit toggle. Reemplaza el
        // SliverAppBar con banner gradient + diagonal pattern por un
        // header limpio que matchea el patron del lead detail.
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            icon: Icon(
              HugeIcons.strokeRoundedArrowLeft01,
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              size: 22,
            ),
            onPressed: () async {
              if (_editMode && _hasChanges) {
                final discard = await _onWillPop();
                if (discard && mounted) Navigator.of(context).pop();
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          title: Text(
            _isNew ? 'Nuevo Cliente' : (_name.isNotEmpty ? _name : 'Cliente'),
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
              color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
              fontWeight: FontWeight.w700,
              fontSize: 17,
            ),
          ),
          actions: [
            if (!_isNew && _editMode)
              IconButton(
                icon: Icon(
                  HugeIcons.strokeRoundedCancel01,
                  color: isDark ? CkColors.neutral0 : CkColors.neutral1000,
                  size: 20,
                ),
                onPressed: _toggleEditMode,
              ),
          ],
        ),
        floatingActionButton: _editMode
            ? FloatingActionButton.extended(
                onPressed: _saving ? null : _saveAll,
                backgroundColor: _kIndigo,
                foregroundColor: CkColors.neutral0,
                elevation: 6,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                icon: _saving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          valueColor: AlwaysStoppedAnimation(CkColors.neutral0),
                        ),
                      )
                    : const Icon(HugeIcons.strokeRoundedCheckmarkCircle01),
                label: Text(
                  _saving ? 'Guardando...' : (_isNew ? 'Crear cliente' : 'Guardar cambios'),
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontWeight: FontWeight.w600, fontSize: 15),
                ),
              )
            : null,
        body: Column(
          children: [
            Expanded(
              child: ListView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics(),
                ),
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                children: [
                  // ── Hero centrado (avatar + name + subtitle) ──
                  DsContactHero(
                    name: _name.isNotEmpty
                        ? _name
                        : (_isNew ? 'Nuevo Cliente' : 'Cliente'),
                    avatarUrl: _imageUrl,
                    subtitle: _buildHeroSubtitle(),
                  ),

                  // Personal info
                  _buildPersonalSection(isDark),
                  const SizedBox(height: 12),

                  // Contact
                  _buildContactSection(isDark),
                  const SizedBox(height: 12),

                  // Social links
                  _buildSocialSection(isDark),
                  const SizedBox(height: 12),

                  // Source + satisfaction + tags + follow-up
                  _buildSourceSection(isDark),
                  const SizedBox(height: 12),
                  _buildSatisfactionSection(isDark),
                  const SizedBox(height: 12),
                  _buildTagsSection(isDark),
                  const SizedBox(height: 12),
                  _buildFollowUpSection(isDark),
                  const SizedBox(height: 12),

                  // Custom fields
                  _buildCustomFieldsSection(isDark),
                  const SizedBox(height: 12),

                  // Notes
                  _buildNotesSection(isDark),
                  const SizedBox(height: 12),

                  // Projects
                  if (!_isNew) ...[
                    _buildProjectsSection(isDark),
                    const SizedBox(height: 12),
                  ],

                  // Activity, Invoices, Files Tabs
                  if (!_editMode && !_isNew) ...[
                    _buildBottomTabsSection(
                        isDark, clientLeads, businessData?.quotes ?? []),
                    const SizedBox(height: 12),
                  ],

                  // Danger Zone
                  if (!_isNew) _buildDangerZone(isDark),
                ],
              ),
            ),

            // ── Bottom action bar (Figma) ────────────────────────
            // [Call] [WhatsApp] [Schedule] + [Edit pill]
            if (!_editMode)
              DsBottomActionBar(
                leadingActions: [
                  if (_origPhone.isNotEmpty)
                    DsBarIcon(
                      icon: HugeIcons.strokeRoundedCall,
                      iconColor: CkColors.success500,
                      onTap: () => _launch('tel:$_origPhone'),
                    ),
                  if (_origPhone.isNotEmpty)
                    DsBarIcon(
                      icon: HugeIcons.strokeRoundedWhatsapp,
                      iconColor: CkColors.success500,
                      onTap: () => _launch(
                        'https://wa.me/${_origPhone.replaceAll(RegExp(r'[^\d+]'), '')}',
                      ),
                    ),
                  DsBarIcon(
                    icon: HugeIcons.strokeRoundedCalendarAdd02,
                    onTap: _handleScheduleCall,
                  ),
                ],
                primary: DsBarPrimary(
                  icon: HugeIcons.strokeRoundedEdit01,
                  label: 'Editar',
                  onTap: _toggleEditMode,
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Subtitle del hero: combina company + city/country en una linea.
  String? _buildHeroSubtitle() {
    final company = _companyCtrl.text.trim();
    final city = _cityCtrl.text.trim();
    final country = _countryCtrl.text.trim();
    final location = [city, country].where((s) => s.isNotEmpty).join(', ');
    final parts = [
      if (company.isNotEmpty) company,
      if (location.isNotEmpty) location,
      if (_isRegisteredUser) 'Cliente registrado',
    ];
    if (parts.isEmpty) return _clientSince;
    return parts.join('  •  ');
  }

  Future<void> _handleScheduleCall() async {
    final biz = ref.read(businessProvider).value?.businessProfile;
    if (biz == null) return;
    final rawBiz = biz['id'];
    final businessId = rawBiz is int
        ? rawBiz
        : int.tryParse('${rawBiz ?? ''}');
    if (businessId == null) return;
    final rawClientId = widget.client['id'] ?? widget.client['client_id'];
    final contactId = rawClientId is int
        ? rawClientId
        : int.tryParse('${rawClientId ?? ''}');
    if (contactId == null) return;
    final name = [
      widget.client['first_name'] ?? '',
      widget.client['last_name'] ?? '',
    ].where((s) => s.toString().isNotEmpty).join(' ').trim();
    await ScheduleCallSheet.show(
      context,
      businessId: businessId,
      prefilledContactId: contactId,
      prefilledContactName: name.isEmpty ? null : name,
    );
  }

  // ── Personal Section ──────────────────────────────────────────────────────

  Widget _buildPersonalSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedUser,
      iconColor: _kIndigo,
      title: 'Información Personal',
      trailing: _editMode ? null : GestureDetector(
        onTap: _toggleEditMode,
        child: Icon(HugeIcons.strokeRoundedEdit01, size: 16, color: CkColors.neutral400),
      ),
      child: _editMode ? _buildPersonalEdit(isDark) : GestureDetector(
        onTap: _toggleEditMode,
        behavior: HitTestBehavior.opaque,
        child: _buildPersonalRead(),
      ),
    );
  }

  Widget _buildPersonalRead() {
    final company = widget.client['company'] ?? widget.client['organization'];
    final birthday = _birthday;
    final lang = _preferredLanguage ?? widget.client['preferred_language']?.toString();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _name,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 20, fontWeight: FontWeight.w700),
        ),
        if (company != null && company.toString().isNotEmpty) ...[
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedBuilding01, size: 14, color: CkColors.neutral500),
              const SizedBox(width: 6),
              Text(
                company.toString(),
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral600),
              ),
            ],
          ),
        ],
        if (birthday != null) ...[
          const SizedBox(height: 8),
          _ContactRow(
            icon: HugeIcons.strokeRoundedBirthdayCake,
            iconColor: _kIndigo,
            value:
                '${_formatDate(birthday)}  •  ${_calcAge(birthday)} años',
          ),
        ],
        if (lang != null && lang.isNotEmpty) ...[
          const SizedBox(height: 8),
          _ContactRow(
            icon: HugeIcons.strokeRoundedGlobe,
            iconColor: _kIndigo,
            value: lang,
          ),
        ],
      ],
    );
  }

  Widget _buildPersonalEdit(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: _EditField(
                label: 'Nombre *',
                controller: _firstNameCtrl,
                isDark: isDark,
                hint: 'Nombre',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _EditField(
                label: 'Apellido *',
                controller: _lastNameCtrl,
                isDark: isDark,
                hint: 'Apellido',
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        _EditField(
          label: 'Empresa / Organización',
          controller: _companyCtrl,
          isDark: isDark,
          hint: 'Nombre de empresa',
          prefixIcon: HugeIcons.strokeRoundedBuilding01,
        ),
        const SizedBox(height: 12),
        // Birthday picker
        GestureDetector(
          onTap: _pickBirthday,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
            decoration: BoxDecoration(
              color: isDark
                  ? CkColors.neutral0.withOpacity(0.05)
                  : CkColors.neutral1000.withOpacity(0.03),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              children: [
                Icon(HugeIcons.strokeRoundedBirthdayCake, size: 18, color: CkColors.neutral500),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _birthday != null
                        ? '${_formatDate(_birthday!)}  •  ${_calcAge(_birthday!)} años'
                        : 'Fecha de nacimiento',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: _birthday != null
                          ? null
                          : CkColors.neutral500,
                    ),
                  ),
                ),
                if (_birthday != null)
                  GestureDetector(
                    onTap: () => setState(() => _birthday = null),
                    child: const Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: CkColors.neutral500),
                  ),
                if (_birthday == null)
                  const Icon(HugeIcons.strokeRoundedCalendar01, size: 16, color: CkColors.neutral500),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Language dropdown
        _buildDropdown(
          isDark: isDark,
          label: 'Idioma preferido',
          value: _preferredLanguage,
          items: _kLanguages,
          icon: HugeIcons.strokeRoundedGlobe,
          onChanged: (v) => setState(() => _preferredLanguage = v),
        ),
      ],
    );
  }

  // ── Contact Section ───────────────────────────────────────────────────────

  Widget _buildContactSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedCall,
      iconColor: _kGreen,
      title: 'Contacto',
      trailing: _editMode ? null : GestureDetector(
        onTap: _toggleEditMode,
        child: Icon(HugeIcons.strokeRoundedEdit01, size: 16, color: CkColors.neutral400),
      ),
      child: _editMode ? _buildContactEdit(isDark) : GestureDetector(
        onTap: _toggleEditMode,
        behavior: HitTestBehavior.opaque,
        child: _buildContactRead(),
      ),
    );
  }

  Widget _buildContactRead() {
    final phone = widget.client['phone']?.toString() ?? '';
    final email = widget.client['email']?.toString() ?? '';
    final address = widget.client['address']?.toString() ?? '';
    final city = widget.client['city']?.toString() ?? '';
    final country = widget.client['country']?.toString() ?? '';
    final location = [city, country].where((s) => s.isNotEmpty).join(', ');

    final hasAny = phone.isNotEmpty || email.isNotEmpty || address.isNotEmpty || location.isNotEmpty;

    if (!hasAny) {
      return _EmptyHint(text: 'Sin información de contacto');
    }

    return Column(
      children: [
        if (phone.isNotEmpty)
          _ContactRow(
            icon: HugeIcons.strokeRoundedCall,
            iconColor: _kGreen,
            value: phone,
            onTap: () => _launch('tel:$phone'),
            copyValue: phone,
            onCopy: () => _copyToClipboard(phone, 'Teléfono'),
          ),
        if (email.isNotEmpty) ...[
          if (phone.isNotEmpty) const SizedBox(height: 10),
          _ContactRow(
            icon: HugeIcons.strokeRoundedMail01,
            iconColor: _kGreen,
            value: email,
            onTap: () => _launch('mailto:$email'),
            copyValue: email,
            onCopy: () => _copyToClipboard(email, 'Email'),
          ),
        ],
        if (address.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ContactRow(
            icon: HugeIcons.strokeRoundedLocation01,
            iconColor: _kGreen,
            value: address,
          ),
        ],
        if (location.isNotEmpty) ...[
          const SizedBox(height: 10),
          _ContactRow(
            icon: HugeIcons.strokeRoundedMaps,
            iconColor: _kGreen,
            value: location,
          ),
        ],
      ],
    );
  }

  Widget _buildContactEdit(bool isDark) {
    return Column(
      children: [
        _EditField(
          label: 'Teléfono',
          controller: _phoneCtrl,
          isDark: isDark,
          hint: '+1 555 000 0000',
          prefixIcon: HugeIcons.strokeRoundedCall,
          keyboardType: TextInputType.phone,
        ),
        const SizedBox(height: 12),
        _EditField(
          label: 'Email',
          controller: _emailCtrl,
          isDark: isDark,
          hint: 'correo@ejemplo.com',
          prefixIcon: HugeIcons.strokeRoundedMail01,
          keyboardType: TextInputType.emailAddress,
        ),
        const SizedBox(height: 12),
        _EditField(
          label: 'Dirección',
          controller: _addressCtrl,
          isDark: isDark,
          hint: 'Calle, número, piso...',
          prefixIcon: HugeIcons.strokeRoundedLocation01,
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _EditField(
                label: 'Ciudad',
                controller: _cityCtrl,
                isDark: isDark,
                hint: 'Ciudad',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _EditField(
                label: 'País',
                controller: _countryCtrl,
                isDark: isDark,
                hint: 'País',
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ── Social Section (dynamic) ──────────────────────────────────────────────

  Widget _buildSocialSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedShare01,
      iconColor: CkColors.info500,
      title: 'Redes Sociales',
      trailing: _editMode ? null : GestureDetector(
        onTap: _toggleEditMode,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: CkColors.info500.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: CkColors.info500),
              const SizedBox(width: 4),
              Text('Editar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.info500, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
      child: _editMode ? _buildSocialEdit(isDark) : GestureDetector(
        onTap: _toggleEditMode,
        behavior: HitTestBehavior.opaque,
        child: _buildSocialRead(),
      ),
    );
  }

  Widget _buildSocialRead() {
    if (_socialLinks.isEmpty) return _EmptyHint(text: 'Sin redes sociales');
    return Column(
      children: List.generate(_socialLinks.length, (i) {
        final link = _socialLinks[i];
        final plat = _platformByName(link.platform);
        return Padding(
          padding: EdgeInsets.only(bottom: i < _socialLinks.length - 1 ? 10 : 0),
          child: _ContactRow(
            iconWidget: plat.icon,
            value: link.handle,
            onTap: () => _launch(plat.buildUrl(link.handle)),
            copyValue: link.handle,
            onCopy: () => _copyToClipboard(link.handle, link.platform),
          ),
        );
      }),
    );
  }

  Widget _buildSocialEdit(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...List.generate(_socialLinks.length, (i) {
          final link = _socialLinks[i];
          final plat = _platformByName(link.platform);
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                // Platform chip (tappable to change)
                GestureDetector(
                  onTap: () => _showPlatformPicker(i),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    decoration: BoxDecoration(
                      color: plat.color.withOpacity(0.1),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: plat.color.withOpacity(0.3)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        plat.icon,
                        const SizedBox(width: 6),
                        Text(
                          link.platform,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, fontWeight: FontWeight.w600,
                              color: plat.color),
                        ),
                        const SizedBox(width: 4),
                        Icon(HugeIcons.strokeRoundedArrowDown01, size: 14, color: plat.color),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                // Handle input
                Expanded(
                  child: TextFormField(
                    initialValue: link.handle,
                    onChanged: (v) => setState(() => _socialLinks[i].handle = v.trim()),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'usuario o URL',
                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral400),
                      filled: true,
                      fillColor: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral1000.withOpacity(0.03),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Delete button
                GestureDetector(
                  onTap: () => setState(() => _socialLinks.removeAt(i)),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kRed.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: _kRed),
                  ),
                ),
              ],
            ),
          );
        }),
        // Add button
        GestureDetector(
          onTap: () => _showPlatformPicker(null),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: CkColors.info500.withOpacity(0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: CkColors.info500.withOpacity(0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(HugeIcons.strokeRoundedAdd01, size: 16, color: CkColors.info500),
                const SizedBox(width: 6),
                Text('Agregar red social',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13, color: CkColors.info500, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  void _showPlatformPicker(int? indexToReplace) {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20))),
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              indexToReplace != null ? 'Cambiar plataforma' : 'Elegir plataforma',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 16, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _kPlatforms.map((p) {
                return GestureDetector(
                  onTap: () {
                    Navigator.pop(ctx);
                    setState(() {
                      if (indexToReplace != null) {
                        _socialLinks[indexToReplace].platform = p.name;
                      } else {
                        _socialLinks.add(_SocialLink(platform: p.name, handle: ''));
                      }
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                    decoration: BoxDecoration(
                      color: p.color.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: p.color.withOpacity(0.25)),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        p.icon,
                        const SizedBox(width: 6),
                        Text(p.name,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: p.color)),
                      ],
                    ),
                  ),
                );
              }).toList(),
            ),
          ],
        ),
      ),
    );
  }

  // ── Custom Fields Section ─────────────────────────────────────────────────

  Widget _buildCustomFieldsSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedFilter,
      iconColor: _kPurple,
      title: 'Campos Personalizados',
      trailing: _editMode ? null : GestureDetector(
        onTap: _toggleEditMode,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _kPurple.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: _kPurple),
              const SizedBox(width: 4),
              Text('Editar', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _kPurple, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
      child: _editMode ? _buildCustomFieldsEdit(isDark) : GestureDetector(
        onTap: _toggleEditMode,
        behavior: HitTestBehavior.opaque,
        child: _buildCustomFieldsRead(isDark),
      ),
    );
  }

  Widget _buildCustomFieldsRead(bool isDark) {
    if (_customFields.isEmpty) return _EmptyHint(text: 'Sin campos personalizados');
    return Column(
      children: List.generate(_customFields.length, (i) {
        final f = _customFields[i];
        if (f.label.startsWith('file:')) return const SizedBox.shrink();
        if (f.label.isEmpty && f.value.isEmpty) return const SizedBox.shrink();
        return Padding(
          padding: EdgeInsets.only(bottom: i < _customFields.length - 1 ? 10 : 0),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: _kPurple.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Icon(HugeIcons.strokeRoundedTag01, size: 14, color: _kPurple),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      f.label,
                      style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11, fontWeight: FontWeight.w600,
                          color: CkColors.neutral500, letterSpacing: 0.3),
                    ),
                    const SizedBox(height: 2),
                    Text(f.value, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14)),
                  ],
                ),
              ),
              GestureDetector(
                onTap: () => _copyToClipboard(f.value, f.label),
                child: Icon(HugeIcons.strokeRoundedCopy01, size: 14, color: CkColors.neutral400),
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildCustomFieldsEdit(bool isDark) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ...List.generate(_customFields.length, (i) {
          final f = _customFields[i];
          if (f.label.startsWith('file:')) return const SizedBox.shrink();
          return Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              children: [
                // Label input
                Expanded(
                  flex: 2,
                  child: TextFormField(
                    initialValue: f.label,
                    onChanged: (v) => setState(() => _customFields[i].label = v),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Etiqueta',
                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral400),
                      filled: true,
                      fillColor: _kPurple.withOpacity(0.05),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _kPurple.withOpacity(0.2)),
                      ),
                      enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide(color: _kPurple.withOpacity(0.2)),
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Value input
                Expanded(
                  flex: 3,
                  child: TextFormField(
                    initialValue: f.value,
                    onChanged: (v) => setState(() => _customFields[i].value = v),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13),
                    decoration: InputDecoration(
                      hintText: 'Valor',
                      hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral400),
                      filled: true,
                      fillColor: isDark ? CkColors.neutral0.withOpacity(0.04) : CkColors.neutral1000.withOpacity(0.03),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                // Delete
                GestureDetector(
                  onTap: () => setState(() => _customFields.removeAt(i)),
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: _kRed.withOpacity(0.08),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: _kRed),
                  ),
                ),
              ],
            ),
          );
        }),
        // Add button
        GestureDetector(
          onTap: () => setState(() => _customFields.add(_CustomField(label: '', value: ''))),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: _kPurple.withOpacity(0.07),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: _kPurple.withOpacity(0.25)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(HugeIcons.strokeRoundedAdd01, size: 16, color: _kPurple),
                const SizedBox(width: 6),
                Text('Agregar campo',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                        fontSize: 13, color: _kPurple, fontWeight: FontWeight.w500)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ── Projects Section ──────────────────────────────────────────────────────

  Widget _buildProjectsSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedRocket01,
      iconColor: _kIndigo,
      title: 'Proyectos',
      trailing: GestureDetector(
        onTap: _showCreateProjectDialog,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: _kIndigo.withOpacity(0.1),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: _kIndigo),
              const SizedBox(width: 4),
              Text('Nuevo', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _kIndigo, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
      child: _loadingProjects
          ? const Center(child: Padding(padding: EdgeInsets.all(16), child: CircularProgressIndicator()))
          : _projects.isEmpty
              ? _EmptyHint(text: 'Sin proyectos. Crea uno para hacer seguimiento.')
              : Column(
                  children: _projects.map((p) => _buildProjectCard(p, isDark)).toList(),
                ),
    );
  }

  Widget _buildProjectCard(Map<String, dynamic> project, bool isDark) {
    final id = project['id'] as int;
    final emoji = project['cover_emoji']?.toString() ?? '📁';
    final name = project['name']?.toString() ?? 'Proyecto';
    final colorStr = project['color']?.toString() ?? '#6366F1';
    Color projectColor = _kIndigo;
    try {
      projectColor = Color(int.parse(colorStr.replaceFirst('#', '0xFF')));
    } catch (_) {}
    final status = project['status']?.toString() ?? 'active';
    final taskCount = (project['task_count'] as int?) ?? 0;

    final isExpanded = _expandedProjectId == id;
    final milestones = _milestones[id] ?? [];
    final isLoadingM = _loadingMilestones[id] ?? false;
    final total = milestones.length;
    final done = milestones.where((m) => m['is_completed'] == true).length;
    final progress = total > 0 ? done / total : 0.0;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral50,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: projectColor.withOpacity(0.35), width: 1.5),
      ),
      child: Column(
        children: [
          // ── Header row ──────────────────────────────────────────────────
          InkWell(
            borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
            onTap: () async {
              setState(() {
                _expandedProjectId = isExpanded ? null : id;
              });
              if (!isExpanded && !_milestones.containsKey(id)) {
                await _loadMilestones(id);
              }
            },
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 38, height: 38,
                        decoration: BoxDecoration(
                          color: projectColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(child: Text(emoji, style: const TextStyle(fontSize: 20))),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(name,
                              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 14, fontWeight: FontWeight.w600,
                                color: isDark ? CkColors.neutral0 : CkColors.black87,
                              ),
                              maxLines: 1, overflow: TextOverflow.ellipsis,
                            ),
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                _ProjectStatusChip(status: status),
                                if (taskCount > 0) ...[
                                  const SizedBox(width: 8),
                                  Row(children: [
                                    Icon(HugeIcons.strokeRoundedCheckmarkSquare01, size: 12, color: CkColors.neutral500),
                                    const SizedBox(width: 3),
                                    Text('$taskCount tareas',
                                      style: TextStyle(fontSize: 11, color: CkColors.neutral500)),
                                  ]),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                      // Actions: delete
                      PopupMenuButton<String>(
                        icon: Icon(HugeIcons.strokeRoundedMoreVertical, size: 18, color: CkColors.neutral500),
                        onSelected: (val) {
                          if (val == 'delete') _deleteProject(project);
                        },
                        itemBuilder: (_) => [
                          const PopupMenuItem(value: 'delete', child: Row(
                            children: [
                              Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500, size: 18),
                              SizedBox(width: 8),
                              Text('Eliminar', style: TextStyle(color: CkColors.error500)),
                            ],
                          )),
                        ],
                      ),
                      Icon(
                        isExpanded ? HugeIcons.strokeRoundedArrowUp01 : HugeIcons.strokeRoundedArrowDown01,
                        size: 20, color: CkColors.neutral500,
                      ),
                    ],
                  ),
                  // ── Milestone progress bar ─────────────────────────────
                  if (total > 0) ...[
                    const SizedBox(height: 10),
                    Row(
                      children: [
                        Expanded(
                          child: ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: progress,
                              backgroundColor: projectColor.withOpacity(0.12),
                              valueColor: AlwaysStoppedAnimation<Color>(projectColor),
                              minHeight: 5,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text('$done/$total',
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11, fontWeight: FontWeight.w600,
                            color: projectColor,
                          ),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ),

          // ── Expanded milestones ──────────────────────────────────────────
          if (isExpanded) ...[
            Divider(height: 1, color: projectColor.withOpacity(0.2)),
            if (isLoadingM)
              const Padding(
                padding: EdgeInsets.all(12),
                child: Center(child: SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))),
              )
            else
              _buildMilestoneList(id, milestones, projectColor, isDark),
          ],
        ],
      ),
    );
  }

  Widget _buildMilestoneList(
    int projectId,
    List<Map<String, dynamic>> milestones,
    Color projectColor,
    bool isDark,
  ) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Hitos', style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11, fontWeight: FontWeight.w700, color: CkColors.neutral500,
            letterSpacing: 0.5,
          )),
          const SizedBox(height: 6),
          if (milestones.isEmpty)
            Text('Sin hitos aún', style: TextStyle(fontSize: 13, color: CkColors.neutral500)),
          ...milestones.map((m) {
            final mid = m['id'] as int;
            final isDone = m['is_completed'] as bool? ?? false;
            final title = m['title']?.toString() ?? '';
            final dueRaw = m['due_date']?.toString();
            DateTime? due;
            if (dueRaw != null) due = DateTime.tryParse(dueRaw);
            final isPast = due != null && !isDone && due.isBefore(DateTime.now());
            return InkWell(
              onTap: () => _toggleMilestone(projectId, m),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 22, height: 22,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: isDone ? projectColor : Colors.transparent,
                        border: Border.all(
                          color: isDone ? projectColor : CkColors.neutral400,
                          width: 2,
                        ),
                      ),
                      child: isDone
                          ? const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 13, color: CkColors.neutral0)
                          : null,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(title,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: isDone
                                  ? CkColors.neutral500
                                  : (isDark ? CkColors.neutral0 : CkColors.black87),
                              decoration: isDone ? TextDecoration.lineThrough : null,
                            ),
                          ),
                          if (due != null)
                            Text(
                              _formatDate(due),
                              style: TextStyle(
                                fontSize: 11,
                                color: isPast ? _kRed : CkColors.neutral500,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            );
          }),
          const SizedBox(height: 8),
          // Add milestone button
          GestureDetector(
            onTap: () => _showAddMilestoneDialog(projectId),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: projectColor.withOpacity(0.08),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: projectColor.withOpacity(0.2)),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(HugeIcons.strokeRoundedAdd01, size: 15, color: projectColor),
                  const SizedBox(width: 5),
                  Text('Agregar hito',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: projectColor, fontWeight: FontWeight.w500)),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showAddMilestoneDialog(int projectId) async {
    final businessId = ref.read(businessProvider).value?.businessProfile?['id'];
    if (businessId == null) return;
    String title = '';
    DateTime? dueDate;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlg) => AlertDialog(
          backgroundColor: Theme.of(context).brightness == Brightness.dark
              ? CkColors.neutral800 : CkColors.neutral0,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Nuevo Hito', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                autofocus: true,
                decoration: const InputDecoration(
                  hintText: 'Nombre del hito',
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => title = v,
              ),
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: DateTime.now(),
                    firstDate: DateTime.now().subtract(const Duration(days: 365)),
                    lastDate: DateTime.now().add(const Duration(days: 365 * 3)),
                  );
                  if (picked != null) setDlg(() => dueDate = picked);
                },
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    border: Border.all(color: CkColors.neutral400),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(HugeIcons.strokeRoundedCalendar01, size: 16, color: CkColors.neutral600),
                      const SizedBox(width: 8),
                      Text(
                        dueDate != null ? _formatDate(dueDate!) : 'Fecha límite (opcional)',
                        style: TextStyle(color: dueDate != null ? null : CkColors.neutral500),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancelar')),
            FilledButton(
              onPressed: () async {
                if (title.trim().isEmpty) return;
                Navigator.pop(ctx);
                final repo = ref.read(businessRepositoryProvider);
                final data = <String, dynamic>{
                  'business_id': businessId is int ? businessId : int.tryParse(businessId.toString()),
                  'title': title.trim(),
                  if (dueDate != null) 'due_date': dueDate!.toIso8601String().split('T').first,
                  'sort_order': (_milestones[projectId]?.length ?? 0),
                };
                final result = await repo.createMilestone(projectId, data);
                if (result != null && mounted) {
                  setState(() {
                    _milestones[projectId] = [...(_milestones[projectId] ?? []), result];
                  });
                }
              },
              child: const Text('Crear'),
            ),
          ],
        ),
      ),
    );
  }

  // ── Source Section ────────────────────────────────────────────────────────

  Widget _buildSourceSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedCursor01,
      iconColor: _kAmber,
      title: 'Fuente del Cliente',
      trailing: _editMode ? null : GestureDetector(
        onTap: _toggleEditMode,
        child: Icon(HugeIcons.strokeRoundedEdit01, size: 16, color: CkColors.neutral400),
      ),
      child: _editMode ? _buildSourceEdit(isDark) : GestureDetector(
        onTap: _toggleEditMode,
        behavior: HitTestBehavior.opaque,
        child: _buildSourceRead(isDark),
      ),
    );
  }

  Widget _buildSourceRead(bool isDark) {
    final source = _source ?? widget.client['source']?.toString() ?? '';
    if (source.isEmpty) return _EmptyHint(text: 'Sin fuente registrada');

    return Wrap(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
          decoration: BoxDecoration(
            color: _kAmber.withOpacity(0.12),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: _kAmber.withOpacity(0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedCursor01, size: 14, color: _kAmber),
              const SizedBox(width: 6),
              Text(
                source,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _kAmber,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSourceEdit(bool isDark) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: _kSources.map((source) {
        final isSelected = _source == source;
        return GestureDetector(
          onTap: () => setState(() => _source = isSelected ? null : source),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isSelected ? _kAmber.withOpacity(0.15) : Colors.transparent,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: isSelected ? _kAmber : CkColors.neutral500.withOpacity(0.3),
                width: isSelected ? 1.5 : 1,
              ),
            ),
            child: Text(
              source,
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: isSelected ? FontWeight.w600 : FontWeight.w400,
                color: isSelected ? _kAmber : CkColors.neutral600,
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Satisfaction Section ──────────────────────────────────────────────────

  Widget _buildSatisfactionSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedSmile,
      iconColor: _kAmber,
      title: 'Satisfacción',
      child: _buildSatisfactionContent(isDark),
    );
  }

  Widget _buildSatisfactionContent(bool isDark) {
    const moodLabels = ['', 'Muy insatisfecho', 'Insatisfecho', 'Neutral', 'Satisfecho', 'Muy satisfecho'];
    const moodColors = [CkColors.neutral500, _kRed, CkColors.error500, _kAmber, CkColors.success400, _kGreen];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(5, (i) {
            final star = i + 1;
            final filled = star <= _satisfactionScore;
            return GestureDetector(
              onTap: () => setState(() =>
                  _satisfactionScore = _satisfactionScore == star ? 0 : star),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 200),
                  child: Icon(
                    filled ? HugeIcons.strokeRoundedStar : HugeIcons.strokeRoundedStarOff,
                    key: ValueKey(filled),
                    size: 36,
                    color: filled ? _kAmber : CkColors.neutral500.withOpacity(0.3),
                  ),
                ),
              ),
            );
          }),
        ),
        if (_satisfactionScore > 0) ...[
          const SizedBox(height: 10),
          Center(
            child: Text(
              moodLabels[_satisfactionScore],
              style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: moodColors[_satisfactionScore],
              ),
            ),
          ),
          const SizedBox(height: 10),
          // Progress bar
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: _satisfactionScore / 5,
              minHeight: 6,
              backgroundColor: CkColors.neutral500.withOpacity(0.15),
              valueColor: AlwaysStoppedAnimation(moodColors[_satisfactionScore]),
            ),
          ),
        ],
        if (_satisfactionScore == 0)
          Center(
            child: Text(
              'Toca una estrella para calificar',
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500),
            ),
          ),
      ],
    );
  }

  // ── Tags Section ──────────────────────────────────────────────────────────

  Widget _buildTagsSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedTag01,
      iconColor: _kPurple,
      title: 'Etiquetas',
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: _kAvailableTags.map((tag) {
          final selected = _tags.contains(tag);
          return GestureDetector(
            onTap: () => setState(() {
              if (selected) {
                _tags.remove(tag);
              } else {
                _tags.add(tag);
              }
            }),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
              decoration: BoxDecoration(
                color: selected ? _kPurple.withOpacity(0.15) : Colors.transparent,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: selected ? _kPurple : CkColors.neutral500.withOpacity(0.3),
                  width: selected ? 1.5 : 1,
                ),
              ),
              child: Text(
                tag,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected ? _kPurple : CkColors.neutral600,
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  // ── Follow-up Section ─────────────────────────────────────────────────────

  Widget _buildFollowUpSection(bool isDark) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedCalendar01,
      iconColor: _kGreen,
      title: 'Seguimiento',
      child: _buildFollowUpContent(isDark),
    );
  }

  Widget _buildFollowUpContent(bool isDark) {
    if (_followUpDate == null) {
      return GestureDetector(
        onTap: _pickFollowUp,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            color: _kGreen.withOpacity(0.08),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: _kGreen.withOpacity(0.2)),
          ),
          child: Row(
            children: [
              const Icon(HugeIcons.strokeRoundedAddCircle, color: _kGreen, size: 18),
              const SizedBox(width: 8),
              Text(
                'Programar seguimiento',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                    fontSize: 14, color: _kGreen, fontWeight: FontWeight.w500),
              ),
            ],
          ),
        ),
      );
    }

    final isPast = _followUpDate!.isBefore(DateTime.now());
    final color = isPast ? _kRed : _kGreen;

    return Row(
      children: [
        Expanded(
          child: GestureDetector(
            onTap: _pickFollowUp,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              decoration: BoxDecoration(
                color: color.withOpacity(0.08),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: color.withOpacity(0.3)),
              ),
              child: Row(
                children: [
                  Icon(
                    isPast ? HugeIcons.strokeRoundedAlert01 : HugeIcons.strokeRoundedCalendar01,
                    color: color,
                    size: 18,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _formatDate(_followUpDate!),
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                        if (isPast)
                          Text(
                            'Seguimiento pendiente',
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                                fontSize: 11, color: _kRed.withOpacity(0.7)),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () => setState(() => _followUpDate = null),
          child: Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: CkColors.neutral500.withOpacity(0.1),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: CkColors.neutral500),
          ),
        ),
      ],
    );
  }

  // ── Notes Section ─────────────────────────────────────────────────────────

  Widget _buildNotesSection(bool isDark) {
    final showEditControls = _editMode || _editingNotes;

    Widget? trailing;
    if (!_editMode) {
      if (_editingNotes) {
        trailing = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextButton(
              onPressed: () => setState(() => _editingNotes = false),
              style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap),
              child: Text('Cancelar',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
            ),
            const SizedBox(width: 4),
            GestureDetector(
              onTap: _savingNotes ? null : _saveNotes,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                decoration: BoxDecoration(
                  color: _kIndigo,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: _savingNotes
                    ? const SizedBox(
                        width: 12,
                        height: 12,
                        child: CircularProgressIndicator(
                            strokeWidth: 1.5, color: CkColors.neutral0),
                      )
                    : Text('Guardar',
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 12,
                            color: CkColors.neutral0,
                            fontWeight: FontWeight.w600)),
              ),
            ),
          ],
        );
      } else {
        trailing = GestureDetector(
          onTap: () => setState(() => _editingNotes = true),
          child: Text(
            'Editar',
            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                fontSize: 12, color: _kIndigo, fontWeight: FontWeight.w500),
          ),
        );
      }
    }

    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedNote01,
      iconColor: _kIndigo,
      title: 'Greg',
      trailing: trailing,
      child: AnimatedCrossFade(
        duration: const Duration(milliseconds: 250),
        crossFadeState: showEditControls
            ? CrossFadeState.showSecond
            : CrossFadeState.showFirst,
        firstChild: _notesCtrl.text.trim().isEmpty
            ? _EmptyHint(text: 'Sin notas. Toca Editar para agregar.')
            : Text(
                _notesCtrl.text.trim(),
                style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, height: 1.65),
              ),
        secondChild: TextField(
          controller: _notesCtrl,
          maxLines: null,
          minLines: 4,
          decoration: InputDecoration(
            hintText: 'Escribe notas internas, resumen de conversaciones...',
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
            filled: true,
            fillColor: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral1000.withOpacity(0.03),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
        ),
      ),
    );
  }

  // ── Activity Section ──────────────────────────────────────────────────────

  Widget _buildActivitySection(bool isDark, List<Lead> leads) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedTime03,
      iconColor: CkColors.neutral500,
      title: 'Historial de Actividad',
      child: leads.isEmpty
          ? Column(
              children: [
                Icon(HugeIcons.strokeRoundedInbox, size: 44, color: CkColors.neutral500.withOpacity(0.3)),
                const SizedBox(height: 8),
                Text(
                  'Sin actividad registrada',
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500),
                ),
              ],
            )
          : Column(
              children: List.generate(leads.length, (i) {
                final lead = leads[i];
                final isLast = i == leads.length - 1;
                final color = _statusColor(lead.status);
                return _TimelineItem(
                  color: color,
                  statusLabel: _statusLabel(lead.status),
                  description: lead.requestDescription,
                  amount: lead.requestBudgetMax != null && lead.requestBudgetMax! > 0
                      ? _formatCurrency(lead.requestBudgetMax!)
                      : null,
                  date: _formatDate(lead.createdAt),
                  isLast: isLast,
                  isDark: isDark,
                );
              }),
            ),
    );
  }

  // ── Bottom Tabs Section ───────────────────────────────────────────────────

  Widget _buildBottomTabsSection(bool isDark, List<Lead> leads, List<dynamic> allQuotes) {
    // Filter quotes for this client
    final clientQuotes = allQuotes.where((q) {
      final clientId = widget.client['id'];
      final bClientId = widget.client['business_client_id'];
      
      final lData = q['leads'];
      final req = lData != null ? lData['requests'] : null;
      final cData = req != null ? req['client'] : (lData != null ? lData['client'] : null);
      if (cData != null) {
        if (cData['id'] == clientId || cData['id'] == bClientId) return true;
      }
      return false;
    }).toList();

    // Filter files from custom fields
    final files = _customFields.where((f) => f.label.startsWith('file:')).toList();

    return Column(
      children: [
        // Tabs Header
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral1000.withOpacity(0.03),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              _buildTabButton(0, 'Historial', HugeIcons.strokeRoundedTime03, isDark),
              _buildTabButton(1, 'Facturas', HugeIcons.strokeRoundedReceiptDollar, isDark),
              _buildTabButton(2, 'Archivos', HugeIcons.strokeRoundedFolder01, isDark),
            ],
          ),
        ),
        const SizedBox(height: 16),
        // Tab Content
        if (_currentTabIndex == 0)
          _buildActivitySection(isDark, leads)
        else if (_currentTabIndex == 1)
          _buildInvoicesTab(isDark, clientQuotes)
        else if (_currentTabIndex == 2)
          _buildFilesTab(isDark, files),
      ],
    );
  }

  Widget _buildTabButton(int index, String title, IconData icon, bool isDark) {
    final isSelected = _currentTabIndex == index;
    return Expanded(
      child: GestureDetector(
        onTap: () => setState(() => _currentTabIndex = index),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 10),
          decoration: BoxDecoration(
            color: isSelected ? (isDark ? _kSurfaceDark : CkColors.neutral0) : Colors.transparent,
            borderRadius: BorderRadius.circular(10),
            boxShadow: isSelected && !isDark
                ? [BoxShadow(color: CkColors.neutral1000.withOpacity(0.05), blurRadius: 4, offset: const Offset(0, 2))]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: isSelected ? _kIndigo : CkColors.neutral500),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
                  color: isSelected ? (isDark ? CkColors.neutral0 : CkColors.black87) : CkColors.neutral500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInvoicesTab(bool isDark, List<dynamic> quotes) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedReceiptDollar,
      iconColor: _kIndigo,
      title: 'Facturas',
      trailing: GestureDetector(
        onTap: _createInvoiceForClient,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: _kIndigo.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(HugeIcons.strokeRoundedAdd01, size: 14, color: _kIndigo),
              const SizedBox(width: 4),
              Text('Nueva', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _kIndigo, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
      child: quotes.isEmpty
          ? Column(
              children: [
                Icon(HugeIcons.strokeRoundedReceiptDollar, size: 44, color: CkColors.neutral500.withOpacity(0.3)),
                const SizedBox(height: 8),
                Text('No hay facturas para este cliente', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500)),
              ],
            )
          : Column(
              children: quotes.map((q) {
                final amount = (q['amountCents'] as int? ?? 0) / 100.0;
                final status = q['status']?.toString() ?? 'pending';
                final isPaid = status.toLowerCase() == 'paid' || status.toLowerCase() == 'pagada';
                return Container(
                  margin: const EdgeInsets.only(bottom: 8),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? CkColors.neutral0.withOpacity(0.05) : CkColors.neutral50,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: CkColors.neutral500.withOpacity(isDark ? 0.1 : 0.2)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(color: isPaid ? _kGreen.withOpacity(0.1) : _kAmber.withOpacity(0.1), shape: BoxShape.circle),
                        child: Icon(isPaid ? HugeIcons.strokeRoundedCheckmarkCircle01 : HugeIcons.strokeRoundedTime01, size: 16, color: isPaid ? _kGreen : _kAmber),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(q['description'] ?? 'Factura', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w600)),
                            const SizedBox(height: 2),
                            Text(q['created_at'] != null ? _formatDate(DateTime.tryParse(q['created_at'].toString()) ?? DateTime.now()) : '', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: CkColors.neutral500)),
                          ],
                        ),
                      ),
                      Text('\$${amount.toStringAsFixed(2)}', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, fontWeight: FontWeight.w700)),
                    ],
                  ),
                );
              }).toList(),
            ),
    );
  }

  void _createInvoiceForClient() {
    final allLeads = ref.read(businessProvider).value?.recentLeads ?? [];
    final clientLeads = _getClientLeads(allLeads);
    final leadId = clientLeads.isNotEmpty ? clientLeads.first.id : null;
    
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => BusinessInvoiceSheet(
        initialData: {
          'description': 'Factura de Servicio',
          'amountCents': 0,
          if (leadId != null) 'lead_id': leadId,
        },
        initialDocType: 'factura',
      ),
    ).then((res) {
      if (res is Map && res['refreshInvoices'] == true) {
        ref.invalidate(businessProvider);
      }
    });
  }

  Widget _buildFilesTab(bool isDark, List<_CustomField> files) {
    return _SectionCard(
      isDark: isDark,
      icon: HugeIcons.strokeRoundedFolder01,
      iconColor: _kPurple,
      title: 'Archivos Documentales',
      trailing: GestureDetector(
        onTap: _uploadFileToClient,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(color: _kPurple.withOpacity(0.1), borderRadius: BorderRadius.circular(20)),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (_uploadingFile)
                const SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: _kPurple))
              else
                const Icon(HugeIcons.strokeRoundedCloudUpload, size: 14, color: _kPurple),
              const SizedBox(width: 4),
              Text('Subir Imagen', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 12, color: _kPurple, fontWeight: FontWeight.w600)),
            ],
          ),
        ),
      ),
      child: files.isEmpty
          ? Column(
              children: [
                Icon(HugeIcons.strokeRoundedImage01, size: 44, color: CkColors.neutral500.withOpacity(0.3)),
                const SizedBox(height: 8),
                Text('No hay archivos para este cliente', style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 13, color: CkColors.neutral500)),
              ],
            )
          : GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                childAspectRatio: 1,
              ),
              itemCount: files.length,
              itemBuilder: (context, index) {
                final url = files[index].value;
                return GestureDetector(
                  onTap: () => launchUrl(Uri.parse(url)),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.network(url, fit: BoxFit.cover, errorBuilder: (_, __, ___) => Container(color: CkColors.neutral500.withOpacity(0.2), child: const Icon(HugeIcons.strokeRoundedImageNotFound01, color: CkColors.neutral500))),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _uploadFileToClient() async {
    final picker = ImagePicker();
    final picked = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
    if (picked == null) return;
    
    setState(() => _uploadingFile = true);
    try {
      final bytes = await picked.readAsBytes();
      final ext = picked.name.split('.').last;
      final fileName = '${DateTime.now().millisecondsSinceEpoch}.$ext';
      final clientId = widget.client['id'];
      
      final db = Supabase.instance.client;
      final uploadPath = 'clients/$clientId/attachments/$fileName';
      
      await db.storage.from('client').uploadBinary(uploadPath, bytes);
      final publicUrl = db.storage.from('client').getPublicUrl(uploadPath);
      
      setState(() {
        _customFields.add(_CustomField(label: 'file:${picked.name}', value: publicUrl));
      });
      final rawId = widget.client['business_client_id'] ?? widget.client['id'];
      final id = rawId is int ? rawId : int.tryParse(rawId.toString());
      if (id != null) {
        final repo = ref.read(businessRepositoryProvider);
        await repo.updateBusinessClient(id, {'custom_fields': _customFields.map((e) => e.toJson()).toList()});
        ref.invalidate(businessProvider);
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Error al subir la imagen')));
    } finally {
      if (mounted) setState(() => _uploadingFile = false);
    }
  }

  // ── Danger Zone ───────────────────────────────────────────────────────────

  Widget _buildDangerZone(bool isDark) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: _kRed.withOpacity(isDark ? 0.08 : 0.05),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kRed.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(HugeIcons.strokeRoundedAlert01, color: _kRed, size: 16),
              const SizedBox(width: 6),
              Text(
                'ZONA DE PELIGRO',
                style: TextStyle(fontFamily: 'GoogleSansFlex', 
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.8,
                  color: _kRed,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          GestureDetector(
            onTap: _deleteClient,
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 13),
              decoration: BoxDecoration(
                color: _kRed.withOpacity(0.1),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: _kRed.withOpacity(0.3)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(HugeIcons.strokeRoundedLink01, color: _kRed, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    'Desvincular cliente',
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      color: _kRed,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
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

  // ── Shared dropdown helper ────────────────────────────────────────────────

  Widget _buildDropdown({
    required bool isDark,
    required String label,
    required String? value,
    required List<String> items,
    required IconData icon,
    required ValueChanged<String?> onChanged,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: CkColors.neutral500,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isDark
                ? CkColors.neutral0.withOpacity(0.05)
                : CkColors.neutral1000.withOpacity(0.03),
            borderRadius: BorderRadius.circular(10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: value,
              isExpanded: true,
              hint: Row(
                children: [
                  Icon(icon, size: 16, color: CkColors.neutral500),
                  const SizedBox(width: 8),
                  Text('Seleccionar...',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500)),
                ],
              ),
              icon: const Icon(HugeIcons.strokeRoundedArrowDown01),
              dropdownColor: isDark ? _kSurfaceDark : CkColors.neutral0,
              style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
              items: [
                DropdownMenuItem<String>(
                  value: null,
                  child: Text('Sin especificar',
                      style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500)),
                ),
                ...items.map((item) => DropdownMenuItem(
                      value: item,
                      child: Text(item, style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14)),
                    )),
              ],
              onChanged: onChanged,
            ),
          ),
        ),
      ],
    );
  }
}


// ─────────────────────────────────────────────────────────────────────────────
// _SectionCard
// ─────────────────────────────────────────────────────────────────────────────

class _SectionCard extends StatelessWidget {
  final bool isDark;
  // `icon`/`iconColor` se preservan por API compat con callers viejos
  // pero el render Figma actual NO los usa.
  final IconData? icon;
  final Color? iconColor;
  final String title;
  final Widget child;
  final Widget? trailing;

  const _SectionCard({
    required this.isDark,
    this.icon,
    this.iconColor,
    required this.title,
    required this.child,
    this.trailing,
  });

  @override
  Widget build(BuildContext context) {
    // Estilo Figma clean — sin icono colorido, sin border duro, sin shadow.
    // Title como subtitle pequeño en muted, contenido respirando arriba.
    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? CkColors.neutral0.withValues(alpha: 0.03)
            : CkColors.neutral50,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section header — solo title + trailing, sin icono.
            Row(
              children: [
                Expanded(
                  child: Text(
                    title.toUpperCase(),
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      letterSpacing: 0.8,
                      color: CkColors.neutral500,
                    ),
                  ),
                ),
                if (trailing != null) trailing!,
              ],
            ),
            const SizedBox(height: 14),
            child,
          ],
        ),
      ),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _ContactRow
// ─────────────────────────────────────────────────────────────────────────────

class _ContactRow extends StatelessWidget {
  final IconData? icon;
  final Color? iconColor;
  final Widget? iconWidget;
  final String value;
  final VoidCallback? onTap;
  final String? copyValue;
  final VoidCallback? onCopy;

  const _ContactRow({
    this.icon,
    this.iconColor,
    this.iconWidget,
    required this.value,
    this.onTap,
    this.copyValue,
    this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final effectiveIcon = iconWidget ??
        (icon != null
            ? Icon(icon, size: 16, color: iconColor ?? CkColors.neutral500)
            : null);

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (effectiveIcon != null) ...[
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: effectiveIcon,
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: onTap != null
              ? GestureDetector(
                  onTap: onTap,
                  child: Text(
                    value,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 14,
                      color: CkColors.info400,
                      decoration: TextDecoration.underline,
                      decorationColor: CkColors.info400,
                    ),
                  ),
                )
              : Text(
                  value,
                  style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
                ),
        ),
        if (onCopy != null) ...[
          const SizedBox(width: 8),
          GestureDetector(
            onTap: onCopy,
            child: Icon(HugeIcons.strokeRoundedCopy01, size: 15, color: CkColors.neutral400),
          ),
        ],
      ],
    );
  }
}

// _EditField
// ─────────────────────────────────────────────────────────────────────────────

class _EditField extends StatelessWidget {
  final String label;
  final TextEditingController controller;
  final bool isDark;
  final String? hint;
  final IconData? prefixIcon;
  final Widget? prefixIconWidget;
  final String? prefixText;
  final TextInputType? keyboardType;
  final int? maxLines;

  const _EditField({
    required this.label,
    required this.controller,
    required this.isDark,
    this.hint,
    this.prefixIcon,
    this.prefixIconWidget,
    this.prefixText,
    this.keyboardType,
    this.maxLines = 1,
  });

  @override
  Widget build(BuildContext context) {
    Widget? prefixIconResolved;
    if (prefixIconWidget != null) {
      prefixIconResolved = Padding(
        padding: const EdgeInsets.only(left: 10, right: 6),
        child: prefixIconWidget,
      );
    } else if (prefixIcon != null) {
      prefixIconResolved = Icon(prefixIcon, size: 18, color: CkColors.neutral500);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 11,
            fontWeight: FontWeight.w600,
            letterSpacing: 0.5,
            color: CkColors.neutral500,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          maxLines: maxLines,
          keyboardType: keyboardType,
          style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14),
          decoration: InputDecoration(
            hintText: hint,
            hintStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
            prefixIcon: prefixIconResolved,
            prefixIconConstraints: prefixIconWidget != null
                ? const BoxConstraints(minWidth: 40, minHeight: 40)
                : null,
            prefixText: prefixText,
            prefixStyle: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 14, color: CkColors.neutral500),
            filled: true,
            fillColor: isDark
                ? CkColors.neutral0.withOpacity(0.05)
                : CkColors.neutral1000.withOpacity(0.03),
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide.none,
            ),
            focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: BorderSide(color: _kIndigo.withOpacity(0.5), width: 1.5),
            ),
            contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
          ),
        ),
      ],
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _TimelineItem
// ─────────────────────────────────────────────────────────────────────────────

class _TimelineItem extends StatelessWidget {
  final Color color;
  final String statusLabel;
  final String description;
  final String? amount;
  final String date;
  final bool isLast;
  final bool isDark;

  const _TimelineItem({
    required this.color,
    required this.statusLabel,
    required this.description,
    this.amount,
    required this.date,
    required this.isLast,
    required this.isDark,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Timeline column
          SizedBox(
            width: 24,
            child: Column(
              children: [
                const SizedBox(height: 3),
                Container(
                  width: 10,
                  height: 10,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: color,
                    boxShadow: [
                      BoxShadow(color: color.withOpacity(0.4), blurRadius: 4),
                    ],
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 1.5,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      color: CkColors.neutral500.withOpacity(0.2),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          // Content
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: color.withOpacity(0.12),
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          statusLabel,
                          style: TextStyle(fontFamily: 'GoogleSansFlex', 
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: color,
                          ),
                        ),
                      ),
                      if (amount != null) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: _kAmber.withOpacity(0.12),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            amount!,
                            style: TextStyle(fontFamily: 'GoogleSansFlex', 
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: _kAmber,
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      Text(
                        date,
                        style: TextStyle(fontFamily: 'GoogleSansFlex', 
                          fontSize: 11,
                          color: CkColors.neutral500,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 5),
                  Text(
                    description,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: 'GoogleSansFlex', 
                      fontSize: 13,
                      color: isDark ? CkColors.white70 : CkColors.black87,
                      height: 1.45,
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
}

// ─────────────────────────────────────────────────────────────────────────────
// _ProjectStatusChip
// ─────────────────────────────────────────────────────────────────────────────

class _ProjectStatusChip extends StatelessWidget {
  final String status;
  const _ProjectStatusChip({required this.status});

  @override
  Widget build(BuildContext context) {
    final Color color;
    final String label;
    switch (status.toLowerCase()) {
      case 'active':
        color = _kIndigo; label = 'Activo';
      case 'completed':
        color = _kGreen; label = 'Completado';
      case 'paused':
      case 'on_hold':
        color = _kAmber; label = 'Pausado';
      case 'cancelled':
        color = _kRed; label = 'Cancelado';
      default:
        color = CkColors.neutral500; label = status;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withOpacity(0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withOpacity(0.35)),
      ),
      child: Text(label,
        style: TextStyle(fontFamily: 'GoogleSansFlex', fontSize: 10, color: color, fontWeight: FontWeight.w600)),
    );
  }
}

// ─────────────────────────────────────────────────────────────────────────────
// _EmptyHint
// ─────────────────────────────────────────────────────────────────────────────

class _EmptyHint extends StatelessWidget {
  final String text;

  const _EmptyHint({required this.text});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Text(
          text,
          style: TextStyle(fontFamily: 'GoogleSansFlex', 
            fontSize: 13,
            color: CkColors.neutral400,
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
    );
  }
}
