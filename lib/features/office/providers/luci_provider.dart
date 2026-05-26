import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/models/luci_model.dart';
import '../../../core/network/api_client.dart';
import '../services/luci_service.dart';

final luciServiceProvider = Provider<LuciService>((ref) {
  return LuciService(ref.watch(apiClientProvider));
});

// ── State ──────────────────────────────────────────────────────────────────── //

abstract class LuciState {}

class LuciInitial extends LuciState {}

class LuciLoading extends LuciState {}

class LuciLoaded extends LuciState {
  final LuciAgent agent;
  LuciLoaded(this.agent);
}

class LuciNotConfigured extends LuciState {
  final int businessId;
  LuciNotConfigured(this.businessId);
}

class LuciError extends LuciState {
  final String message;
  LuciError(this.message);
}

// ── Notifier ───────────────────────────────────────────────────────────────── //

class LuciNotifier extends Notifier<LuciState> {
  @override
  LuciState build() => LuciInitial();

  Future<void> load(int businessId) async {
    debugPrint('➡️ [LuciNotifier] load: businessId=$businessId');
    state = LuciLoading();
    try {
      final svc = ref.read(luciServiceProvider);
      final agent = await svc.getAgent(businessId);
      if (agent != null) {
        debugPrint('✅ [LuciNotifier] load: Agent found, id=${agent.id}');
        state = LuciLoaded(agent);
      } else {
        debugPrint('ℹ️ [LuciNotifier] load: Agent not configured for businessId=$businessId');
        state = LuciNotConfigured(businessId);
      }
    } catch (e) {
      debugPrint('❌ [LuciNotifier] load error: $e');
      state = LuciError(e.toString());
    }
  }

  Future<LuciAgent?> createOrUpdate(Map<String, dynamic> payload) async {
    try {
      final svc = ref.read(luciServiceProvider);
      final agent = await svc.createOrUpdateAgent(payload);
      if (agent != null) state = LuciLoaded(agent);
      return agent;
    } catch (e) {
      debugPrint('LuciNotifier.createOrUpdate error: $e');
      return null;
    }
  }

  Future<LuciAgent?> update(int agentId, Map<String, dynamic> payload) async {
    try {
      final svc = ref.read(luciServiceProvider);
      final agent = await svc.updateAgent(agentId, payload);
      if (agent != null) state = LuciLoaded(agent);
      return agent;
    } catch (e) {
      debugPrint('LuciNotifier.update error: $e');
      return null;
    }
  }

  Future<bool> syncToElevenLabs(int agentId) async {
    debugPrint('➡️ [LuciNotifier] syncToElevenLabs: agentId=$agentId');
    try {
      final svc = ref.read(luciServiceProvider);
      final ok = await svc.syncToElevenLabs(agentId);
      debugPrint('⬅️ [LuciNotifier] syncToElevenLabs result: $ok');
      if (ok) {
        // Reload to get updated elevenlabs_agent_id
        final current = state;
        if (current is LuciLoaded) {
          debugPrint('ℹ️ [LuciNotifier] Reloading agent after sync...');
          await load(current.agent.businessId);
        }
      }
      return ok;
    } catch (e) {
      debugPrint('❌ [LuciNotifier] syncToElevenLabs error: $e');
      return false;
    }
  }

  Future<bool> toggleActive(int agentId, bool active) async {
    final current = state;
    if (current is! LuciLoaded) return false;
    final updated = await update(agentId, {'active': active});
    return updated != null;
  }

  Future<bool> uploadKnowledge(int agentId, String filePath, String fileName) async {
    try {
      final svc = ref.read(luciServiceProvider);
      final item = await svc.uploadAgentKnowledge(
        agentId: agentId,
        filePath: filePath,
        fileName: fileName,
      );
      if (item != null) {
        final current = state;
        if (current is LuciLoaded) {
          await load(current.agent.businessId);
        }
        return true;
      }
      return false;
    } catch (e) {
      debugPrint('LuciNotifier.uploadKnowledge error: $e');
      return false;
    }
  }

  Future<bool> deleteKnowledge(int agentId, String itemId) async {
    try {
      final svc = ref.read(luciServiceProvider);
      final ok = await svc.deleteAgentKnowledge(agentId, itemId);
      if (ok) {
        final current = state;
        if (current is LuciLoaded) {
          await load(current.agent.businessId);
        }
      }
      return ok;
    } catch (e) {
      debugPrint('LuciNotifier.deleteKnowledge error: $e');
      return false;
    }
  }
}

final luciProvider = NotifierProvider<LuciNotifier, LuciState>(LuciNotifier.new);

// ── Sessions Provider ──────────────────────────────────────────────────────── //

final luciSessionsProvider = FutureProvider.family<List<LuciSession>, int>(
  (ref, businessId) async {
    final svc = ref.watch(luciServiceProvider);
    return svc.getBusinessSessions(businessId);
  },
);

// ── Voices Provider ────────────────────────────────────────────────────────── //

final luciVoicesProvider = FutureProvider<List<LuciVoice>>((ref) async {
  final svc = ref.watch(luciServiceProvider);
  return svc.getVoices();
});
