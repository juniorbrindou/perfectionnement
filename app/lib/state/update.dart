import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';

/// Mises à jour hors Google Play, comme la version Godot (scripts/ui/update_notice.gd) : au lancement,
/// on demande à GitHub la dernière version publiée dans le dépôt des releases.
class AppUpdate {
  static const repo = 'juniorbrindou/perfectionnement-releases';
  static const api = 'https://api.github.com/repos/$repo/releases/latest';

  final String version;
  final String current;
  final String notes;
  final String url;

  const AppUpdate(this.version, this.current, this.notes, this.url);

  /// Une seule vérification par lancement.
  static bool checked = false;

  /// La version plus récente disponible, ou null (à jour, hors ligne ou erreur).
  static Future<AppUpdate?> check() async {
    if (checked) return null;
    checked = true;
    try {
      final current = (await PackageInfo.fromPlatform()).version;
      final r = await Dio(BaseOptions(
        connectTimeout: const Duration(seconds: 10),
        receiveTimeout: const Duration(seconds: 10),
        headers: {'User-Agent': 'Perfectionnement', 'Accept': 'application/vnd.github+json'},
        responseType: ResponseType.plain,
      )).get<String>(api);
      final data = jsonDecode(r.data ?? '');
      if (data is! Map) return null;
      final latest = '${data['tag_name'] ?? ''}'.replaceFirst(RegExp('^v'), '');
      if (!isNewer(latest, current)) return null;
      var url = '${data['html_url'] ?? ''}';
      for (final a in (data['assets'] as List? ?? const [])) {
        if (a is Map && '${a['name']}'.endsWith('.apk')) url = '${a['browser_download_url']}';
      }
      return AppUpdate(latest, current, '${data['body'] ?? ''}', url);
    } catch (e) {
      debugPrint('Mise à jour : $e');
      return null;
    }
  }

  /// « 0.6.10 » est plus récent que « 0.6.9 » : on compare nombre par nombre.
  static bool isNewer(String candidate, String current) {
    final a = candidate.split('.'), b = current.split('.');
    for (var i = 0; i < (a.length > b.length ? a.length : b.length); i++) {
      final x = i < a.length ? int.tryParse(a[i]) ?? 0 : 0;
      final y = i < b.length ? int.tryParse(b[i]) ?? 0 : 0;
      if (x != y) return x > y;
    }
    return false;
  }
}
