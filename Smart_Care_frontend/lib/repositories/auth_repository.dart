import '../services/api_service.dart';
import '../models/user_model.dart';

class AuthRepository {
  final ApiService _api = ApiService();

  Future<UserModel> login(String email, String password) async {
    final response = await _api.login(email, password);
    final data = response.data;

    if (data["status"] == "success") {
      await _api.saveToken(data["access_token"]);
      return UserModel.fromJson(data["user"]);
    }
    throw Exception(data["message"] ?? "Login failed");
  }

  Future<void> logout() async {
    await _api.clearToken();
  }
}
