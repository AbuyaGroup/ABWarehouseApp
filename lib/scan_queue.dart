import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Antrian hasil scan yang belum di-upload, disimpan permanen di HP.
///
/// Satu antrian per (username, sesi opname), jadi aman kalau app ketutup,
/// HP mati, atau user logout -- data baru dihapus setelah upload berhasil.
/// Isinya map "barcode|sectorId" -> item (sama persis dengan
/// `scannedItems` di Scanner).
class ScanQueue {
  static const _prefix = 'scan_queue';

  static String _key(String username, String sessionId) =>
      '$_prefix|$username|$sessionId';

  static Future<Map<String, Map<String, dynamic>>> load(
    String username,
    String sessionId,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_key(username, sessionId));
      if (raw == null) return {};
      final data = jsonDecode(raw) as Map<String, dynamic>;
      return data.map((k, v) {
        final item = Map<String, dynamic>.from(v as Map);
        item['product'] = Map<String, dynamic>.from(item['product'] as Map);
        item['sectorOptions'] = [
          for (final o in item['sectorOptions'] as List)
            Map<String, dynamic>.from(o as Map),
        ];
        return MapEntry(k, item);
      });
    } catch (e) {
      debugPrint('Gagal baca antrian scan: $e');
      return {};
    }
  }

  static Future<void> save(
    String username,
    String sessionId,
    Map<String, Map<String, dynamic>> items,
  ) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final key = _key(username, sessionId);
      if (items.isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, jsonEncode(items));
      }
    } catch (e) {
      debugPrint('Gagal simpan antrian scan: $e');
    }
  }

  /// Jumlah item belum di-upload milik user ini, per session id.
  static Future<Map<String, int>> pendingBySession(String username) async {
    final out = <String, int>{};
    try {
      final prefs = await SharedPreferences.getInstance();
      final head = '$_prefix|$username|';
      for (final key in prefs.getKeys()) {
        if (!key.startsWith(head)) continue;
        final raw = prefs.getString(key);
        if (raw == null) continue;
        final n = (jsonDecode(raw) as Map).length;
        if (n > 0) out[key.substring(head.length)] = n;
      }
    } catch (e) {
      debugPrint('Gagal hitung antrian scan: $e');
    }
    return out;
  }

  static Future<int> pendingTotal(String username) async =>
      (await pendingBySession(username)).values.fold<int>(0, (a, b) => a + b);
}
