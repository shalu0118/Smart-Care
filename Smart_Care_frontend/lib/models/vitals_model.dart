class VitalsModel {
  final int? heartRate;
  final int? spo2;
  final int? bloodSugar;
  final String recordedAt;

  VitalsModel({
    this.heartRate,
    this.spo2,
    this.bloodSugar,
    required this.recordedAt,
  });

  factory VitalsModel.fromJson(Map<String, dynamic> json) {
    return VitalsModel(
      heartRate: json["heart_rate"],
      spo2: json["spo2"],
      bloodSugar: json["blood_sugar"],
      recordedAt: json["recorded_at"] ?? "",
    );
  }
}
