import '../../../core/models/luci_model.dart';
import '../../../core/network/api_client.dart';

class WhatsAppService {
  final ApiClient _api;

  WhatsAppService(this._api);

  Future<WhatsAppConfig?> getConfig(int businessId) async {
    final resp = await _api.get('/whatsapp/config/$businessId');
    if (resp.success && resp.data != null) {
      return WhatsAppConfig.fromJson(resp.data);
    }
    return null;
  }

  Future<WhatsAppConfig?> saveConfig(int businessId, Map<String, dynamic> payload) async {
    final resp = await _api.post('/whatsapp/config', body: {
      'business_id': businessId,
      ...payload,
    });
    if (resp.success && resp.data != null) {
      return WhatsAppConfig.fromJson(resp.data);
    }
    return null;
  }

  Future<Map<String, dynamic>?> getQr(int businessId) async {
    final resp = await _api.get('/whatsapp/qr/$businessId');
    if (resp.success) {
      return resp.data;
    }
    return null;
  }
}
