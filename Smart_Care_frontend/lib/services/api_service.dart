import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

// NOTE: On an Android emulator, use 10.0.2.2 instead of 127.0.0.1.
// For Chrome/web testing, 127.0.0.1 is correct as-is.
class ApiService {
  static const String baseUrl = 'http://192.168.1.7:5000';

  static final ApiService _instance = ApiService._internal();
  factory ApiService() => _instance;

  /// Called when the server says the login has run out (or is not valid).
  /// main.dart sets this to send the user to the login screen.
  static void Function()? onSessionExpired;

  late final Dio dio;
  final _storage = const FlutterSecureStorage();

  ApiService._internal() {
    dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 60),
        sendTimeout: const Duration(seconds: 60),
      ),
    );

    dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          final token = await _storage.read(key: "access_token");
          if (token != null) {
            options.headers["Authorization"] = "Bearer $token";
          }
          return handler.next(options);
        },
        onError: (e, handler) async {
          final code = e.response?.statusCode;
          final hadToken = e.requestOptions.headers.containsKey(
            "Authorization",
          );
          final isLogin = e.requestOptions.path.contains('/api/auth/login');
          if (hadToken && !isLogin && (code == 401 || code == 422)) {
            await clearToken();
            onSessionExpired?.call();
          }
          return handler.next(e);
        },
      ),
    );
  }

  Future<void> saveToken(String token) async {
    await _storage.write(key: "access_token", value: token);
  }

  Future<String?> getToken() async {
    return _storage.read(key: "access_token");
  }

  /// Signs out: removes the saved login and the saved copy of the user.
  Future<void> clearToken() async {
    await _storage.delete(key: "access_token");
    await _storage.delete(key: "cached_user");
  }

  // A copy of the user's details, so the app can open without the server.
  Future<void> cacheUser(Map<String, dynamic> user) async {
    await _storage.write(key: "cached_user", value: jsonEncode(user));
  }

  Future<Map<String, dynamic>?> cachedUser() async {
    try {
      final raw = await _storage.read(key: "cached_user");
      if (raw == null) return null;
      return Map<String, dynamic>.from(jsonDecode(raw));
    } catch (_) {
      return null;
    }
  }

  // The "Remember me" tick on the login screen.
  Future<void> setRememberMe(bool value) async {
    await _storage.write(key: "remember_me", value: value ? "true" : "false");
  }

  Future<bool> rememberMe() async {
    return (await _storage.read(key: "remember_me")) != "false";
  }

  // ---------------- AUTH ----------------
  Future<Response> login(String email, String password) {
    return dio.post(
      "/api/auth/login",
      data: {"email": email, "password": password},
    );
  }

  Future<Response> getCurrentUser() {
    return dio.get("/api/auth/me");
  }

  Future<Response> updateProfile(Map<String, dynamic> updates) {
    return dio.put("/api/auth/me", data: updates);
  }

  Future<Response> sendChatMessage(String message, {String language = "en"}) {
    return dio.post(
      "/api/chatbot/message",
      data: {"message": message, "language": language},
    );
  }

  Future<Response> register(Map<String, dynamic> profileData) {
    return dio.post("/api/user/profile", data: profileData);
  }

  Future<Response> forgotPassword(String email) {
    return dio.post("/api/auth/forgot-password", data: {"email": email});
  }

  Future<Response> resetPassword(
    String email,
    String code,
    String newPassword,
  ) {
    return dio.post(
      "/api/auth/reset-password",
      data: {"email": email, "code": code, "new_password": newPassword},
    );
  }

  Future<Response> deleteAccount(String password) {
    return dio.delete("/api/auth/me", data: {"password": password});
  }

  // ---------------- SYMPTOM CHECK ----------------
  Future<Response> checkSymptom(String symptomText) {
    return dio.post("/api/symptom", data: {"symptom_text": symptomText});
  }

  Future<Response> scanPrescription(String imagePath) {
    final formData = FormData.fromMap({
      "image": MultipartFile.fromFileSync(
        imagePath,
        filename: "prescription.jpg",
      ),
    });
    return dio.post("/api/prescription/scan", data: formData);
  }

  // ---------------- VITALS ----------------
  Future<Response> syncVitals({int? heartRate, int? spo2, int? bloodSugar}) {
    return dio.post(
      "/api/vitals/sync",
      data: {"heart_rate": heartRate, "spo2": spo2, "blood_sugar": bloodSugar},
    );
  }

  Future<Response> getLatestVitals() {
    return dio.get("/api/vitals/latest");
  }

  // ---------------- REMINDERS ----------------
  Future<Response> getReminders() {
    return dio.get("/api/reminders");
  }

  Future<Response> createReminder(String medicineName, String doseTime) {
    return dio.post(
      "/api/reminders",
      data: {"medicine_name": medicineName, "dose_time": doseTime},
    );
  }

  Future<Response> markTaken(int reminderId) {
    return dio.post(
      "/api/reminders/mark-taken",
      data: {"reminder_id": reminderId},
    );
  }

  // ---------------- HYDRATION ----------------
  Future<Response> getHydrationToday() {
    return dio.get("/api/hydration/today");
  }

  Future<Response> addWater({double amountLiters = 0.25}) {
    return dio.post(
      "/api/hydration/add-water",
      data: {"amount_liters": amountLiters},
    );
  }

  // ---------------- MEALS ----------------
  Future<Response> getMealRecommendations() {
    return dio.get("/api/meals/recommendations");
  }

  // ---------------- RECORDS ----------------
  Future<Response> getRecords() {
    return dio.get("/api/records");
  }

  Future<Response> uploadRecordMeta(String title, String recordType) {
    return dio.post(
      "/api/records/upload",
      data: {"title": title, "record_type": recordType},
    );
  }

  Future<Response> shareRecord(int recordId) {
    return dio.post("/api/records/$recordId/share");
  }

  // ---------------- CONSULTANT BOOKING ----------------
  Future<Response> getDoctors({String? specialty, String? city}) {
    return dio.get(
      "/api/doctors",
      queryParameters: {
        if (specialty != null && specialty.isNotEmpty) "specialty": specialty,
        if (city != null && city.isNotEmpty) "city": city,
      },
    );
  }

  Future<Response> getDoctorSlots(int doctorId, String date) {
    return dio.get(
      "/api/doctors/$doctorId/slots",
      queryParameters: {"date": date},
    );
  }

  Future<Response> bookAppointment({
    required int doctorId,
    required String date,
    required String slotTime,
    String? reason,
  }) {
    return dio.post(
      "/api/appointments",
      data: {
        "doctor_id": doctorId,
        "appointment_date": date,
        "slot_time": slotTime,
        "reason": reason,
      },
    );
  }

  Future<Response> getMyAppointments() {
    return dio.get("/api/appointments");
  }

  Future<Response> cancelAppointment(int appointmentId) {
    return dio.post("/api/appointments/$appointmentId/cancel");
  }
}
