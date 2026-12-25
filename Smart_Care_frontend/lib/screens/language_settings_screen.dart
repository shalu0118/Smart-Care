import 'package:dio/dio.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';

/// App language settings. Loads from and saves to the Flask route
/// /api/settings/language. Every change is saved straight away.
class LanguageSettingsScreen extends StatefulWidget {
  final Dio dio;

  const LanguageSettingsScreen({super.key, required this.dio});

  @override
  State<LanguageSettingsScreen> createState() => _LanguageSettingsScreenState();
}

class _LanguageSettingsScreenState extends State<LanguageSettingsScreen> {
  static const _url = '/api/settings/language';

  Map<String, dynamic> _s = {}; // what the screen shows
  Map<String, dynamic> _saved = {}; // what the server has
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await widget.dio.get(_url);
      final data = Map<String, dynamic>.from(res.data['settings']);
      if (!mounted) return;
      setState(() {
        _s = Map.from(data);
        _saved = Map.from(data);
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load language settings.';
        _loading = false;
      });
    }
  }

  Future<void> _save(String key, dynamic value) async {
    setState(() => _s[key] = value);
    try {
      await widget.dio.put(_url, data: {key: value});
      _saved[key] = value;
    } catch (_) {
      if (!mounted) return;
      setState(() => _s[key] = _saved[key]); // put the old value back
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not save. Check your connection.')),
      );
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
        iconTheme: IconThemeData(color: c.onSurface),
        title: Text(
          'App Language',
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _error!,
                    style: const TextStyle(color: Colors.redAccent),
                  ),
                  const SizedBox(height: 12),
                  ElevatedButton(onPressed: _load, child: const Text('Retry')),
                ],
              ),
            )
          : SafeArea(
              child: ListView(
                padding: const EdgeInsets.all(16),
                children: [
                  _sectionHeader(c, 'Interface Language'),
                  _card(c, [
                    _dropdownRow<String>(
                      c,
                      Icons.translate,
                      'Interface language',
                      'Instantly translates the conversation with the chatbot into your preferred language.',
                      'interface_language',
                      const <String, String>{
                        'en': 'English',
                        'kn': 'Kannada (ಕನ್ನಡ)',
                        'hi': 'Hindi (हिन्दी)',
                        'ta': 'Tamil (தமிழ்)',
                        'te': 'Telugu (తెలుగు)',
                      },
                    ),
                  ]),
                  const SizedBox(height: 16),
                  _sectionHeader(c, 'Medical and Clinical Terminology'),
                  _terminologyCard(c),
                  const SizedBox(height: 16),
                  _sectionHeader(c, ' Medical Translation Assist'),
                  _card(c, [
                    _switchRow(
                      c,
                      Icons.description_outlined,
                      'translation_assist',
                      'Prescription and doctor note translation',
                      'Automatically translates incoming doctor notes, digital prescription summaries, and discharge slips into your selected interface language.',
                    ),
                    _dropdownRow<String>(
                      c,
                      Icons.record_voice_over_outlined,
                      'Voice to text translation mode',
                      'Translates voice triage input to English automatically.',
                      'voice_translation',
                      const <String, String>{
                        'off': 'Keep original language',
                        'to_english': 'Translate to English',
                      },
                    ),
                  ]),
                ],
              ),
            ),
    );
  }

  // Standard medical terms or local terms, with a  example.
  Widget _terminologyCard(AppColors c) {
    final local = _s['clinical_terms'] == 'local';
    return _card(c, [
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Row(
          children: [
            _iconTile(c, Icons.local_hospital_outlined),
            const SizedBox(width: 12),
            Expanded(
              child: _titleBlock(
                c,
                'Regional clinical terms',
                'Changes how medical places and items are named.',
              ),
            ),
          ],
        ),
      ),
      const SizedBox(height: 10),
      SizedBox(
        width: double.infinity,
        child: SegmentedButton<String>(
          showSelectedIcon: false,
          style: SegmentedButton.styleFrom(
            visualDensity: VisualDensity.compact,
            foregroundColor: c.onSurfaceVariant,
            selectedForegroundColor: c.background,
            selectedBackgroundColor: c.primary,
            side: BorderSide(color: c.surfaceContainerHighest),
            textStyle: const TextStyle(fontSize: 11),
          ),
          segments: const [
            ButtonSegment(value: 'standard', label: Text('Standard medical')),
            ButtonSegment(value: 'local', label: Text('Local terms')),
          ],
          selected: {_s['clinical_terms'] as String},
          onSelectionChanged: (v) => _save('clinical_terms', v.first),
        ),
      ),
      Padding(
        padding: const EdgeInsets.only(top: 10, bottom: 8),
        child: Text(
          local ? 'Example: casualty, chemist' : 'Example: ER, pharmacy',
          style: TextStyle(color: c.primary, fontSize: 11),
        ),
      ),
    ]);
  }

  // ---------- shared pieces, styled like account_settings_screen.dart ----------

  Widget _sectionHeader(AppColors c, String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8, left: 4),
      child: Text(
        title.toUpperCase(),
        style: TextStyle(
          color: c.onSurfaceVariant,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _card(AppColors c, List<Widget> children) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      decoration: BoxDecoration(
        color: c.surfaceContainer,
        borderRadius: BorderRadius.circular(16),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: children,
      ),
    );
  }

  Widget _iconTile(AppColors c, IconData icon) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: c.surfaceContainerHigh,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: c.secondary, size: 18),
    );
  }

  Widget _titleBlock(AppColors c, String title, String? subtitle) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            color: c.onSurface,
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
          ),
        ],
      ],
    );
  }

  Widget _switchRow(
    AppColors c,
    IconData icon,
    String key,
    String title,
    String subtitle,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _iconTile(c, icon),
          const SizedBox(width: 12),
          Expanded(child: _titleBlock(c, title, subtitle)),
          const SizedBox(width: 8),
          Switch(
            value: _s[key] as bool,
            activeTrackColor: c.primary,
            onChanged: (v) => _save(key, v),
          ),
        ],
      ),
    );
  }

  Widget _dropdownRow<T extends Object>(
    AppColors c,
    IconData icon,
    String title,
    String? subtitle,
    String key,
    Map<T, String> options,
  ) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _iconTile(c, icon),
              const SizedBox(width: 12),
              Expanded(child: _titleBlock(c, title, subtitle)),
            ],
          ),
          const SizedBox(height: 8),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12),
            decoration: BoxDecoration(
              color: c.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(10),
            ),
            child: DropdownButton<T>(
              value: _s[key] as T,
              isExpanded: true,
              underline: const SizedBox.shrink(),
              dropdownColor: c.surfaceContainerHigh,
              iconEnabledColor: c.primary,
              style: TextStyle(color: c.onSurface, fontSize: 13),
              items: [
                for (final e in options.entries)
                  DropdownMenuItem<T>(value: e.key, child: Text(e.value)),
              ],
              onChanged: (v) {
                if (v != null) _save(key, v);
              },
            ),
          ),
        ],
      ),
    );
  }
}
