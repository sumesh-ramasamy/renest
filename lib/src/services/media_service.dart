import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:in_app_review/in_app_review.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Saves designs to the device photo library ("it won't get lost"),
/// and owns the review prompt: we ask ONLY at the happy moment of a
/// saved design: never as an app-open gate like the competition.
class MediaService {
  static const _savesKey = 'design_saves_count';
  static const _reviewAskedKey = 'review_asked';
  static const autoSaveKey = 'auto_save_designs';

  /// Auto-save to Photos is ON by default: a design you made should
  /// never be lost. Toggleable in Settings.
  static Future<bool> autoSaveEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(autoSaveKey) ?? true;
  }

  static Future<void> setAutoSave(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(autoSaveKey, enabled);
  }

  Future<void> saveToPhotos(String pathOrUrl) async {
    if (pathOrUrl.startsWith('http')) {
      final response = await http.get(Uri.parse(pathOrUrl));
      if (response.statusCode != 200) {
        throw Exception('Download failed (${response.statusCode})');
      }
      await Gal.putImageBytes(response.bodyBytes, album: 'Renest');
    } else {
      await Gal.putImage(pathOrUrl, album: 'Renest');
    }
  }

  /// Ask for a store review after the 2nd saved design, once ever.
  /// A user who saved twice likes their results.
  Future<void> maybeRequestReview() async {
    final prefs = await SharedPreferences.getInstance();
    final saves = (prefs.getInt(_savesKey) ?? 0) + 1;
    await prefs.setInt(_savesKey, saves);
    if (saves >= 2 && !(prefs.getBool(_reviewAskedKey) ?? false)) {
      await prefs.setBool(_reviewAskedKey, true);
      final review = InAppReview.instance;
      if (await review.isAvailable()) {
        await review.requestReview();
      }
    }
  }

  /// Shares need a local file; downloads URL content to a temp path.
  Future<String> localCopy(String pathOrUrl) async {
    if (!pathOrUrl.startsWith('http')) return pathOrUrl;
    final response = await http.get(Uri.parse(pathOrUrl));
    final file = File(
      '${Directory.systemTemp.path}/renest-${DateTime.now().millisecondsSinceEpoch}.png',
    );
    await file.writeAsBytes(response.bodyBytes);
    return file.path;
  }
}

final mediaServiceProvider = Provider<MediaService>((ref) => MediaService());
