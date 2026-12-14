import 'dart:convert';
import 'package:shared_preferences/shared_preferences.dart';

import 'map_incident.dart';

class IncidentPersistence {
  static const _key = 'aware_incidents_v1'; // 👈 versionado

  /// 💾 Salva apenas incidentes válidos
  static Future<void> save(List<MapIncident> incidents) async {
    final prefs = await SharedPreferences.getInstance();

    final now = DateTime.now();

    // 🔒 regra: não persistir lixo local
    final safeIncidents = incidents.where((i) {
      // Official/news incidents are never cached: toJson only keeps the
      // community-report fields, so a cached official pin came back
      // without its city/neighbourhood/type/source and — since
      // IncidentStore matched it by id — was never replaced by the fresh
      // copy. Returning visitors saw "Relato da polícia" with no place.
      // They are re-fetched for the visible area on every load anyway.
      if (i.isOfficial) return false;

      // ignora incidentes com data inválida
      if (i.dateTime.isAfter(now.add(const Duration(minutes: 5)))) {
        return false;
      }

      // ignora incidentes que ainda não deveriam existir
      if (i.visibleAt != null && i.visibleAt!.isAfter(now)) {
        return false;
      }

      return true;
    }).toList();

    final jsonList = safeIncidents.map((i) => i.toJson()).toList();
    await prefs.setString(_key, jsonEncode(jsonList));
  }

  /// 📥 Carrega apenas dados coerentes
  static Future<List<MapIncident>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);

    if (raw == null || raw.isEmpty) return [];

    try {
      final decoded = jsonDecode(raw);

      if (decoded is! List) return [];

      final now = DateTime.now();

      return decoded
          .whereType<Map>()
          .map(
            (e) => MapIncident.fromJson(
              Map<String, dynamic>.from(e),
            ),
          )
          .where((i) {
        // 🧹 limpeza defensiva
        // Drops official pins left by older versions (see save()).
        if (i.isOfficial) return false;
        if (i.visibleAt != null && i.visibleAt!.isAfter(now)) {
          return false;
        }
        return true;
      }).toList();
    } catch (_) {
      // 🧯 nunca quebrar o app por cache corrompido
      return [];
    }
  }

  /// 🧨 utilitário (debug / reset total)
  static Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_key);
  }
}
