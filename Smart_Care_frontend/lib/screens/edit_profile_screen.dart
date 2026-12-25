import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';

class EditProfileScreen extends StatefulWidget {
  final Map<String, dynamic> user;
  const EditProfileScreen({super.key, required this.user});

  @override
  State<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends State<EditProfileScreen> {
  late TextEditingController _ageController;
  late TextEditingController _heightController;
  late TextEditingController _weightController;
  late TextEditingController _allergiesController;
  late TextEditingController _conditionsController;
  late TextEditingController _medicationsController;

  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _ageController = TextEditingController(
      text: widget.user["age"]?.toString() ?? "",
    );
    _heightController = TextEditingController(
      text: widget.user["height"]?.toString() ?? "",
    );
    _weightController = TextEditingController(
      text: widget.user["weight"]?.toString() ?? "",
    );
    _allergiesController = TextEditingController(
      text: widget.user["allergies"] ?? "",
    );
    _conditionsController = TextEditingController(
      text: widget.user["existing_conditions"] ?? "",
    );
    _medicationsController = TextEditingController(
      text: widget.user["current_medications"] ?? "",
    );
  }

  @override
  void dispose() {
    _ageController.dispose();
    _heightController.dispose();
    _weightController.dispose();
    _allergiesController.dispose();
    _conditionsController.dispose();
    _medicationsController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    setState(() {
      _isSaving = true;
      _error = null;
    });

    try {
      final updates = {
        "age": int.tryParse(_ageController.text),
        "height": double.tryParse(_heightController.text),
        "weight": double.tryParse(_weightController.text),
        "allergies": _allergiesController.text,
        "existing_conditions": _conditionsController.text,
        "current_medications": _medicationsController.text,
      };

      await ApiService().updateProfile(updates);
      if (!mounted) return;
      Navigator.of(context).pop(true); // return true to signal "saved"
    } catch (e) {
      setState(() => _error = "Could not save changes. Try again.");
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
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
          "Edit Medical Profile",
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _field(
                c,
                "Age",
                _ageController,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 14),
              _field(
                c,
                "Height (cm)",
                _heightController,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 14),
              _field(
                c,
                "Weight (kg)",
                _weightController,
                keyboardType: TextInputType.number,
              ),
              const SizedBox(height: 14),
              _field(c, "Allergies", _allergiesController, maxLines: 2),
              const SizedBox(height: 14),
              _field(
                c,
                "Existing Conditions",
                _conditionsController,
                maxLines: 2,
              ),
              const SizedBox(height: 14),
              _field(
                c,
                "Current Medications",
                _medicationsController,
                maxLines: 2,
              ),
              const SizedBox(height: 24),

              if (_error != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Text(
                    _error!,
                    style: const TextStyle(
                      color: Colors.redAccent,
                      fontSize: 12,
                    ),
                  ),
                ),

              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: _isSaving ? null : _save,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: c.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: _isSaving
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Text(
                          "Save Changes",
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _field(
    AppColors c,
    String label,
    TextEditingController controller, {
    TextInputType? keyboardType,
    int maxLines = 1,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: TextStyle(
            color: c.onSurfaceVariant,
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          controller: controller,
          keyboardType: keyboardType,
          maxLines: maxLines,
          style: TextStyle(color: c.onSurface, fontSize: 13),
          decoration: InputDecoration(
            filled: true,
            fillColor: c.surfaceContainer,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: c.cardBorder),
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 10,
            ),
          ),
        ),
      ],
    );
  }
}
