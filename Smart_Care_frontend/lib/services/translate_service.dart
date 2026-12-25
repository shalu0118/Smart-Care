import 'api_service.dart';

class TranslateService {
  TranslateService._();
  static final TranslateService instance = TranslateService._();

  /// target: 'en', 'ta', 'kn', 'hi' or 'te'. Returns the original text on any failure.
  Future<String> translate(String text, String target) async {
    if (text.trim().isEmpty || target == 'en') return text;
    try {
      final res = await ApiService().dio.post(
        '/api/translate',
        data: {'text': text, 'target': target},
      );
      return (res.data['translated'] ?? text).toString();
    } catch (_) {
      return text;
    }
  }

  /// The language picked in App Language settings ('en' if it can't be loaded).
  Future<String> currentLanguage() async {
    try {
      final res = await ApiService().dio.get('/api/settings/language');
      return (res.data['settings']['interface_language'] ?? 'en').toString();
    } catch (_) {
      return 'en';
    }
  }
}
