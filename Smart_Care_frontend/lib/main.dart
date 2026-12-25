import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/theme/app_colors.dart';
import 'core/theme/theme_notifier.dart';
import 'models/user_model.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'services/api_service.dart';

final navigatorKey = GlobalKey<NavigatorState>();

void main() {
  // If the server says the login has run out, go back to the login screen.
  ApiService.onSessionExpired = () {
    navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginScreen()),
      (route) => false,
    );
  };

  runApp(
    ChangeNotifierProvider(
      create: (_) => ThemeNotifier(),
      child: const SmartCareApp(),
    ),
  );
}

class SmartCareApp extends StatelessWidget {
  const SmartCareApp({super.key});

  @override
  Widget build(BuildContext context) {
    final themeNotifier = context.watch<ThemeNotifier>();
    return MaterialApp(
      title: 'Smart Care',
      debugShowCheckedModeBanner: false,
      navigatorKey: navigatorKey,
      themeMode: themeNotifier.themeMode,
      theme: ThemeData.light(),
      darkTheme: ThemeData.dark(),
      // Applies the text size chosen in Accessibility to every screen,
      // on top of the phone's own font size setting.
      builder: (context, child) {
        final mq = MediaQuery.of(context);
        return MediaQuery(
          data: mq.copyWith(
            textScaler: TextScaler.linear(
              mq.textScaler.scale(1.0) * themeNotifier.textScale,
            ),
          ),
          child: child!,
        );
      },
      home: const _StartupGate(),
    );
  }
}

/// The first screen. If a login is saved on this phone it opens Home straight
/// away. Otherwise it shows the login screen.
class _StartupGate extends StatefulWidget {
  const _StartupGate();

  @override
  State<_StartupGate> createState() => _StartupGateState();
}

class _StartupGateState extends State<_StartupGate> {
  bool _cannotReach = false;

  @override
  void initState() {
    super.initState();
    _start();
  }

  void _go(Widget screen) {
    if (!mounted) return;
    Navigator.of(context)
        .pushReplacement(MaterialPageRoute(builder: (_) => screen));
  }

  Future<void> _start() async {
    setState(() => _cannotReach = false);
    final api = ApiService();

    final token = await api.getToken();
    if (token == null) return _go(const LoginScreen());

    // "Remember me" was left unticked at login: sign in again on each start.
    if (!await api.rememberMe()) {
      await api.clearToken();
      return _go(const LoginScreen());
    }

    try {
      final res = await api.getCurrentUser();
      final data = Map<String, dynamic>.from(res.data["user"]);
      await api.cacheUser(data);
      if (!mounted) return;
      await context.read<ThemeNotifier>().loadAccessibility();
      _go(HomeScreen(user: UserModel.fromJson(data)));
    } on DioException catch (e) {
      // The login ran out: the request handler in ApiService has already
      // cleared it and moved to the login screen.
      if (!mounted) return;
      final code = e.response?.statusCode;
      if (code == 401 || code == 422) return _go(const LoginScreen());

      // The server cannot be reached or had an error. Do not sign the user out for that.
      final saved = await api.cachedUser();
      if (!mounted) return;
      if (saved != null) {
        _go(HomeScreen(user: UserModel.fromJson(saved)));
      } else {
        setState(() => _cannotReach = true);
      }
    } catch (_) {
      if (mounted) setState(() => _cannotReach = true);
    }
  }

  Future<void> _logInAgain() async {
    await ApiService().clearToken();
    _go(const LoginScreen());
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      body: Center(
        child: _cannotReach
            ? Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.wifi_off, color: c.primary, size: 36),
                    const SizedBox(height: 12),
                    Text(
                      "Can't reach the Smart Care server",
                      style: TextStyle(
                        color: c.onSurface,
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      "Check your Wi-Fi and that the backend is running.",
                      textAlign: TextAlign.center,
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
                    ),
                    const SizedBox(height: 16),
                    ElevatedButton(
                      onPressed: _start,
                      child: const Text("Try again"),
                    ),
                    TextButton(
                      onPressed: _logInAgain,
                      child: const Text("Log in again"),
                    ),
                  ],
                ),
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.favorite, color: c.primary, size: 36),
                  const SizedBox(height: 16),
                  const SizedBox(
                    height: 22,
                    width: 22,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ],
              ),
      ),
    );
  }
}
