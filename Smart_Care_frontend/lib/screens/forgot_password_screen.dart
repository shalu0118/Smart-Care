import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

class ForgotPasswordScreen extends StatefulWidget {
  const ForgotPasswordScreen({super.key});

  @override
  State<ForgotPasswordScreen> createState() => _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends State<ForgotPasswordScreen> {
  final _emailController = TextEditingController();
  final _codeController = TextEditingController();
  final _newPasswordController = TextEditingController();
  final _confirmPasswordController = TextEditingController();
  final _api = ApiService();
  bool _isLoading = false;
  String? _message;
  bool _isError = false;
  bool _success = false;
  bool _codeSent = false;
  bool _showNew = false;
  bool _showConfirm = false;

  void _showError(String text) {
    setState(() {
      _isError = true;
      _message = text;
    });
  }

  // The server answered with an error (for example 400): show its message.
  // Only say "could not reach" when there was no answer at all.
  String _errorText(DioException e) {
    final data = e.response?.data;
    if (data is Map && data["message"] != null) {
      return data["message"].toString();
    }
    if (e.response == null) {
      return "Could not reach the server. Check run.py is running.";
    }
    return "Something went wrong. Please try again.";
  }

  // Step 1: ask the server to email a 6-digit code.
  Future<void> _sendCode() async {
    final email = _emailController.text.trim();
    if (email.isEmpty) {
      _showError("Enter your account email");
      return;
    }

    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final response = await _api.forgotPassword(email);
      setState(() {
        _codeSent = true;
        _isError = false;
        _message =
            response.data["message"]?.toString() ??
            "If that email is registered, a reset code has been sent.";
      });
    } on DioException catch (e) {
      _showError(_errorText(e));
    } catch (e) {
      _showError("Something went wrong. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  // Step 2: send the code with the new password.
  Future<void> _handleReset() async {
    if (_codeController.text.trim().isEmpty ||
        _newPasswordController.text.isEmpty ||
        _confirmPasswordController.text.isEmpty) {
      _showError("Incomplete details");
      return;
    }
    if (_newPasswordController.text != _confirmPasswordController.text) {
      _showError("Passwords don't match");
      return;
    }
    if (_newPasswordController.text.length < 8) {
      _showError("Password must be at least 8 characters");
      return;
    }

    setState(() {
      _isLoading = true;
      _message = null;
    });

    try {
      final response = await _api.resetPassword(
        _emailController.text.trim(),
        _codeController.text.trim(),
        _newPasswordController.text,
      );
      if (response.data["status"] == "success") {
        setState(() {
          _success = true;
          _isError = false;
          _message = "Password updated. Go back and log in.";
        });
      } else {
        _showError(
          response.data["message"]?.toString() ?? "Something went wrong.",
        );
      }
    } on DioException catch (e) {
      _showError(_errorText(e));
    } catch (e) {
      _showError("Something went wrong. Please try again.");
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _changeEmail() {
    setState(() {
      _codeSent = false;
      _message = null;
      _codeController.clear();
      _newPasswordController.clear();
      _confirmPasswordController.clear();
    });
  }

  @override
  void dispose() {
    _emailController.dispose();
    _codeController.dispose();
    _newPasswordController.dispose();
    _confirmPasswordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);

    final String buttonLabel = _success
        ? "Back to Login"
        : (_codeSent ? "Reset Password" : "Send code");
    final VoidCallback? onButtonPressed = _isLoading
        ? null
        : (_success
              ? () => Navigator.of(context).pop()
              : (_codeSent ? _handleReset : _sendCode));

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        title: Text("Reset Password", style: TextStyle(color: c.onSurface)),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              _codeSent
                  ? "Enter the 6-digit code from your email and choose a new password. The code works for 10 minutes."
                  : "Enter your account email. We will send a 6-digit code to reset your password.",
              style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
            ),
            const SizedBox(height: 16),
            if (!_codeSent)
              _field(
                c,
                _emailController,
                "Your account email",
                Icons.badge_outlined,
                keyboardType: TextInputType.emailAddress,
              )
            else ...[
              Text(
                "Code sent to ${_emailController.text.trim()}",
                style: TextStyle(color: c.onSurface, fontSize: 13),
              ),
              const SizedBox(height: 14),
              _field(
                c,
                _codeController,
                "6-digit code",
                Icons.pin_outlined,
                keyboardType: TextInputType.number,
                maxLength: 6,
              ),
              const SizedBox(height: 14),
              _field(
                c,
                _newPasswordController,
                "New password",
                Icons.lock_outline,
                obscure: !_showNew,
                onToggleObscure: () => setState(() => _showNew = !_showNew),
              ),
              const SizedBox(height: 14),
              _field(
                c,
                _confirmPasswordController,
                "Confirm password",
                Icons.lock_reset_outlined,
                obscure: !_showConfirm,
                onToggleObscure: () =>
                    setState(() => _showConfirm = !_showConfirm),
              ),
            ],
            const SizedBox(height: 20),
            if (_message != null)
              Text(
                _message!,
                style: TextStyle(
                  color: _isError ? Colors.redAccent : c.secondary,
                ),
              ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: onButtonPressed,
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
                      buttonLabel,
                      style: const TextStyle(color: Colors.white),
                    ),
            ),
            if (_codeSent && !_success) ...[
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  TextButton(
                    onPressed: _isLoading ? null : _sendCode,
                    child: const Text("Send code again"),
                  ),
                  TextButton(
                    onPressed: _isLoading ? null : _changeEmail,
                    child: const Text("Change email"),
                  ),
                ],
              ),
              Text(
                "A new code can be requested after one minute.",
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ],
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
    int? maxLength,
  }) {
    return TextField(
      controller: controller,
      obscureText: obscure,
      keyboardType: keyboardType,
      maxLength: maxLength,
      style: TextStyle(color: c.onSurface),
      decoration: InputDecoration(
        hintText: hint,
        counterText: '',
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
