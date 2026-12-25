import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

/// Helpers shared by the Records screen and the home screen:
/// opening a record file, sharing it, and showing its type and date.
class RecordFiles {
  static const typeLabels = <String, String>{
    'report': 'Report',
    'prescription': 'Prescription',
    'lab': 'Lab result',
    'scan': 'Scan',
    'other': 'Other',
  };

  static String typeLabel(dynamic type) {
    final key = (type ?? 'report').toString();
    return typeLabels[key] ?? key;
  }

  static IconData iconFor(Map<String, dynamic> record) {
    if (record['has_file'] != true) return Icons.description_outlined;
    final mime = (record['mime_type'] ?? '').toString();
    if (mime.startsWith('image/')) return Icons.image_outlined;
    return Icons.picture_as_pdf_outlined;
  }

  /// "5 Nov 2026" or, with withTime, "5 Nov 2026, 4:15 PM" in the phone's time zone.
  /// The server sends UTC times without a "Z", so one is added before reading.
  static String formatWhen(dynamic iso, {bool withTime = false}) {
    if (iso == null || iso.toString().isEmpty) return '';
    try {
      final text = iso.toString();
      final d = DateTime.parse(text.endsWith('Z') ? text : '${text}Z')
          .toLocal();
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      final date = '${d.day} ${months[d.month - 1]} ${d.year}';
      if (!withTime) return date;
      final hour = d.hour % 12 == 0 ? 12 : d.hour % 12;
      final minute = d.minute.toString().padLeft(2, '0');
      final ampm = d.hour >= 12 ? 'PM' : 'AM';
      return '$date, $hour:$minute $ampm';
    } catch (_) {
      return '';
    }
  }

  // Saves the record file in the phone's temporary folder and returns its path.
  // count: false tells the server not to count this download as a view.
  static Future<String> _download(
    Dio dio,
    Map<String, dynamic> record, {
    required bool count,
  }) async {
    final dir = await getTemporaryDirectory();
    final original = (record['filename'] ?? 'record_${record['id']}')
        .toString();
    final safeName = original.replaceAll(RegExp(r'[\\/:*?"<>|]'), '_');
    final path = '${dir.path}/${record['id']}_$safeName';
    await dio.download(
      '/api/records/${record['id']}/file${count ? '' : '?count=0'}',
      path,
    );
    return path;
  }

  /// Opens the record file in an app on the phone. Counts as one view.
  /// Returns an error message, or null when it worked.
  static Future<String?> open(Dio dio, Map<String, dynamic> record) async {
    if (record['has_file'] != true) {
      return 'This record has no file attached.';
    }
    try {
      final path = await _download(dio, record, count: true);
      final result = await OpenFilex.open(path);
      if (result.type != ResultType.done) {
        return 'Could not open the file. Install a PDF viewer app if you do not have one.';
      }
      return null;
    } catch (_) {
      return 'Could not open the file. Check your connection.';
    }
  }

  /// Shares the record file through the phone's share sheet.
  /// Returns an error message, or null when it worked.
  static Future<String?> share(Dio dio, Map<String, dynamic> record) async {
    if (record['has_file'] != true) {
      return 'This record has no file attached.';
    }
    try {
      final path = await _download(dio, record, count: false);
      await SharePlus.instance.share(
        ShareParams(
          text: record['title']?.toString(),
          files: [XFile(path, mimeType: record['mime_type'] as String?)],
        ),
      );
      return null;
    } catch (_) {
      return 'Could not share the file. Check your connection.';
    }
  }
}
