import 'dart:async';

import 'package:latlong2/latlong.dart';
import 'package:flutter_map/flutter_map.dart';

import 'map_incident.dart';
import 'incident_persistence.dart';
import '../backend/incident_api.dart';
import '../backend/uk_police_api.dart';
import '../backend/brazil_security_api.dart';
import '../backend/news_pins_api.dart';

class IncidentStore {
  static List<MapIncident> _incidents = [];

  static final StreamController<List<MapIncident>> _controller =
      StreamController<List<MapIncident>>.broadcast();

  /// Stream that always emits current state first
  static Stream<List<MapIncident>> get stream {
    return _controller.stream.startWith(
      List.unmodifiable(_incidents),
    );
  }

  static List<MapIncident> get incidents => List.unmodifiable(_incidents);

  /// 🚀 inicializa store (local + community)
  static Future<void> init() async {
    // 1️⃣ cache local (community only)
    _incidents = await IncidentPersistence.load();
    _emit();

    // 2️⃣ community (Supabase)
    await syncFromBackend();
  }

  /// 🔄 sincroniza incidentes visíveis do Supabase (community)
  static Future<void> syncFromBackend({bool force = false}) async {
    try {
      final remote = await IncidentApi.fetchVisibleIncidents();
      bool changed = false;

      for (final r in remote) {
        // Match by id first (an already-synced incident being refreshed),
        // then fall back to hash: a just-submitted report is shown
        // optimistically under a temporary local id (see addWithDelay)
        // before this sync ever runs, so its id never equals the real
        // Supabase row's id — matching by the shared hash instead lets
        // this replace that temporary pin in place rather than adding
        // the synced row as a second, duplicate pin.
        final index = _incidents.indexWhere((i) =>
            i.id == r.id ||
            (r.hash != null && i.hash != null && i.hash == r.hash));

        if (index == -1) {
          // novo incidente
          _incidents = [..._incidents, r];
          changed = true;
        } else {
          // 🔥 atualizar incidente existente (fix da descrição)
          _incidents[index] = r;
          changed = true;
        }
      }

      if (changed) {
        _emit();
        await IncidentPersistence.save(_incidents);
      }
    } catch (_) {
      // offline-friendly por design
    }
  }

  /// 🏛️ sincroniza incidentes oficiais para a área visível do mapa
  static final Set<String> _fetchedCells = {};

  static Future<void> syncOfficialForBounds(LatLngBounds bounds) async {
    try {
      final centerLat = (bounds.north + bounds.south) / 2;
      final centerLng = (bounds.east + bounds.west) / 2;

      final distance = const Distance();
      final radius = distance.as(
            LengthUnit.Meter,
            LatLng(bounds.north, bounds.east),
            LatLng(bounds.south, bounds.west),
          ) /
          2;

      // 🔑 chave de cache por célula (~100m)
      final key =
          '${centerLat.toStringAsFixed(3)}_${centerLng.toStringAsFixed(3)}';

      if (_fetchedCells.contains(key)) return;

      _fetchedCells.add(key);

      // evita crescimento infinito
      if (_fetchedCells.length > 50) {
        _fetchedCells.clear();
      }

      final clampedRadius = radius.clamp(500, 5000).toDouble();

      // PRF's data is sparse and highway-specific (federal road accidents,
      // not urban crime) — the UK's 500-5000m clamp above was sized for
      // dense street-level crime data and left most city-center viewports
      // with zero events within range. 15-100km fits a national dataset
      // of ~34k points instead: still tight enough to keep the map
      // meaningful, wide enough to actually reach a nearby highway.
      final brazilRadius = radius.clamp(15000, 100000).toDouble();

      // Each source is merged as soon as IT finishes. Previously all three
      // were awaited together with Future.wait, so the slowest one (UK
      // police: up to 4 sequential requests x timeout) held back Brazil and
      // news pins too — the map showed no public data at all until every
      // source had answered, and a viewport in Rio/São Paulo waited on a
      // UK API call that could never return anything for it.
      void merge(List<MapIncident> official) {
        bool changed = false;
        for (final o in official) {
          final index = _incidents.indexWhere((i) => i.id == o.id);
          if (index != -1) {
            // Refresh in place: the server copy always carries the full
            // official fields (city, neighbourhood, type, source).
            _incidents = [..._incidents]..[index] = o;
          } else {
            _incidents = [..._incidents, o];
          }
          changed = true;
        }
        if (changed) _emit();
      }

      Future<void> run(Future<List<MapIncident>> f) async {
        try {
          merge(await f);
        } catch (_) {
          // one failing source must not hide the others
        }
      }

      await Future.wait([
        // data.police.uk only covers the UK: skip the request (and its
        // timeouts) for every other viewport.
        if (_isInUk(centerLat, centerLng))
          run(UkPoliceApi.fetchForArea(
            lat: centerLat,
            lng: centerLng,
            radiusMeters: clampedRadius,
          )),
        run(BrazilSecurityApi.fetchForArea(
          lat: centerLat,
          lng: centerLng,
          radiusMeters: brazilRadius,
        )),
        // City/concelho/município-level news pins — a separate,
        // deliberately approximate source (see NewsPinsApi's own header).
        // Country-agnostic (queries nearby_news_pins for whatever the
        // viewport is over), reusing the same wide radius as the
        // official Brazil feed since both are keyed off the same
        // viewport.
        run(NewsPinsApi.fetchForArea(
          lat: centerLat,
          lng: centerLng,
          radiusMeters: brazilRadius,
        )),
      ]);
    } catch (_) {
      // silencioso por design
    }
  }

  /// Rough UK bounding box (GB + NI incl. Shetland). Only used to decide
  /// whether calling data.police.uk is worthwhile.
  static bool _isInUk(double lat, double lng) =>
      lat >= 49.8 && lat <= 60.95 && lng >= -8.7 && lng <= 1.8;


  /// ➕ adiciona incidente local (community)
  static Future<void> addWithDelay(
    MapIncident incident,
    Duration delay,
  ) async {
    final now = DateTime.now();

    final pending = MapIncident(
      id: incident.id,
      location: incident.location,
      severity: incident.severity,
      category: incident.category,
      subcategory: incident.subcategory,
      description: incident.description,
      dateTime: incident.dateTime,
      isPending: true,
      visibleAt: now.add(delay),
      hash: incident.hash,
      isOfficial: false,
    );

    _incidents = [..._incidents, pending];
    _emit();
    await IncidentPersistence.save(_incidents);

    Future.delayed(delay, () async {
      await syncFromBackend();
    });
  }

  /// 🧹 Helper para dev/testing
  static Future<void> clear() async {
    _incidents = [];
    _emit();
    await IncidentPersistence.save(_incidents);
  }

  static void _emit() {
    if (!_controller.isClosed) {
      _controller.add(List.unmodifiable(_incidents));
    }
  }

  static void dispose() {
    _controller.close();
  }
}

/// Lightweight Stream extension
extension _StartWith<T> on Stream<T> {
  Stream<T> startWith(T value) async* {
    yield value;
    yield* this;
  }
}
