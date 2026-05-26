import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_ui/shadcn_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:audioplayers/audioplayers.dart';
import 'package:file_picker/file_picker.dart';
import '../providers/luci_provider.dart';
import '../providers/whatsapp_provider.dart';
import '../../../core/models/luci_model.dart';
import '../../settings/providers/profile_provider.dart';
import 'package:connek_frontend/core/theme/ck_tokens.dart';

// ─── Brand palette ────────────────────────────────────────────────────────────
const _kMagenta = CkColors.secondary500;
const _kPurple = CkColors.secondary500;
const _kDeep = CkColors.primary600;
const _kGradient = LinearGradient(
  colors: [_kDeep, _kPurple, _kMagenta],
  begin: Alignment.topLeft,
  end: Alignment.bottomRight,
);

class OfficeSettingsLuciPage extends ConsumerStatefulWidget {
  const OfficeSettingsLuciPage({super.key});

  @override
  ConsumerState<OfficeSettingsLuciPage> createState() =>
      _OfficeSettingsLuciPageState();
}

class _OfficeSettingsLuciPageState
    extends ConsumerState<OfficeSettingsLuciPage>
    with TickerProviderStateMixin {
  late TabController _tabController;

  bool _isLoading = true;
  bool _isSaving = false;
  bool _isSyncing = false;
  int? _businessId;
  int? _agentId;

  // Tab 0 — Identity
  final _nameCtrl = TextEditingController(text: 'Luci');
  String _personality = 'friendly';
  String _language = 'es';
  final _customPromptCtrl = TextEditingController();

  // Tab 1 — Voice
  String _voiceType = 'elevenlabs_default';
  String? _voiceId;
  String? _voiceName;
  double _stability = 0.5;
  double _similarity = 0.75;
  double _style = 0.0;
  bool _speakerBoost = true;
  final AudioPlayer _audioPlayer = AudioPlayer();
  bool _isPlayingPreview = false;

  // Tab 2 — Questions
  final List<String> _keyQuestions = [];
  final List<String> _extractFields = [];
  final _questionCtrl = TextEditingController();
  final _fieldCtrl = TextEditingController();

  // Tab 3 — Permissions
  bool _canCreateLead = true;
  bool _canCreateBooking = false;
  bool _canSendMessage = false;
  int _maxDurationMinutes = 10;
  bool _active = false;
  bool _isSynced = false;

  // Tab - WhatsApp
  String _whatsappProviderType = 'PERSONAL'; // 'OFFICIAL' or 'PERSONAL'
  final _whatsappPhoneIdCtrl = TextEditingController();
  final _whatsappAccessTokenCtrl = TextEditingController();
  final _whatsappVerifyTokenCtrl = TextEditingController();
  String? _whatsappQrBase64;
  bool _isLoadingQr = false;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 6, vsync: this);
    _loadData();
  }

  @override
  void dispose() {
    _tabController.dispose();
    _nameCtrl.dispose();
    _customPromptCtrl.dispose();
    _questionCtrl.dispose();
    _fieldCtrl.dispose();
    _audioPlayer.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final user = await ref.read(profileProvider.future);
      if (user == null) return;

      final client = Supabase.instance.client;
      Map<String, dynamic>? biz;
      try {
        biz = await client
            .from('business')
            .select('id')
            .eq('owner_client_id', user.id)
            .maybeSingle();
      } catch (_) {}
      biz ??= await client
          .from('business')
          .select('id')
          .eq('owner_user', client.auth.currentUser?.id ?? '')
          .maybeSingle();

      if (biz == null) return;
      _businessId = (biz['id'] as num).toInt();

      await ref.read(luciProvider.notifier).load(_businessId!);
      if (!mounted) return;
      final s = ref.read(luciProvider);
      if (s is LuciLoaded) _fillFromAgent(s.agent);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _fillFromAgent(LuciAgent a) {
    _agentId = a.id;
    _nameCtrl.text = a.name;
    _personality = a.personality;
    _language = a.language;
    _customPromptCtrl.text = a.customPrompt ?? '';
    _voiceType = a.voiceType;
    _voiceId = a.voiceId;
    _voiceName = a.voiceName;
    _stability = a.voiceStability;
    _similarity = a.voiceSimilarity;
    _style = a.voiceStyle;
    _speakerBoost = a.voiceSpeakerBoost;
    _keyQuestions
      ..clear()
      ..addAll(a.keyQuestions);
    _extractFields
      ..clear()
      ..addAll(a.extractFields);
    _canCreateLead = a.canCreateLead;
    _canCreateBooking = a.canCreateBooking;
    _canSendMessage = a.canSendMessage;
    _maxDurationMinutes = a.maxDurationMinutes;
    _active = a.active;
    _isSynced = a.elevenlabsAgentId != null;

    // Load WhatsApp config after agent is loaded
    if (_businessId != null) {
      ref.read(whatsappProvider.notifier).load(_businessId!);
    }
    
    setState(() {});
  }

  Future<void> _loadQr() async {
    if (_businessId == null) return;
    setState(() => _isLoadingQr = true);
    try {
      final data = await ref.read(whatsappProvider.notifier).getQr(_businessId!);
      if (data != null && data['qr'] != null) {
        setState(() => _whatsappQrBase64 = data['qr']);
      }
    } finally {
      setState(() => _isLoadingQr = false);
    }
  }

  Future<void> _saveWhatsAppConfig() async {
    if (_businessId == null) return;
    final payload = {
      'provider_type': _whatsappProviderType,
      'credentials': {
        'phone_number_id': _whatsappPhoneIdCtrl.text.trim(),
        'access_token': _whatsappAccessTokenCtrl.text.trim(),
        'verify_token': _whatsappVerifyTokenCtrl.text.trim(),
      }
    };
    final ok = await ref.read(whatsappProvider.notifier).save(_businessId!, payload);
    if (mounted) {
      ShadToaster.of(context).show(ShadToast(
        description: Text(ok ? 'Configuración de WhatsApp guardada' : 'Error al guardar configuración'),
      ));
    }
  }

  Future<void> _save() async {
    if (_businessId == null) return;
    setState(() => _isSaving = true);
    try {
      final payload = {
        'business_id': _businessId,
        'name': _nameCtrl.text.trim(),
        'personality': _personality,
        'language': _language,
        'custom_prompt': _customPromptCtrl.text.trim().isEmpty
            ? null
            : _customPromptCtrl.text.trim(),
        'voice_type': _voiceType,
        'voice_id': _voiceId,
        'voice_name': _voiceName,
        'voice_stability': _stability,
        'voice_similarity': _similarity,
        'voice_style': _style,
        'voice_speaker_boost': _speakerBoost,
        'key_questions': _keyQuestions,
        'extract_fields': _extractFields,
        'can_create_lead': _canCreateLead,
        'can_create_booking': _canCreateBooking,
        'can_send_message': _canSendMessage,
        'max_duration_minutes': _maxDurationMinutes,
        'active': _active,
      };
      final agent = await ref.read(luciProvider.notifier).createOrUpdate(payload);
      if (agent != null) {
        _agentId = agent.id;
        _isSynced = agent.elevenlabsAgentId != null;
        // Auto-sync to ElevenLabs after every save
        await _syncSilent();
        if (mounted) {
          ShadToaster.of(context).show(
            const ShadToast(description: Text('Luci guardada y sincronizada')),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  /// Sync without showing a loading spinner (called from _save).
  Future<void> _syncSilent() async {
    if (_agentId == null) return;
    try {
      final ok = await ref.read(luciProvider.notifier).syncToElevenLabs(_agentId!);
      if (ok && mounted) setState(() => _isSynced = true);
    } catch (_) {}
  }

  Future<void> _sync() async {
    if (_agentId == null) {
      await _save();
      if (_agentId == null) return;
    }
    setState(() => _isSyncing = true);
    try {
      final ok = await ref.read(luciProvider.notifier).syncToElevenLabs(_agentId!);
      if (mounted) {
        if (ok) {
          setState(() => _isSynced = true);
          ShadToaster.of(context).show(
            const ShadToast(description: Text('Configuración de voz publicada')),
          );
        } else {
          ShadToaster.of(context).show(
            const ShadToast(
              description: Text('Error al sincronizar. Verifica tu API key.'),
            ),
          );
        }
      }
    } finally {
      if (mounted) setState(() => _isSyncing = false);
    }
  }

  Future<void> _previewVoice(String voiceId) async {
    try {
      setState(() => _isPlayingPreview = true);
      final svc = ref.read(luciServiceProvider);
      final url = await svc.previewVoiceUrl(voiceId);
      if (url != null) await _audioPlayer.play(UrlSource(url));
    } catch (e) {
      debugPrint('preview error: $e');
    } finally {
      await Future.delayed(const Duration(seconds: 3));
      if (mounted) setState(() => _isPlayingPreview = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_isLoading) {
      return Scaffold(
        body: Container(
          decoration: const BoxDecoration(gradient: _kGradient),
          child: const Center(
            child: CircularProgressIndicator(color: CkColors.neutral0),
          ),
        ),
      );
    }

    return Theme(
      data: Theme.of(context).copyWith(
        tabBarTheme: TabBarThemeData(
          labelColor: _kMagenta,
          unselectedLabelColor: CkColors.white60,
          indicatorColor: _kMagenta,
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: CkColors.white12,
        ),
        sliderTheme: SliderThemeData(
          activeTrackColor: _kMagenta,
          thumbColor: _kMagenta,
          overlayColor: _kMagenta.withValues(alpha: 0.15),
          inactiveTrackColor: CkColors.white24,
        ),
        switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected) ? _kMagenta : CkColors.neutral500,
          ),
          trackColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.selected)
                ? _kMagenta.withValues(alpha: 0.4)
                : CkColors.neutral500.withValues(alpha: 0.3),
          ),
        ),
      ),
      child: Scaffold(
        backgroundColor: CkBnk.bnk1,
        body: NestedScrollView(
          headerSliverBuilder: (_, __) => [_buildHeader()],
          body: Column(
            children: [
              _buildTabBar(),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildIdentityTab(),
                    _buildVoiceTab(),
                    _buildQuestionsTab(),
                    _buildWhatsAppTab(),
                    _buildKnowledgeTab(),
                    _buildPermissionsTab(),
                  ],
                ),
              ),
            ],
          ),
        ),
        bottomNavigationBar: _buildSyncBar(),
      ),
    );
  }

  Widget _buildHeader() {
    return SliverAppBar(
      expandedHeight: 180,
      pinned: true,
      backgroundColor: CkBnk.bnk1,
      leading: IconButton(
        icon: const Icon(HugeIcons.strokeRoundedArrowLeft01, color: CkColors.neutral0),
        onPressed: () => context.pop(),
      ),
      actions: [
        if (_isSynced)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: CkColors.success500.withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: CkColors.success500.withValues(alpha: 0.5)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(HugeIcons.strokeRoundedCheckmarkCircle01, size: 12, color: CkColors.success500),
                SizedBox(width: 4),
                Text('Activa', style: TextStyle(color: CkColors.success500, fontSize: 12, fontWeight: FontWeight.w600)),
              ],
            ),
          ),
        Container(
          margin: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
          child: FilledButton.icon(
            style: FilledButton.styleFrom(
              backgroundColor: _kMagenta,
              foregroundColor: CkColors.neutral0,
              padding: const EdgeInsets.symmetric(horizontal: 16),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
            ),
            onPressed: _isSaving ? null : _save,
            icon: _isSaving
                ? const SizedBox(
                    width: 14, height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2, color: CkColors.neutral0),
                  )
                : const Icon(HugeIcons.strokeRoundedFloppyDisk, size: 16),
            label: const Text('Guardar', style: TextStyle(fontWeight: FontWeight.w700)),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        background: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [CkColors.neutral900, CkColors.neutral900, CkColors.neutral800],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 56, 20, 0),
              child: Row(
                children: [
                  // Avatar
                  Container(
                    width: 72,
                    height: 72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: const LinearGradient(
                        colors: [_kDeep, _kPurple, _kMagenta],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _kMagenta.withValues(alpha: 0.4),
                          blurRadius: 20,
                          spreadRadius: 2,
                        ),
                      ],
                    ),
                    child: const Icon(HugeIcons.strokeRoundedMic01, color: CkColors.neutral0, size: 34),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        ShaderMask(
                          shaderCallback: (b) => _kGradient.createShader(b),
                          child: const Text(
                            'Luci',
                            style: TextStyle(
                              color: CkColors.neutral0,
                              fontWeight: FontWeight.w800,
                              fontSize: 28,
                              letterSpacing: -0.5,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Asistente de voz con IA',
                          style: TextStyle(
                            color: CkColors.neutral0.withValues(alpha: 0.5),
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(height: 8),
                        // Active toggle inline
                        GestureDetector(
                          onTap: () => setState(() => _active = !_active),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 200),
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
                            decoration: BoxDecoration(
                              color: _active
                                  ? _kMagenta.withValues(alpha: 0.2)
                                  : CkColors.neutral0.withValues(alpha: 0.07),
                              borderRadius: BorderRadius.circular(20),
                              border: Border.all(
                                color: _active
                                    ? _kMagenta.withValues(alpha: 0.6)
                                    : CkColors.white24,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7, height: 7,
                                  decoration: BoxDecoration(
                                    shape: BoxShape.circle,
                                    color: _active ? _kMagenta : CkColors.neutral500,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  _active ? 'Luci activa' : 'Luci inactiva',
                                  style: TextStyle(
                                    color: _active ? _kMagenta : CkColors.white54,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTabBar() {
    return Container(
      color: CkBnk.bnk1,
      child: TabBar(
        controller: _tabController,
        isScrollable: true,
        tabAlignment: TabAlignment.start,
        padding: const EdgeInsets.only(left: 8),
        tabs: const [
          Tab(text: 'Identidad'),
          Tab(text: 'Voz'),
          Tab(text: 'Preguntas'),
          Tab(text: 'WhatsApp'),
          Tab(text: 'Conocimiento'),
          Tab(text: 'Permisos'),
        ],
      ),
    );
  }

  Widget _buildSyncBar() {
    return SafeArea(
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          color: CkBnk.bnk1,
          border: Border(top: BorderSide(color: CkColors.neutral0.withValues(alpha: 0.08))),
        ),
        child: GestureDetector(
          onTap: _isSyncing ? null : _sync,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            height: 52,
            decoration: BoxDecoration(
              gradient: _isSyncing
                  ? null
                  : const LinearGradient(colors: [_kDeep, _kPurple, _kMagenta]),
              color: _isSyncing ? CkColors.white12 : null,
              borderRadius: BorderRadius.circular(16),
              boxShadow: _isSyncing
                  ? null
                  : [
                      BoxShadow(
                        color: _kMagenta.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
            ),
            child: Center(
              child: _isSyncing
                  ? const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        SizedBox(
                          width: 16, height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2.5, color: CkColors.white60),
                        ),
                        SizedBox(width: 10),
                        Text('Sincronizando voz de Luci...',
                            style: TextStyle(color: CkColors.white60, fontWeight: FontWeight.w600)),
                      ],
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(HugeIcons.strokeRoundedRefresh, color: CkColors.neutral0, size: 18),
                        const SizedBox(width: 8),
                        Text(
                          _isSynced
                              ? 'Actualizar configuración de voz'
                              : 'Publicar configuración de voz',
                          style: const TextStyle(
                            color: CkColors.neutral0,
                            fontWeight: FontWeight.w700,
                            fontSize: 15,
                          ),
                        ),
                      ],
                    ),
            ),
          ),
        ),
      ),
    );
  }

  // ── Tab 0: Identidad ───────────────────────────────────────────────────── //

  Widget _buildIdentityTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Nombre y personalidad',
          icon: HugeIcons.strokeRoundedUser,
          children: [
            _darkLabel('Nombre del bot'),
            const SizedBox(height: 8),
            _DarkInput(controller: _nameCtrl, hint: 'Luci'),
            const SizedBox(height: 20),
            _darkLabel('Personalidad'),
            const SizedBox(height: 8),
            _GradientSegmented<String>(
              options: const ['friendly', 'formal', 'professional'],
              labels: const ['Amigable', 'Formal', 'Profesional'],
              selected: _personality,
              onChanged: (v) => setState(() => _personality = v),
            ),
            const SizedBox(height: 20),
            _darkLabel('Idioma'),
            const SizedBox(height: 8),
            _GradientSegmented<String>(
              options: const ['es', 'en', 'multi'],
              labels: const ['Español', 'English', 'Multilingüe'],
              selected: _language,
              onChanged: (v) => setState(() => _language = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _LuciCard(
          title: 'Instrucciones personalizadas',
          icon: HugeIcons.strokeRoundedEdit01,
          children: [
            Text(
              'Dale contexto específico de tu negocio. Ej: "Somos una clínica dental. Siempre menciona el estacionamiento."',
              style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.5), fontSize: 13, height: 1.5),
            ),
            const SizedBox(height: 12),
            _DarkTextarea(controller: _customPromptCtrl, hint: 'Instrucciones específicas para Luci...'),
          ],
        ),
      ],
    );
  }

  // ── Tab 1: Voz ─────────────────────────────────────────────────────────── //

  Widget _buildVoiceTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Tipo de voz',
          icon: HugeIcons.strokeRoundedAudioWave01,
          children: [
            _GradientSegmented<String>(
              options: const ['elevenlabs_default', 'cloned'],
              labels: const ['Librería de voces', 'Voz clonada'],
              selected: _voiceType,
              onChanged: (v) => setState(() => _voiceType = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_voiceType == 'elevenlabs_default') ...[
          _LuciCard(
            title: 'Selecciona una voz',
            icon: HugeIcons.strokeRoundedMic01,
            children: [
              Consumer(builder: (ctx, ref, _) {
                final voicesAsync = ref.watch(luciVoicesProvider);
                return voicesAsync.when(
                  loading: () => const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator(color: _kMagenta)),
                  ),
                  error: (e, _) => Text('Error: $e', style: const TextStyle(color: CkColors.error500)),
                  data: (voices) => Column(
                    children: voices.map((v) => _DarkVoiceTile(
                      voice: v,
                      isSelected: _voiceId == v.voiceId,
                      isPlaying: _isPlayingPreview && _voiceId == v.voiceId,
                      onTap: () => setState(() {
                        _voiceId = v.voiceId;
                        _voiceName = v.name;
                      }),
                      onPreview: () => _previewVoice(v.voiceId),
                    )).toList(),
                  ),
                );
              }),
            ],
          ),
        ],
        if (_voiceType == 'cloned') ...[
          _LuciCard(
            title: 'Voz clonada',
            icon: HugeIcons.strokeRoundedMic01,
            children: [
              Container(
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  gradient: LinearGradient(
                    colors: [_kPurple.withValues(alpha: 0.15), _kMagenta.withValues(alpha: 0.1)],
                  ),
                  border: Border.all(color: _kPurple.withValues(alpha: 0.3)),
                ),
                child: Column(
                  children: [
                    ShaderMask(
                      shaderCallback: (b) => _kGradient.createShader(b),
                      child: const Icon(HugeIcons.strokeRoundedMic01, size: 48, color: CkColors.neutral0),
                    ),
                    const SizedBox(height: 12),
                    const Text('Próximamente', style: TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w700, fontSize: 16)),
                    const SizedBox(height: 6),
                    Text(
                      'La clonación de voz estará disponible pronto.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.5), fontSize: 13),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 16),
        _LuciCard(
          title: 'Ajustes de voz',
          icon: HugeIcons.strokeRoundedFilter,
          children: [
            _DarkSlider(
              label: 'Estabilidad',
              value: _stability,
              hint: 'Más alto = más consistente, menos expresivo',
              onChanged: (v) => setState(() => _stability = v),
            ),
            _DarkSlider(
              label: 'Similitud',
              value: _similarity,
              hint: 'Más alto = más fiel al original',
              onChanged: (v) => setState(() => _similarity = v),
            ),
            _DarkSlider(
              label: 'Estilo',
              value: _style,
              hint: 'Exageración del estilo de voz',
              onChanged: (v) => setState(() => _style = v),
            ),
            _DarkSwitchRow(
              title: 'Speaker Boost',
              subtitle: 'Mejora la similitud con la voz (mayor latencia)',
              value: _speakerBoost,
              onChanged: (v) => setState(() => _speakerBoost = v),
            ),
          ],
        ),
      ],
    );
  }

  // ── Tab 2: Preguntas ────────────────────────────────────────────────────── //

  Widget _buildQuestionsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Preguntas clave',
          icon: HugeIcons.strokeRoundedQuiz01,
          subtitle: 'Luci insistirá en estas preguntas hasta obtener respuesta',
          children: [
            ..._keyQuestions.asMap().entries.map((e) => _DarkQuestionChip(
                  label: e.value,
                  onDelete: () => setState(() => _keyQuestions.removeAt(e.key)),
                )),
            const SizedBox(height: 4),
            Row(
              children: [
                Expanded(
                  child: _DarkInput(controller: _questionCtrl, hint: '¿Cuál es tu nombre?'),
                ),
                const SizedBox(width: 8),
                _GradientButton(
                  icon: HugeIcons.strokeRoundedAdd01,
                  onTap: () {
                    final q = _questionCtrl.text.trim();
                    if (q.isNotEmpty) {
                      setState(() {
                        _keyQuestions.add(q);
                        _questionCtrl.clear();
                      });
                    }
                  },
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 16),
        _LuciCard(
          title: 'Datos a extraer',
          icon: HugeIcons.strokeRoundedCode,
          subtitle: 'Campos que Luci capturará de la conversación',
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final field in _extractFields)
                  _DarkFieldChip(
                    label: field,
                    onDelete: () => setState(() => _extractFields.remove(field)),
                  ),
              ],
            ),
            if (_extractFields.isNotEmpty) const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: _DarkInput(controller: _fieldCtrl, hint: 'nombre, telefono, motivo...'),
                ),
                const SizedBox(width: 8),
                _GradientButton(
                  icon: HugeIcons.strokeRoundedAdd01,
                  onTap: () {
                    final f = _fieldCtrl.text.trim().toLowerCase();
                    if (f.isNotEmpty && !_extractFields.contains(f)) {
                      setState(() {
                        _extractFields.add(f);
                        _fieldCtrl.clear();
                      });
                    }
                  },
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text('Sugerencias rápidas', style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.4), fontSize: 11)),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in ['nombre', 'telefono', 'email', 'motivo', 'fecha_preferida', 'urgencia'])
                  if (!_extractFields.contains(preset))
                    GestureDetector(
                      onTap: () => setState(() => _extractFields.add(preset)),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: _kPurple.withValues(alpha: 0.4)),
                          color: _kPurple.withValues(alpha: 0.08),
                        ),
                        child: Text('+ $preset',
                            style: TextStyle(color: _kPurple, fontSize: 12, fontWeight: FontWeight.w500)),
                      ),
                    ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  // ── Tab 3: Conocimiento ────────────────────────────────────────────────── //

  Widget _buildKnowledgeTab() {
    final s = ref.watch(luciProvider);
    if (s is! LuciLoaded) return const SizedBox();
    final kb = s.agent.knowledgeBase;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Base de Conocimiento',
          icon: HugeIcons.strokeRoundedBook01,
          subtitle: 'Sube documentos o audios para que Luci aprenda sobre tu negocio',
          children: [
            if (kb.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Column(
                  children: [
                    ShaderMask(
                      shaderCallback: (b) => _kGradient.createShader(b),
                      child: const Icon(HugeIcons.strokeRoundedBook01, size: 48, color: CkColors.neutral0),
                    ),
                    const SizedBox(height: 12),
                    Text('Sin documentos aún',
                        style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.5), fontWeight: FontWeight.w600)),
                  ],
                ),
              )
            else
              Column(
                children: kb.map((item) => _DarkKnowledgeTile(
                      item: item,
                      onDelete: () => _deleteKnowledgeItem(item['id']),
                    )).toList(),
              ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: _OutlineButton(
                    icon: HugeIcons.strokeRoundedFile01,
                    label: 'PDF / Word',
                    onTap: () => _pickAndUploadFile(['pdf', 'docx', 'doc']),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _OutlineButton(
                    icon: HugeIcons.strokeRoundedAudioWave01,
                    label: 'Audio',
                    onTap: () => _pickAndUploadFile(['mp3', 'wav', 'm4a', 'ogg']),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: _kDeep.withValues(alpha: 0.15),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: _kDeep.withValues(alpha: 0.3)),
              ),
              child: Row(
                children: [
                  Icon(HugeIcons.strokeRoundedInformationCircle, size: 16, color: _kPurple),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Luci procesará el contenido e incluirá la información en sus respuestas.',
                      style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.6), fontSize: 12, height: 1.4),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _pickAndUploadFile(List<String> extensions) async {
    try {
      final result = await _pickFile(extensions);
      if (result == null || _agentId == null) return;
      setState(() => _isLoading = true);
      final ok = await ref.read(luciProvider.notifier).uploadKnowledge(
            _agentId!, result['path']!, result['name']!,
          );
      if (mounted) {
        ShadToaster.of(context).show(ShadToast(
          description: Text(ok ? 'Archivo cargado correctamente' : 'Error al procesar el archivo'),
        ));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<void> _deleteKnowledgeItem(String itemId) async {
    if (_agentId == null) return;
    setState(() => _isLoading = true);
    try {
      final ok = await ref.read(luciProvider.notifier).deleteKnowledge(_agentId!, itemId);
      if (mounted && ok) {
        ShadToaster.of(context)
            .show(const ShadToast(description: Text('Documento eliminado')));
      }
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  Future<Map<String, String>?> _pickFile(List<String> extensions) async {
    try {
      final result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: extensions,
      );
      if (result != null && result.files.single.path != null) {
        return {'path': result.files.single.path!, 'name': result.files.single.name};
      }
    } catch (e) {
      debugPrint('Error picking file: $e');
    }
    return null;
  }

  // ── Tab 4: Permisos ─────────────────────────────────────────────────────── //

  Widget _buildPermissionsTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Acciones post-llamada',
          icon: HugeIcons.strokeRoundedSparkles,
          subtitle: 'Qué puede hacer Luci automáticamente al terminar una llamada',
          children: [
            _DarkSwitchRow(
              title: 'Crear Lead',
              subtitle: 'Registra al cliente como lead al finalizar',
              value: _canCreateLead,
              onChanged: (v) => setState(() => _canCreateLead = v),
            ),
            _DarkSwitchRow(
              title: 'Crear Cita',
              subtitle: 'Agenda citas directamente (requiere disponibilidad configurada)',
              value: _canCreateBooking,
              onChanged: (v) => setState(() => _canCreateBooking = v),
            ),
            _DarkSwitchRow(
              title: 'Enviar Mensaje',
              subtitle: 'Envía un mensaje de seguimiento al cliente por chat',
              value: _canSendMessage,
              onChanged: (v) => setState(() => _canSendMessage = v),
            ),
          ],
        ),
        const SizedBox(height: 16),
        _LuciCard(
          title: 'Duración máxima',
          icon: HugeIcons.strokeRoundedTimer01,
          children: [
            Row(
              children: [
                Expanded(
                  child: SliderTheme(
                    data: SliderThemeData(
                      activeTrackColor: _kMagenta,
                      thumbColor: _kMagenta,
                      overlayColor: _kMagenta.withValues(alpha: 0.15),
                      inactiveTrackColor: CkColors.white12,
                      trackHeight: 3,
                    ),
                    child: Slider(
                      value: _maxDurationMinutes.toDouble(),
                      min: 2,
                      max: 30,
                      divisions: 28,
                      label: '$_maxDurationMinutes min',
                      onChanged: (v) => setState(() => _maxDurationMinutes = v.round()),
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(colors: [_kPurple, _kMagenta]),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    '$_maxDurationMinutes min',
                    style: const TextStyle(
                      color: CkColors.neutral0,
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ],
    );
  }

  Widget _darkLabel(String text) => Text(
        text,
        style: TextStyle(
          color: CkColors.neutral0.withValues(alpha: 0.7),
          fontSize: 13,
          fontWeight: FontWeight.w600,
        ),
      );

  Widget _buildWhatsAppTab() {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 40),
      children: [
        _LuciCard(
          title: 'Método de integración',
          icon: HugeIcons.strokeRoundedMessage01,
          subtitle: 'Elige cómo conectar Luci a WhatsApp',
          children: [
            _GradientSegmented<String>(
              options: const ['PERSONAL', 'OFFICIAL'],
              labels: const ['Número Personal', 'WhatsApp Business'],
              selected: _whatsappProviderType,
              onChanged: (v) {
                setState(() => _whatsappProviderType = v);
                if (v == 'PERSONAL' && _whatsappQrBase64 == null) {
                  _loadQr();
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 16),
        if (_whatsappProviderType == 'PERSONAL')
          _LuciCard(
            title: 'Vincular dispositivo',
            icon: HugeIcons.strokeRoundedQrCode,
            subtitle: 'Escanea el código QR con tu WhatsApp personal',
            children: [
              const SizedBox(height: 12),
              Center(
                child: Container(
                  width: 240,
                  height: 240,
                  decoration: BoxDecoration(
                    color: CkColors.neutral0,
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: CkColors.neutral1000.withValues(alpha: 0.2),
                        blurRadius: 10,
                      )
                    ],
                  ),
                  child: _isLoadingQr
                      ? const Center(child: CircularProgressIndicator())
                      : (_whatsappQrBase64 != null
                          ? ClipRRect(
                              borderRadius: BorderRadius.circular(16),
                              child: Image.memory(
                                base64Decode(
                                  _whatsappQrBase64!.split(',').last,
                                ),
                                fit: BoxFit.cover,
                              ),
                            )
                          : Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                const Icon(HugeIcons.strokeRoundedQrCode, size: 64, color: CkColors.neutral500),
                                const SizedBox(height: 12),
                                TextButton(
                                  onPressed: _loadQr,
                                  child: const Text('Generar QR'),
                                ),
                              ],
                            )),
                ),
              ),
              const SizedBox(height: 20),
              _OutlineButton(
                icon: HugeIcons.strokeRoundedRefresh,
                label: 'Refrescar QR',
                onTap: _loadQr,
              ),
            ],
          ),
        if (_whatsappProviderType == 'OFFICIAL')
          _LuciCard(
            title: 'Configuración Business API',
            icon: HugeIcons.strokeRoundedSettings01,
            subtitle: 'Configura tus credenciales de Meta for Developers',
            children: [
              _darkLabel('Phone Number ID'),
              const SizedBox(height: 8),
              _DarkInput(controller: _whatsappPhoneIdCtrl, hint: '1234567890'),
              const SizedBox(height: 16),
              _darkLabel('Permanent Access Token'),
              const SizedBox(height: 8),
              _DarkInput(controller: _whatsappAccessTokenCtrl, hint: 'EAAB...'),
              const SizedBox(height: 16),
              _darkLabel('Verify Token (Webhook)'),
              const SizedBox(height: 8),
              _DarkInput(controller: _whatsappVerifyTokenCtrl, hint: 'mi_token_secreto'),
              const SizedBox(height: 20),
              _GradientButtonLong(
                label: 'Guardar configuración',
                onTap: _saveWhatsAppConfig,
              ),
            ],
          ),
      ],
    );
  }
}

class _GradientButtonLong extends StatelessWidget {
  final String label;
  final VoidCallback onTap;
  const _GradientButtonLong({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        height: 48,
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_kPurple, _kMagenta]),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: _kMagenta.withValues(alpha: 0.3), blurRadius: 8)],
        ),
        child: Center(
          child: Text(
            label,
            style: const TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w700, fontSize: 14),
          ),
        ),
      ),
    );
  }
}

// ─── Dark-themed card wrapper ─────────────────────────────────────────────────

class _LuciCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final String? subtitle;
  final List<Widget> children;

  const _LuciCard({
    required this.title,
    required this.icon,
    required this.children,
    this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: CkBnk.bnk1,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  gradient: LinearGradient(
                    colors: [_kPurple.withValues(alpha: 0.3), _kMagenta.withValues(alpha: 0.2)],
                  ),
                ),
                child: Icon(icon, size: 16, color: _kMagenta),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title,
                        style: const TextStyle(
                          color: CkColors.neutral0,
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        )),
                    if (subtitle != null)
                      Text(subtitle!,
                          style: TextStyle(
                            color: CkColors.neutral0.withValues(alpha: 0.4),
                            fontSize: 12,
                          )),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(color: CkColors.white10, height: 1),
          const SizedBox(height: 16),
          ...children,
        ],
      ),
    );
  }
}

// ─── Gradient segmented control ───────────────────────────────────────────────

class _GradientSegmented<T> extends StatelessWidget {
  final List<T> options;
  final List<String> labels;
  final T selected;
  final ValueChanged<T> onChanged;

  const _GradientSegmented({
    required this.options,
    required this.labels,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: List.generate(options.length, (i) {
        final isSelected = options[i] == selected;
        return Expanded(
          child: GestureDetector(
            onTap: () => onChanged(options[i]),
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 180),
              margin: EdgeInsets.only(right: i < options.length - 1 ? 6 : 0),
              padding: const EdgeInsets.symmetric(vertical: 11),
              decoration: BoxDecoration(
                gradient: isSelected
                    ? const LinearGradient(colors: [_kPurple, _kMagenta])
                    : null,
                color: isSelected ? null : CkColors.neutral0.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isSelected ? _kMagenta.withValues(alpha: 0.6) : CkColors.white12,
                ),
                boxShadow: isSelected
                    ? [BoxShadow(color: _kMagenta.withValues(alpha: 0.3), blurRadius: 8)]
                    : null,
              ),
              child: Text(
                labels[i],
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: isSelected ? CkColors.neutral0 : CkColors.white54,
                ),
              ),
            ),
          ),
        );
      }),
    );
  }
}

// ─── Dark input ───────────────────────────────────────────────────────────────

class _DarkInput extends StatelessWidget {
  final TextEditingController controller;
  final String hint;

  const _DarkInput({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: CkColors.neutral0),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.3)),
        filled: true,
        fillColor: CkColors.neutral0.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _kMagenta, width: 1.5),
        ),
      ),
    );
  }
}

class _DarkTextarea extends StatelessWidget {
  final TextEditingController controller;
  final String hint;

  const _DarkTextarea({required this.controller, required this.hint});

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      style: const TextStyle(color: CkColors.neutral0),
      maxLines: 5,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.3)),
        filled: true,
        fillColor: CkColors.neutral0.withValues(alpha: 0.06),
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: CkColors.white12),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: const BorderSide(color: _kMagenta, width: 1.5),
        ),
      ),
    );
  }
}

// ─── Dark switch row ──────────────────────────────────────────────────────────

class _DarkSwitchRow extends StatelessWidget {
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  const _DarkSwitchRow({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w600, fontSize: 14)),
                const SizedBox(height: 2),
                Text(subtitle, style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.45), fontSize: 12)),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeColor: _kMagenta,
            activeTrackColor: _kMagenta.withValues(alpha: 0.35),
            inactiveThumbColor: CkColors.neutral500,
            inactiveTrackColor: CkColors.white12,
          ),
        ],
      ),
    );
  }
}

// ─── Dark slider row ──────────────────────────────────────────────────────────

class _DarkSlider extends StatelessWidget {
  final String label;
  final double value;
  final ValueChanged<double> onChanged;
  final String hint;

  const _DarkSlider({
    required this.label,
    required this.value,
    required this.onChanged,
    this.hint = '',
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label, style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.7), fontSize: 13, fontWeight: FontWeight.w600)),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: _kMagenta.withValues(alpha: 0.15),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  value.toStringAsFixed(2),
                  style: const TextStyle(color: _kMagenta, fontSize: 12, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          SliderTheme(
            data: SliderThemeData(
              activeTrackColor: _kMagenta,
              thumbColor: _kMagenta,
              overlayColor: _kMagenta.withValues(alpha: 0.15),
              inactiveTrackColor: CkColors.white12,
              trackHeight: 3,
            ),
            child: Slider(value: value, min: 0, max: 1, divisions: 20, onChanged: onChanged),
          ),
          if (hint.isNotEmpty)
            Text(hint, style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.35), fontSize: 11)),
        ],
      ),
    );
  }
}

// ─── Question chip ────────────────────────────────────────────────────────────

class _DarkQuestionChip extends StatelessWidget {
  final String label;
  final VoidCallback onDelete;
  const _DarkQuestionChip({required this.label, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: _kPurple.withValues(alpha: 0.4)),
        color: _kPurple.withValues(alpha: 0.08),
      ),
      child: Row(
        children: [
          Icon(HugeIcons.strokeRoundedInformationCircle, size: 15, color: _kPurple.withValues(alpha: 0.7)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(label, style: const TextStyle(color: CkColors.neutral0, fontSize: 13)),
          ),
          GestureDetector(
            onTap: onDelete,
            child: Icon(HugeIcons.strokeRoundedCancel01, size: 16, color: CkColors.error500.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}

class _DarkFieldChip extends StatelessWidget {
  final String label;
  final VoidCallback onDelete;
  const _DarkFieldChip({required this.label, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 6, 5),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: _kMagenta.withValues(alpha: 0.4)),
        gradient: LinearGradient(
          colors: [_kPurple.withValues(alpha: 0.15), _kMagenta.withValues(alpha: 0.1)],
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(label, style: const TextStyle(color: CkColors.neutral0, fontSize: 12, fontWeight: FontWeight.w500)),
          const SizedBox(width: 4),
          GestureDetector(
            onTap: onDelete,
            child: Icon(HugeIcons.strokeRoundedCancel01, size: 13, color: CkColors.error500.withValues(alpha: 0.7)),
          ),
        ],
      ),
    );
  }
}

// ─── Gradient icon button ─────────────────────────────────────────────────────

class _GradientButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;
  const _GradientButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 44,
        height: 44,
        decoration: BoxDecoration(
          gradient: const LinearGradient(colors: [_kPurple, _kMagenta]),
          borderRadius: BorderRadius.circular(12),
          boxShadow: [BoxShadow(color: _kMagenta.withValues(alpha: 0.3), blurRadius: 8)],
        ),
        child: Icon(icon, color: CkColors.neutral0, size: 20),
      ),
    );
  }
}

// ─── Outline button ───────────────────────────────────────────────────────────

class _OutlineButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _OutlineButton({required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: _kPurple.withValues(alpha: 0.5)),
          color: _kPurple.withValues(alpha: 0.08),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 16, color: _kPurple),
            const SizedBox(width: 8),
            Text(label, style: const TextStyle(color: CkColors.white70, fontWeight: FontWeight.w600, fontSize: 13)),
          ],
        ),
      ),
    );
  }
}

// ─── Knowledge tile ───────────────────────────────────────────────────────────

class _DarkKnowledgeTile extends StatelessWidget {
  final Map<String, dynamic> item;
  final VoidCallback onDelete;

  const _DarkKnowledgeTile({required this.item, required this.onDelete});

  @override
  Widget build(BuildContext context) {
    final type = item['type'] ?? 'file';
    final name = item['name'] ?? 'Documento';
    final date = DateTime.tryParse(item['processed_at'] ?? '') ?? DateTime.now();

    IconData iconData = HugeIcons.strokeRoundedFile01;
    if (['mp3', 'wav', 'm4a', 'ogg'].contains(type)) iconData = HugeIcons.strokeRoundedAudioWave01;
    if (type == 'pdf') iconData = HugeIcons.strokeRoundedFile01;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: CkColors.neutral0.withValues(alpha: 0.04),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: CkColors.neutral0.withValues(alpha: 0.1)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(8),
              gradient: LinearGradient(
                colors: [_kPurple.withValues(alpha: 0.3), _kMagenta.withValues(alpha: 0.2)],
              ),
            ),
            child: Icon(iconData, color: _kMagenta, size: 18),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(name,
                    style: const TextStyle(color: CkColors.neutral0, fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                Text('${date.day}/${date.month}/${date.year}',
                    style: TextStyle(color: CkColors.neutral0.withValues(alpha: 0.4), fontSize: 11)),
              ],
            ),
          ),
          IconButton(
            icon: Icon(HugeIcons.strokeRoundedDelete01, color: CkColors.error500.withValues(alpha: 0.7), size: 20),
            onPressed: () => _showDeleteConfirm(context),
          ),
        ],
      ),
    );
  }

  void _showDeleteConfirm(BuildContext context) {
    showShadDialog(
      context: context,
      builder: (context) => ShadDialog.alert(
        title: const Text('¿Eliminar documento?'),
        description: const Text('Luci ya no tendrá acceso a esta información.'),
        actions: [
          ShadButton.outline(
            child: const Text('Cancelar'),
            onPressed: () => Navigator.of(context).pop(),
          ),
          ShadButton.destructive(
            onPressed: () {
              onDelete();
              Navigator.of(context).pop();
            },
            child: const Text('Eliminar'),
          ),
        ],
      ),
    );
  }
}

// ─── Voice tile ───────────────────────────────────────────────────────────────

class _DarkVoiceTile extends StatelessWidget {
  final LuciVoice voice;
  final bool isSelected;
  final bool isPlaying;
  final VoidCallback onTap;
  final VoidCallback onPreview;

  const _DarkVoiceTile({
    required this.voice,
    required this.isSelected,
    required this.isPlaying,
    required this.onTap,
    required this.onPreview,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 8),
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: isSelected
              ? LinearGradient(
                  colors: [_kPurple.withValues(alpha: 0.25), _kMagenta.withValues(alpha: 0.2)],
                )
              : null,
          color: isSelected ? null : CkColors.neutral0.withValues(alpha: 0.04),
          border: Border.all(
            color: isSelected ? _kMagenta.withValues(alpha: 0.6) : CkColors.neutral0.withValues(alpha: 0.08),
            width: isSelected ? 1.5 : 1,
          ),
          boxShadow: isSelected
              ? [BoxShadow(color: _kMagenta.withValues(alpha: 0.2), blurRadius: 12)]
              : null,
        ),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: isSelected
                    ? const LinearGradient(colors: [_kPurple, _kMagenta])
                    : null,
                color: isSelected ? null : CkColors.neutral0.withValues(alpha: 0.08),
              ),
              child: Icon(
                HugeIcons.strokeRoundedMic01,
                size: 20,
                color: isSelected ? CkColors.neutral0 : CkColors.white54,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(voice.name,
                      style: TextStyle(
                        color: isSelected ? CkColors.neutral0 : CkColors.white70,
                        fontWeight: FontWeight.w600,
                      )),
                  if (voice.gender.isNotEmpty || voice.accent.isNotEmpty)
                    Text(
                      [voice.gender, voice.accent].where((e) => e.isNotEmpty).join(' · '),
                      style: TextStyle(
                        color: CkColors.neutral0.withValues(alpha: 0.4),
                        fontSize: 11,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              icon: isPlaying
                  ? SizedBox(
                      width: 16, height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: _kMagenta),
                    )
                  : Icon(
                      HugeIcons.strokeRoundedPlayCircle,
                      color: isSelected ? _kMagenta : CkColors.white38,
                    ),
              onPressed: onPreview,
              iconSize: 22,
            ),
            if (isSelected)
              ShaderMask(
                shaderCallback: (b) => _kGradient.createShader(b),
                child: const Icon(HugeIcons.strokeRoundedCheckmarkCircle01, color: CkColors.neutral0, size: 20),
              ),
          ],
        ),
      ),
    );
  }
}
