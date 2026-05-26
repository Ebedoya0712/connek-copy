import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../services/whatsapp_service.dart';
import '../../../core/models/luci_model.dart';
import '../../../core/network/api_client.dart';

final whatsappServiceProvider = Provider<WhatsAppService>((ref) {
  return WhatsAppService(ref.watch(apiClientProvider));
});

abstract class WhatsAppState {}

class WhatsAppInitial extends WhatsAppState {}
class WhatsAppLoading extends WhatsAppState {}
class WhatsAppLoaded extends WhatsAppState {
  final WhatsAppConfig config;
  WhatsAppLoaded(this.config);
}
class WhatsAppError extends WhatsAppState {
  final String message;
  WhatsAppError(this.message);
}

class WhatsAppNotifier extends StateNotifier<WhatsAppState> {
  final WhatsAppService _service;

  WhatsAppNotifier(this._service) : super(WhatsAppInitial());

  Future<void> load(int businessId) async {
    state = WhatsAppLoading();
    try {
      final config = await _service.getConfig(businessId);
      if (config != null) {
        state = WhatsAppLoaded(config);
      } else {
        state = WhatsAppInitial();
      }
    } catch (e) {
      state = WhatsAppError(e.toString());
    }
  }

  Future<bool> save(int businessId, Map<String, dynamic> payload) async {
    try {
      final config = await _service.saveConfig(businessId, payload);
      if (config != null) {
        state = WhatsAppLoaded(config);
        return true;
      }
    } catch (_) {}
    return false;
  }

  Future<Map<String, dynamic>?> getQr(int businessId) async {
    return await _service.getQr(businessId);
  }
}

final whatsappProvider = StateNotifierProvider<WhatsAppNotifier, WhatsAppState>((ref) {
  return WhatsAppNotifier(ref.watch(whatsappServiceProvider));
});
