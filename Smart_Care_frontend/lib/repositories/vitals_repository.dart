import '../services/api_service.dart';
import '../models/vitals_model.dart';

class VitalsRepository {
  final ApiService _api = ApiService();

  Future<VitalsModel?> getLatest() async {
    final response = await _api.getLatestVitals();
    final data = response.data;
    if (data["vitals"] == null) return null;
    return VitalsModel.fromJson(data["vitals"]);
  }

  Future<VitalsModel> sync({int? heartRate, int? spo2, int? bloodSugar}) async {
    final response = await _api.syncVitals(
      heartRate: heartRate,
      spo2: spo2,
      bloodSugar: bloodSugar,
    );
    return VitalsModel.fromJson(response.data["vitals"]);
  }
}
