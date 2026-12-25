import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/theme/app_colors.dart';
import '../services/api_service.dart';
import 'prescription_scan_screen.dart';
import '../widgets/body_avatar/body_avatar_sheet.dart';

const String _greetingText =
    "Hello! How can I assist your health and symptoms today?";

class ChatMessage {
  final String text;
  final bool isUser;
  final DateTime time;
  ChatMessage({required this.text, required this.isUser, required this.time});

  Map<String, dynamic> toJson() => {
    'text': text,
    'isUser': isUser,
    'time': time.toIso8601String(),
  };

  factory ChatMessage.fromJson(Map<String, dynamic> j) => ChatMessage(
    text: (j['text'] ?? '') as String,
    isUser: (j['isUser'] ?? false) as bool,
    time: DateTime.tryParse((j['time'] ?? '') as String) ?? DateTime.now(),
  );
}

class ChatbotScreen extends StatefulWidget {
  const ChatbotScreen({super.key});

  @override
  State<ChatbotScreen> createState() => _ChatbotScreenState();
}

class _ChatbotScreenState extends State<ChatbotScreen> {
  final _controller = TextEditingController();
  final _scrollController = ScrollController();
  final SpeechToText _speech = SpeechToText();
  bool _isSending = false;
  bool _listening = false;
  bool _speechReady = false;
  String _language = "en";

  // Saved chats (kept on this phone, newest 10 only)
  static const int _maxSessions = 10;
  String _sessionId = DateTime.now().millisecondsSinceEpoch.toString();
  String _storeKey = 'chat_sessions_guest';

  // Theme colors from the last build. AppColors.of(context) can only be called
  // while building, so button taps (+ and menu) use this copy instead.
  AppColors? _colors;

  // Speech recognition language for each app language
  static const Map<String, String> _speechLocales = {
    'en': 'en_IN',
    'ta': 'ta_IN',
    'kn': 'kn_IN',
    'hi': 'hi_IN',
    'te': 'te_IN',
  };

  @override
  void initState() {
    super.initState();
    _loadLanguage();
    _initStore();
  }

  Future<void> _loadLanguage() async {
    try {
      final res = await ApiService().dio.get('/api/settings/language');
      final lang = res.data['settings']['interface_language'];
      if (lang is String && mounted) setState(() => _language = lang);
    } catch (_) {
      // keep English if the setting can't be loaded
    }
  }

  // ---------------- Saved chats ----------------

  Future<void> _initStore() async {
    // One list of chats per logged-in user, so accounts don't mix
    final user = await ApiService().cachedUser();
    final id = user?['id'] ?? user?['user_id'] ?? user?['email'];
    if (id != null) _storeKey = 'chat_sessions_$id';
  }

  Future<List<Map<String, dynamic>>> _readSessions() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_storeKey);
      if (raw == null) return [];
      final list = jsonDecode(raw) as List;
      return list.map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeSessions(List<Map<String, dynamic>> sessions) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_storeKey, jsonEncode(sessions));
    } catch (_) {
      // saving is best effort
    }
  }

  Future<void> _saveSession() async {
    // Copy the chat first, because the user may tap "New chat" while we save
    final id = _sessionId;
    final snapshot = List<ChatMessage>.from(_messages);
    final firstUser = snapshot.where((m) => m.isUser).toList();
    if (firstUser.isEmpty) return;

    final sessions = await _readSessions();
    sessions.removeWhere((s) => s['id'] == id);

    final title = firstUser.first.text;
    sessions.insert(0, {
      'id': id,
      'title': title.length > 40 ? '${title.substring(0, 40)}...' : title,
      'updated': DateTime.now().toIso8601String(),
      'messages': snapshot.map((m) => m.toJson()).toList(),
    });

    if (sessions.length > _maxSessions) {
      sessions.removeRange(_maxSessions, sessions.length);
    }
    await _writeSessions(sessions);
  }

  // The server keeps a symptom conversation open per user, so clear it
  // whenever the user switches to another chat.
  Future<void> _resetServerChat() async {
    try {
      await ApiService().sendChatMessage("stop");
    } catch (_) {}
  }

  void _newChat() {
    setState(() {
      _sessionId = DateTime.now().millisecondsSinceEpoch.toString();
      _messages
        ..clear()
        ..add(
          ChatMessage(text: _greetingText, isUser: false, time: DateTime.now()),
        );
    });
    _resetServerChat();
  }

  void _openSession(Map<String, dynamic> s) {
    final list = (s['messages'] as List? ?? [])
        .map((e) => ChatMessage.fromJson(Map<String, dynamic>.from(e as Map)))
        .toList();
    if (list.isEmpty) return;
    setState(() {
      _sessionId = s['id'] as String;
      _messages
        ..clear()
        ..addAll(list);
    });
    _scrollToBottom();
    _resetServerChat();
  }

  String _fmt(String? iso) {
    final d = DateTime.tryParse(iso ?? '')?.toLocal();
    if (d == null) return '';
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(d.day)}/${two(d.month)}   ${two(d.hour)}:${two(d.minute)}';
  }

  // ---------------- Messages ----------------

  final List<ChatMessage> _messages = [
    ChatMessage(text: _greetingText, isUser: false, time: DateTime.now()),
  ];

  final List<String> _quickPrompts = [
    "Check my symptoms",
    "Scan a prescription",
    "Is this medicine safe for me?",
  ];

  void _comingSoon(String feature) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text("$feature — coming in a later module")),
    );
  }

  void _note(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_scrollController.hasClients) {
        _scrollController.animateTo(
          _scrollController.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  // Adds the assistant's message even if the user has left this screen,
  // so the reply still reaches the saved chat.
  void _addBotMessage(String text) {
    _messages.add(ChatMessage(text: text, isUser: false, time: DateTime.now()));
    if (mounted) setState(() {});
  }

  Future<void> _sendMessage([String? text]) async {
    final message = (text ?? _controller.text).trim();
    if (message.isEmpty) return;

    // cancel (not stop): stop() delivers a last result that would put the
    // sent words back into the text box
    if (_listening) _speech.cancel();

    setState(() {
      _messages.add(
        ChatMessage(text: message, isUser: true, time: DateTime.now()),
      );
      _controller.clear();
      _isSending = true;
      _listening = false;
    });
    _scrollToBottom();

    try {
      final response = await ApiService().sendChatMessage(
        message,
        language: _language,
      );
      final reply =
          response.data["reply"] ?? "Sorry, I didn't understand that.";
      _addBotMessage(reply);
    } catch (e) {
      _addBotMessage("Sorry, I couldn't reach the server. Please try again.");
    } finally {
      if (mounted) setState(() => _isSending = false);
      _scrollToBottom();
      _saveSession();
    }
  }

  Future<void> _callEmergency() async {
    final uri = Uri(scheme: 'tel', path: '112');
    if (await canLaunchUrl(uri)) {
      await launchUrl(uri);
    } else {
      _comingSoon("Emergency dialing");
    }
  }

  // ---------------- Voice input ----------------

  Future<String?> _pickLocale() async {
    final want = _speechLocales[_language] ?? 'en_IN';
    final locales = await _speech.locales();
    final ids = locales.map((l) => l.localeId.replaceAll('-', '_')).toList();

    final exact = ids.indexOf(want);
    if (exact >= 0) return locales[exact].localeId;

    final sameLanguage = ids.indexWhere(
      (id) => id.startsWith(want.split('_')[0]),
    );
    if (sameLanguage >= 0) return locales[sameLanguage].localeId;

    if (_language != 'en' && mounted) {
      _note(
        "This phone has no speech recognition for this language yet. Using the phone's default language.",
      );
    }
    return null;
  }

  Future<void> _toggleVoice() async {
    if (_listening) {
      await _speech.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }

    if (!_speechReady) {
      _speechReady = await _speech.initialize(
        onStatus: (status) {
          if ((status == 'done' || status == 'notListening') && mounted) {
            setState(() => _listening = false);
          }
        },
        onError: (error) {
          if (!mounted) return;
          setState(() => _listening = false);
          final msg = error.errorMsg;
          if (msg.contains('language')) {
            _note(
              "This phone can't recognise this language by voice yet. Please type, or add the language in Google speech settings.",
            );
          } else if (msg.contains('network')) {
            _note(
              "Voice input needs an internet connection. Please check it and try again.",
            );
          } else if ((msg == 'error_no_match' ||
                  msg == 'error_speech_timeout') &&
              _controller.text.isEmpty) {
            _note("I couldn't hear anything. Tap the mic and try again.");
          }
        },
      );
    }
    if (!_speechReady) {
      if (mounted) {
        _note(
          "Voice input is not available. Allow microphone access for this app and make sure Google speech recognition is turned on.",
        );
      }
      return;
    }

    final localeId = await _pickLocale();
    if (!mounted) return;
    final typedBefore = _controller.text.trim(); // keep what was already typed
    setState(() => _listening = true);

    try {
      await _speech.listen(
        localeId: localeId,
        listenFor: const Duration(seconds: 30),
        pauseFor: const Duration(seconds: 3),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          listenMode: ListenMode.dictation,
        ),
        onResult: (result) {
          if (!mounted) return;
          final words = result.recognizedWords;
          setState(() {
            _controller.text = typedBefore.isEmpty
                ? words
                : '$typedBefore $words';
            _controller.selection = TextSelection.collapsed(
              offset: _controller.text.length,
            );
            if (result.finalResult) _listening = false;
          });
        },
      );
    } catch (_) {
      // without this the mic icon could stay stuck on "listening"
      if (mounted) {
        setState(() => _listening = false);
        _note("Couldn't start voice input. Please try again.");
      }
    }
  }

  // ---------------- File upload ----------------

  Future<void> _pickImage(ImageSource source) async {
    Navigator.pop(context); // close attachment tray
    XFile? picked;
    try {
      // Shrink big phone photos: they upload and are read faster, and stay
      // under the server's 10 MB limit
      picked = await ImagePicker().pickImage(
        source: source,
        maxWidth: 1800,
        imageQuality: 85,
      );
    } catch (_) {
      if (mounted) {
        _note(
          "Couldn't open the camera or gallery. Check the app's permissions.",
        );
      }
      return;
    }
    if (picked == null || !mounted) return;
    await _uploadFile(picked.path, picked.name);
  }

  Future<void> _pickDocument() async {
    Navigator.pop(context); // close attachment tray
    final file = await FilePicker.pickFile(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'docx'],
    );
    if (file == null || file.path == null || !mounted) return;
    await _uploadFile(file.path!, file.name);
  }

  Future<void> _uploadFile(String path, String name) async {
    setState(() {
      _messages.add(
        ChatMessage(
          text: "Attached: $name",
          isUser: true,
          time: DateTime.now(),
        ),
      );
      _isSending = true;
    });
    _scrollToBottom();

    try {
      final form = FormData.fromMap({
        'file': await MultipartFile.fromFile(path, filename: name),
        'language': _language,
      });
      final response = await ApiService().dio.post(
        '/api/chatbot/upload',
        data: form,
        // Reading a photo or PDF can take a while on the server
        options: Options(
          sendTimeout: const Duration(seconds: 120),
          receiveTimeout: const Duration(seconds: 120),
        ),
      );
      final reply =
          response.data['reply'] ?? "Sorry, I couldn't read that file.";
      _addBotMessage(reply);
    } catch (e) {
      var text = "Sorry, I couldn't read that file. Please try again.";
      if (e is DioException) {
        final data = e.response?.data;
        if (data is Map && data['message'] != null) {
          text = data['message'].toString();
        }
      }
      _addBotMessage(text);
    } finally {
      if (mounted) setState(() => _isSending = false);
      _scrollToBottom();
      _saveSession();
    }
  }

  void _openAttachmentTray() {
    final c = _colors ?? AppColors.of(context);
    showModalBottomSheet(
      context: context,
      backgroundColor: c.surfaceContainer,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) {
        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                "Clinical Attachments",
                style: TextStyle(
                  color: c.onSurfaceVariant,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  _attachOption(
                    c,
                    Icons.description_outlined,
                    "PDF / Doc",
                    _pickDocument,
                  ),
                  _attachOption(
                    c,
                    Icons.image_outlined,
                    "Images",
                    () => _pickImage(ImageSource.gallery),
                  ),
                  _attachOption(
                    c,
                    Icons.photo_camera_outlined,
                    "Camera",
                    () => _pickImage(ImageSource.camera),
                  ),
                  _attachOption(c, Icons.cloud_upload_outlined, "Drive", () {
                    Navigator.pop(context);
                    _comingSoon("Google Drive upload");
                  }),
                  _attachOption(c, Icons.medication_outlined, "Rx Script", () {
                    Navigator.pop(context);
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => const PrescriptionScanScreen(),
                      ),
                    );
                  }),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _attachOption(
    AppColors c,
    IconData icon,
    String label,
    VoidCallback onTap,
  ) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: c.primary.withValues(alpha: 0.12),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: c.primary, size: 20),
          ),
          const SizedBox(height: 6),
          Text(label, style: TextStyle(color: c.onSurface, fontSize: 10)),
        ],
      ),
    );
  }

  Future<void> _openSessionsDrawer() async {
    final c = _colors ?? AppColors.of(context);
    final sessions = await _readSessions();
    if (!mounted) return;

    showModalBottomSheet(
      context: context,
      backgroundColor: c.surfaceContainer,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetContext) {
        return StatefulBuilder(
          builder: (context, setSheetState) {
            return Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          "Recent chats",
                          style: TextStyle(
                            color: c.onSurface,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () {
                          Navigator.pop(sheetContext);
                          _newChat();
                        },
                        icon: Icon(Icons.add, size: 16, color: c.primary),
                        label: Text(
                          "New chat",
                          style: TextStyle(color: c.primary, fontSize: 12),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (sessions.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 24),
                      child: Center(
                        child: Column(
                          children: [
                            Icon(
                              Icons.history,
                              color: c.onSurfaceVariant,
                              size: 36,
                            ),
                            const SizedBox(height: 12),
                            Text(
                              "No past chats yet",
                              style: TextStyle(
                                color: c.onSurface,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight: MediaQuery.of(context).size.height * 0.5,
                      ),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: sessions.length,
                        itemBuilder: (_, i) {
                          final s = sessions[i];
                          return ListTile(
                            contentPadding: EdgeInsets.zero,
                            title: Text(
                              (s['title'] ?? 'Chat') as String,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: c.onSurface,
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            subtitle: Text(
                              _fmt(s['updated'] as String?),
                              style: TextStyle(
                                color: c.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                            onTap: () {
                              Navigator.pop(sheetContext);
                              _openSession(s);
                            },
                            trailing: IconButton(
                              icon: Icon(
                                Icons.delete_outline,
                                color: c.onSurfaceVariant,
                                size: 20,
                              ),
                              onPressed: () async {
                                sessions.removeAt(i);
                                await _writeSessions(sessions);
                                setSheetState(() {});
                              },
                            ),
                          );
                        },
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    "The 10 most recent chats are kept on this phone.",
                    style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                  ),
                  const SizedBox(height: 8),
                ],
              ),
            );
          },
        );
      },
    );
  }

  @override
  void dispose() {
    _speech.cancel();
    _controller.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = AppColors.of(context);
    _colors = c;

    return Scaffold(
      backgroundColor: c.background,
      appBar: AppBar(
        backgroundColor: c.background,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.menu),
          color: c.onSurfaceVariant,
          onPressed: _openSessionsDrawer,
        ),
        title: Row(
          children: [
            Icon(Icons.circle, color: c.primary, size: 8),
            const SizedBox(width: 6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "SmartCare AI Chat",
                  style: TextStyle(
                    color: c.onSurface,
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  "Clinical AI Online",
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 10),
                ),
              ],
            ),
          ],
        ),
        actions: [
          IconButton(
            icon: Icon(Icons.call, color: c.secondary),
            onPressed: _callEmergency,
          ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // 3D Model placeholder banner
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
              child: GestureDetector(
                onTap: () => showBodyAvatarSheet(
                  context,
                  onSend: (text) =>
                      _sendMessage(text), // use your own send function
                ),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: c.surfaceContainer,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: c.primary.withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.person_outline,
                          color: c.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              " Clinical Avatar",
                              style: TextStyle(
                                color: c.onSurface,
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                              ),
                            ),
                            Text(
                              "Tap to open interactive 2D model",
                              style: TextStyle(
                                color: c.onSurfaceVariant,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Icon(Icons.chevron_right, color: c.onSurfaceVariant),
                    ],
                  ),
                ),
              ),
            ),

            // Message list
            Expanded(
              child: ListView.builder(
                controller: _scrollController,
                padding: const EdgeInsets.all(16),
                itemCount: _messages.length,
                itemBuilder: (context, index) {
                  final msg = _messages[index];
                  return _messageBubble(c, msg);
                },
              ),
            ),

            // Quick prompt chips
            SizedBox(
              height: 40,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                itemCount: _quickPrompts.length,
                separatorBuilder: (context, index) => const SizedBox(width: 8),
                itemBuilder: (context, index) {
                  final prompt = _quickPrompts[index];
                  return GestureDetector(
                    onTap: () => _sendMessage(prompt),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: c.surfaceContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        prompt,
                        style: TextStyle(color: c.onSurface, fontSize: 11),
                      ),
                    ),
                  );
                },
              ),
            ),
            const SizedBox(height: 8),

            // Input bar
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
              child: Container(
                padding: const EdgeInsets.all(6),
                decoration: BoxDecoration(
                  color: c.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    IconButton(
                      icon: Icon(Icons.add, color: c.primary),
                      onPressed: _openAttachmentTray,
                    ),
                    Expanded(
                      child: TextField(
                        controller: _controller,
                        style: TextStyle(color: c.onSurface, fontSize: 13),
                        decoration: InputDecoration(
                          hintText: _listening
                              ? "Listening..."
                              : "Ask SmartCare anything...",
                          hintStyle: TextStyle(
                            color: c.onSurfaceVariant.withValues(alpha: 0.6),
                            fontSize: 12,
                          ),
                          border: InputBorder.none,
                        ),
                        onSubmitted: (_) => _sendMessage(),
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        _listening ? Icons.mic : Icons.mic_none,
                        color: _listening ? c.secondary : c.onSurfaceVariant,
                      ),
                      onPressed: _toggleVoice,
                    ),
                    Container(
                      decoration: BoxDecoration(
                        color: c.primary,
                        shape: BoxShape.circle,
                      ),
                      child: IconButton(
                        icon: _isSending
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(
                                Icons.send,
                                color: Colors.white,
                                size: 18,
                              ),
                        onPressed: _isSending ? null : () => _sendMessage(),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                "SmartCare AI gives general health guidance, not a diagnosis. In emergencies, call 112.",
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 9),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _messageBubble(AppColors c, ChatMessage msg) {
    return Align(
      alignment: msg.isUser ? Alignment.centerRight : Alignment.centerLeft,
      child: Container(
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(12),
        constraints: BoxConstraints(
          maxWidth: MediaQuery.of(context).size.width * 0.75,
        ),
        decoration: BoxDecoration(
          color: msg.isUser
              ? c.secondary.withValues(alpha: 0.2)
              : c.surfaceContainerHigh,
          borderRadius: BorderRadius.only(
            topLeft: const Radius.circular(16),
            topRight: const Radius.circular(16),
            bottomLeft: Radius.circular(msg.isUser ? 16 : 4),
            bottomRight: Radius.circular(msg.isUser ? 4 : 16),
          ),
        ),
        child: Text(
          msg.text,
          style: TextStyle(color: c.onSurface, fontSize: 13),
        ),
      ),
    );
  }
}
