import 'package:dio/dio.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_colors.dart';
import '../services/record_files.dart';

/// Medical records: upload, open, favorite, highlight and share.
/// Filters: All, Favorites, Recent and Most viewed (/api/records?view=...).
class RecordsScreen extends StatefulWidget {
  final Dio dio;

  const RecordsScreen({super.key, required this.dio});

  @override
  State<RecordsScreen> createState() => _RecordsScreenState();
}

class _RecordsScreenState extends State<RecordsScreen> {
  static const _maxBytes = 10 * 1024 * 1024; // same 10 MB limit as the server

  static const _filters = <String, String>{
    'all': 'All',
    'favorites': 'Favorites',
    'recent': 'Recent',
    'most_viewed': 'Most viewed',
  };

  String _view = 'all';
  List<Map<String, dynamic>> _records = [];
  bool _loading = true;
  bool _busy = false; // uploading or opening a file
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load({bool spinner = true}) async {
    if (spinner) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await widget.dio.get(
        '/api/records',
        queryParameters: {'view': _view},
      );
      final list = (res.data['records'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      if (!mounted) return;
      setState(() {
        _records = list;
        _loading = false;
        _error = null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load records.';
        _loading = false;
      });
    }
  }

  void _message(String text) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  String _errorText(Object e) {
    if (e is DioException) {
      final data = e.response?.data;
      if (data is Map && data['message'] is String) {
        return data['message'] as String;
      }
    }
    return 'Could not upload. Check your connection.';
  }

  void _selectView(String view) {
    if (view == _view) return;
    setState(() => _view = view);
    _load();
  }

  // ---------- upload ----------

  Future<void> _upload(AppColors c) async {
    if (_busy) return;
    PlatformFile? picked;
    try {
      picked = await FilePicker.pickFile(
        type: FileType.custom,
        allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      );
    } catch (e) {
      debugPrint('Records: file picker error: $e');
      if (mounted) _message('Could not open the file picker.');
      return;
    }
    debugPrint('Records: picked ${picked?.name}');
    if (picked == null || !mounted) return;
    final file = picked;

    try {
      final size = await file.length();
      if (!mounted) return;
      if (size != null && size > _maxBytes) {
        _message('The file is too large. The limit is 10 MB.');
        return;
      }

      final details = await _askDetails(c, file.name);
      debugPrint('Records: details $details');
      if (details == null || !mounted) return;

      setState(() => _busy = true);
      final bytes = await file.readAsBytes();
      final form = FormData.fromMap({
        'file': MultipartFile.fromBytes(bytes, filename: file.name),
        'title': details['title'],
        'record_type': details['type'],
      });
      await widget.dio.post('/api/records/upload', data: form);
      debugPrint('Records: uploaded ${file.name}');
      if (!mounted) return;
      _view = 'all';
      await _load();
      if (mounted) _message('Record uploaded.');
    } catch (e, stack) {
      debugPrint('Records: upload error: $e\n$stack');
      if (mounted) _message(_errorText(e));
    } finally {
      if (mounted && _busy) setState(() => _busy = false);
    }
  }

  // Asks for the title and type. Returns null if the user cancels.
  Future<Map<String, String>?> _askDetails(AppColors c, String fileName) {
    final dot = fileName.lastIndexOf('.');
    final titleCtrl = TextEditingController(
      text: dot > 0 ? fileName.substring(0, dot) : fileName,
    );
    String type = 'report';
    String? formError;

    return showDialog<Map<String, String>>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          backgroundColor: c.surfaceContainer,
          title: Text(
            'Upload record',
            style: TextStyle(
              color: c.onSurface,
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fileName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                ),
                TextField(
                  controller: titleCtrl,
                  autofocus: true,
                  maxLength: 150,
                  style: TextStyle(color: c.onSurface),
                  decoration: InputDecoration(
                    hintText: 'Title, for example Blood test',
                    hintStyle: TextStyle(color: c.onSurfaceVariant),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  decoration: BoxDecoration(
                    color: c.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: DropdownButton<String>(
                    value: type,
                    isExpanded: true,
                    underline: const SizedBox.shrink(),
                    dropdownColor: c.surfaceContainerHigh,
                    iconEnabledColor: c.primary,
                    style: TextStyle(color: c.onSurface, fontSize: 13),
                    items: [
                      for (final e in RecordFiles.typeLabels.entries)
                        DropdownMenuItem<String>(
                          value: e.key,
                          child: Text(e.value),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => type = v);
                    },
                  ),
                ),
                if (formError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      formError!,
                      style: const TextStyle(
                        color: Colors.redAccent,
                        fontSize: 12,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () {
                final title = titleCtrl.text.trim();
                if (title.isEmpty) {
                  setLocal(() => formError = 'Enter a title.');
                  return;
                }
                Navigator.pop(ctx, {'title': title, 'type': type});
              },
              child: const Text('Upload'),
            ),
          ],
        ),
      ),
    );
  }

  // ---------- open, share, favorite, highlight ----------

  Future<void> _open(Map<String, dynamic> record) async {
    if (_busy) return;
    setState(() => _busy = true);
    final problem = await RecordFiles.open(widget.dio, record);
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) {
      _message(problem);
      return;
    }
    _load(spinner: false); // the view count changed
  }

  Future<void> _share(Map<String, dynamic> record) async {
    if (_busy) return;
    setState(() => _busy = true);
    final problem = await RecordFiles.share(widget.dio, record);
    if (!mounted) return;
    setState(() => _busy = false);
    if (problem != null) _message(problem);
  }

  // kind is 'favorite' or 'highlight'
  Future<void> _toggle(Map<String, dynamic> record, String kind) async {
    final key = kind == 'favorite' ? 'is_favorite' : 'is_highlighted';
    final next = record[key] != true;
    try {
      await widget.dio.put(
        '/api/records/${record['id']}/$kind',
        data: {'value': next},
      );
      await _load(spinner: false);
    } catch (_) {
      if (mounted) _message('Could not save. Check your connection.');
    }
  }

  // ---------- screen ----------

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
          'Medical Records',
          style: TextStyle(color: c.onSurface, fontWeight: FontWeight.w700),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _busy ? null : () => _upload(c),
        backgroundColor: c.primary,
        foregroundColor: c.background,
        icon: const Icon(Icons.upload_file),
        label: const Text('Upload'),
      ),
      body: SafeArea(
        child: Column(
          children: [
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Row(
                children: [
                  for (final e in _filters.entries)
                    Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(e.value),
                        selected: _view == e.key,
                        onSelected: (_) => _selectView(e.key),
                      ),
                    ),
                ],
              ),
            ),
            if (_busy) const LinearProgressIndicator(minHeight: 2),
            Expanded(child: _body(c)),
          ],
        ),
      ),
    );
  }

  Widget _body(AppColors c) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_error != null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
            const SizedBox(height: 12),
            ElevatedButton(onPressed: _load, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_records.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.folder_open_outlined, color: c.primary, size: 36),
              const SizedBox(height: 12),
              Text(
                _emptyText(),
                textAlign: TextAlign.center,
                style: TextStyle(color: c.onSurfaceVariant, fontSize: 12),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(spinner: false),
      child: ListView.separated(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 88),
        itemCount: _records.length,
        separatorBuilder: (context, index) => const SizedBox(height: 8),
        itemBuilder: (_, i) => _recordTile(c, _records[i]),
      ),
    );
  }

  String _emptyText() {
    switch (_view) {
      case 'favorites':
        return 'No favorites yet. Tap the star on a record to add it here.';
      case 'recent':
        return 'Records you open will appear here.';
      case 'most_viewed':
        return 'Your most opened records will appear here.';
      default:
        return 'No records yet. Tap Upload to add your first record.';
    }
  }

  Widget _recordTile(AppColors c, Map<String, dynamic> r) {
    final favorite = r['is_favorite'] == true;
    final highlighted = r['is_highlighted'] == true;
    final views = (r['view_count'] as num?)?.toInt() ?? 0;

    final lines = <String>[
      '${RecordFiles.typeLabel(r['record_type'])}  |  ${RecordFiles.formatWhen(r['uploaded_at'])}',
    ];
    if (r['has_file'] != true) {
      lines.add('No file attached');
    } else if (views > 0) {
      lines.add(
        _view == 'recent'
            ? 'Last opened ${RecordFiles.formatWhen(r['last_viewed_at'], withTime: true)}'
            : 'Opened $views ${views == 1 ? 'time' : 'times'}',
      );
    }

    return InkWell(
      onTap: _busy ? null : () => _open(r),
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.only(left: 12, top: 6, bottom: 6),
        decoration: BoxDecoration(
          color: highlighted
              ? c.primaryContainer.withValues(alpha: 0.14)
              : c.surfaceContainer,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: highlighted ? c.primary : Colors.transparent,
            width: 1.5,
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 36,
              height: 36,
              decoration: BoxDecoration(
                color: c.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(RecordFiles.iconFor(r), color: c.secondary, size: 18),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (highlighted) ...[
                        Icon(Icons.bookmark, color: c.primary, size: 14),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Text(
                          (r['title'] ?? '').toString(),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: c.onSurface,
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  for (final line in lines)
                    Text(
                      line,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: c.onSurfaceVariant, fontSize: 11),
                    ),
                ],
              ),
            ),
            IconButton(
              tooltip: favorite ? 'Remove from favorites' : 'Add to favorites',
              icon: Icon(
                favorite ? Icons.star : Icons.star_border,
                color: favorite ? c.primary : c.onSurfaceVariant,
                size: 22,
              ),
              onPressed: () => _toggle(r, 'favorite'),
            ),
            PopupMenuButton<String>(
              icon: Icon(Icons.more_vert, color: c.onSurfaceVariant, size: 20),
              onSelected: (v) {
                if (v == 'highlight') _toggle(r, 'highlight');
                if (v == 'share') _share(r);
              },
              itemBuilder: (_) => [
                PopupMenuItem(
                  value: 'highlight',
                  child: Text(highlighted ? 'Remove highlight' : 'Highlight'),
                ),
                const PopupMenuItem(value: 'share', child: Text('Share')),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
