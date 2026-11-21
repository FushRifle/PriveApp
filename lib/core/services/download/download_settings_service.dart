import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

class DownloadPreferences {
  final bool wifiOnly;
  final bool saveToGallery;
  final String quality;

  const DownloadPreferences({
    required this.wifiOnly,
    required this.saveToGallery,
    required this.quality,
  });
}

class DownloadSettingsService {
  DownloadSettingsService._();

  static final DownloadSettingsService instance = DownloadSettingsService._();

  static const _wifiOnlyKey = 'downloads_wifi_only';
  static const _saveToGalleryKey = 'downloads_save_to_gallery';
  static const _qualityKey = 'downloads_quality';

  Future<DownloadPreferences> load() async {
    final prefs = await SharedPreferences.getInstance();
    return DownloadPreferences(
      wifiOnly: prefs.getBool(_wifiOnlyKey) ?? true,
      saveToGallery: prefs.getBool(_saveToGalleryKey) ?? false,
      quality: prefs.getString(_qualityKey) ?? 'Original',
    );
  }

  Future<void> save({
    required bool wifiOnly,
    required bool saveToGallery,
    required String quality,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setBool(_wifiOnlyKey, wifiOnly),
      prefs.setBool(_saveToGalleryKey, saveToGallery),
      prefs.setString(_qualityKey, quality),
    ]);
  }

  Future<int> clearDownloadedMedia() async {
    await DefaultCacheManager().emptyCache();
    final reelCache = CacheManager(
      Config(
        'reelVideoCache',
        stalePeriod: const Duration(days: 7),
        maxNrOfCacheObjects: 80,
      ),
    );
    await reelCache.emptyCache();
    await reelCache.dispose();

    if (kIsWeb) return 0;
    final tempDirectory = await getTemporaryDirectory();
    var removedFiles = 0;
    await for (final entity in tempDirectory.list(followLinks: false)) {
      if (entity is! File) continue;
      final fileName = entity.uri.pathSegments.last;
      if (!fileName.startsWith('clique_')) continue;
      try {
        await entity.delete();
        removedFiles++;
      } catch (_) {}
    }
    return removedFiles;
  }
}
