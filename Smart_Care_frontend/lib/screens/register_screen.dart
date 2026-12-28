import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'policy_screen.dart';
import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});

  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _nameController = TextEditingController();
  final _ageController = TextEditingController();
  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _api = ApiService();
  bool _isLoading = false;
  String? _message;
  bool _success = false;
  bool _showPassword = false;
  bool _showConfirm = false;

  Future<void> _handleRegister() async {
    if (_nameController.text.trim().isEmpty ||
        _ageController.text.trim().isEmpty ||
        _emailController.text.trim().isEmpty ||
        _passwordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      setState(() {
        _success = false;
        _message = "Incomplete details";
      });
      return;
    }
    if (_passwordController.text != _confirmPasswordController.text) {
      setState(() {
        _success = false;
        _message = "Passwords don't match";
      });
      return;
    }

    final agreed = await Navigator.of(context)
        .push<bool>(MaterialPageRoute(builder: (_) => const PolicyScreen()));
    if (agreed != true || !mounted) return;

    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final response = await _api.register({
        "name": _nameController.text.trim(),
        "age": int.tryParse(_ageController.text.trim()) ?? 0,
        "email": _emailController.text.trim(),
        "password": _passwordController.text,
        "confirm_password": _confirmPasswordController.text,
      });

      if (response.data["status"] == "success") {
        setState(() {
          _success = true;
          _message = "Account created! Go back and log in.";
        });
      } else {
        setState(
          () => _message = response.data["message"] ?? "Something went wrong.",
        );
      }
    } on DioException catch (e) {
      // The server answered with an error (for example 400): show its message.
      // Only say "could not reach" when there was no answer at all.
      final data = e.response?.data;
      setState(() {
        if (data is Map && data["message"] != null) {
          _message = data["message"].toString();
        } else if (e.response == null) {
          _message = "Could not reach the server. Check run.py is running.";
        } else {
          _message = "Something went wrong. Please try again.";
        }
      });
    } catch (e) {
      setState(() => _message = "Something went wrong. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _ageController.dispose();
    _emailController.dispose();
    _passwordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text(
          "Create Health Account",
          style: TextStyle(color: c.onSurface),
        ),
      ),
      body: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _field(c, _nameController, "Full name", Icons.person_outline),
            const SizedBox(height: 14),
            _field(
              c,
              _ageController,
              "Age",
              Icons.cake_outlined,
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 14),
            _field(c, _emailController, "Email", Icons.badge_outlined),
            const SizedBox(height: 14),
            _field(
              c,
              _passwordController,
              "Password",
              Icons.lock_outline,
              obscure: !_showPassword,
              onToggleObscure: () =>
                  setState(() => _showPassword = !_showPassword),
            ),
            const SizedBox(height: 20),
            _field(
              c,
              _confirmPasswordController,
              "Confirm Password",
              Icons.lock_reset_outlined,
              obscure: !_showConfirm,
              onToggleObscure: () =>
                  setState(() => _showConfirm = !_showConfirm),
            ),
            const SizedBox(height: 20),
            if (_message != null)
              Text(
                _message!,
                style: TextStyle(
                  color: _success ? c.secondary : Colors.redAccent,
                ),
              ),

            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _isLoading
                  ? null
                  : (_success
                        ? () => Navigator.of(context).pop()
                        : _handleRegister),
              style: ElevatedButton.styleFrom(
                backgroundColor: c.primaryContainer,
                padding: const EdgeInsets.symmetric(vertical: 14),
              ),
              child: _isLoading
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : Text(
                      _success ? "Back to Login" : "Create Account",
                      style: const TextStyle(color: Colors.white),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(
    AppColors c,
    TextEditingController controller,
    String hint,
    IconData icon, {
    bool obscure = false,
    VoidCallback? onToggleObscure,
    TextInputType? keyboardType,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      style: TextStyle(color: c.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: TextStyle(color: c.onSurfaceVariant.withValues(alpha: 0.5)),
        prefixIcon: Icon(icon, size: 18, color: c.onSurfaceVariant),
        suffixIcon: onToggleObscure == null
            ? null
            : IconButton(
                icon: Icon(
                  obscure
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  size: 18,
                  color: c.onSurfaceVariant,
                ),
                onPressed: onToggleObscure,
              ),
        filled: true,
        fillColor: c.surfaceContainer,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: c.cardBorder),
        ),
      ),
    );
  }
}
