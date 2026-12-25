import 'package:health/health.dart';

class HealthService {
  static final HealthService instance = HealthService._();
  HealthService._();

  final Health _health = Health();

  static const _types = [
    HealthDataType.HEART_RATE,
    HealthDataType.BLOOD_OXYGEN,
  ];
  static const _perms = [HealthDataAccess.READ, HealthDataAccess.READ];

  /// Asks Health Connect for permission. Returns true if allowed.
  Future<bool> connect() async {
    await _health.configure();
    final status = await _health.getHealthConnectSdkStatus();
    if (status != HealthConnectSdkStatus.sdkAvailable) return false;
    return await _health.requestAuthorization(_types, permissions: _perms);
  }

  /// Latest heart rate and SpO2 from the last 24 hours.
  Future<Map<String, int?>> latest() async {
    final now = DateTime.now();
    final data = await _health.getHealthDataFromTypes(
      types: _types,
      startTime: now.subtract(const Duration(days: 1)),
      endTime: now,
    );
    data.sort((a, b) => b.dateTo.compareTo(a.dateTo));

    int? pick(HealthDataType type) {
      for (final p in data) {
        if (p.type == type && p.value is NumericHealthValue) {
          return (p.value as NumericHealthValue).numericValue.round();
        }
      }
      return null;
    }

    var spo2 = pick(HealthDataType.BLOOD_OXYGEN);
    if (spo2 != null && spo2 <= 1) spo2 = spo2 * 100;

    return {"heart_rate": pick(HealthDataType.HEART_RATE), "spo2": spo2};
  }
}
