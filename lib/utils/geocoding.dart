import 'dart:convert';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

/// Nominatim's usage policy requires a User-Agent identifying the app —
/// requests without one are blocked/rate-limited, which is exactly why
/// reverseGeocode() and geocodeAddress() below were silently returning
/// null (the location pill showing "Location Unavailable" even with a
/// perfectly good GPS fix). Same fix as the map preview card's tile
/// requests, same identifier.
const Map<String, String> _nominatimHeaders = {
  'Accept': 'application/json',
  'User-Agent': 'io.beeaware.app (BeeAware iOS/Android app)',
};

/// URL for the `geocode` Edge Function (supabase/functions/geocode) —
/// shared by fetchAddressSuggestions below and HomeScreen's own
/// _fetchSuggestions, so both send the same location bias.
Uri geocodeSuggestionsUri(String query, {LatLng? near, int limit = 5}) {
  return Uri.https(
    'brjzkdtkmewbodpqjhkj.supabase.co',
    '/functions/v1/geocode',
    {
      'q': query,
      'limit': '$limit',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    },
  );
}

// ---------------------------------------------------------------------------
// Photon, called straight from the app.
//
// Found 2026-12-14: photon.komoot.io refuses TCP connections from
// Supabase's egress IPs ("Connection refused"), so the `geocode` Edge
// Function returned 502 on every call — no address suggestions, no route
// destination, no "Bairro, Cidade" on Início. Photon answers browsers and
// phones fine (CORS `*`), so the app now asks Photon itself, with the same
// formatting the function used, and keeps the function only as a fallback
// for when Photon starts answering Supabase again.
// ---------------------------------------------------------------------------

const _photonHost = 'photon.komoot.io';
const _photonTimeout = Duration(seconds: 6);

/// Browsers refuse to let a page set User-Agent (and log an error when it
/// tries), so the header only goes out from the iOS/Android builds.
Map<String, String> get _photonHeaders => kIsWeb
    ? const {'Accept': 'application/json'}
    : const {
        'Accept': 'application/json',
        'User-Agent': 'io.beeaware.app (BeeAware iOS/Android app)',
      };

String? _nonEmpty(dynamic v) =>
    v is String && v.trim().isNotEmpty ? v : null;

/// "Primary, rest, of, address": callers split on the first comma into
/// title/subtitle, so the most specific part comes first. Mirrors
/// displayName() in supabase/functions/geocode/index.ts.
String _photonDisplayName(Map<String, dynamic> p) {
  final street = _nonEmpty(p['street']);
  final house = _nonEmpty(p['housenumber']);
  final parts = <String?>[
    _nonEmpty(p['name']),
    street == null ? null : (house == null ? street : '$street, $house'),
    _nonEmpty(p['district']) ?? _nonEmpty(p['locality']),
    _nonEmpty(p['city']) ?? _nonEmpty(p['county']),
    _nonEmpty(p['state']),
    _nonEmpty(p['postcode']),
    _nonEmpty(p['country']),
  ].whereType<String>().toList();
  final unique = <String>[];
  for (final s in parts) {
    if (!unique.contains(s)) unique.add(s);
  }
  return unique.join(', ');
}

/// "Bairro, Cidade", or "Cidade, Estado" when there's no neighbourhood.
/// Mirrors shortLabel() in the Edge Function.
String? _photonShortLabel(Map<String, dynamic> p) {
  final area = _nonEmpty(p['district']) ?? _nonEmpty(p['locality']);
  final city = _nonEmpty(p['city']) ?? _nonEmpty(p['county']);
  final parts = (area != null ? [area, city] : [city, _nonEmpty(p['state'])])
      .whereType<String>()
      .toList();
  final unique = <String>[];
  for (final s in parts) {
    if (!unique.contains(s)) unique.add(s);
  }
  return unique.isEmpty ? null : unique.join(', ');
}

/// Photon forward search in the Nominatim shape every caller already
/// reads: [{display_name, lat, lon}]. Null when Photon itself failed (so
/// the caller can fall back); an empty list means "no matches".
Future<List<Map<String, dynamic>>?> _photonSearch(
  String query, {
  LatLng? near,
  int limit = 5,
}) async {
  try {
    final response = await http
        .get(
          Uri.https(_photonHost, '/api/', {
            'q': query,
            'limit': '$limit',
            if (near != null) 'lat': '${near.latitude}',
            if (near != null) 'lon': '${near.longitude}',
          }),
          headers: _photonHeaders,
        )
        .timeout(_photonTimeout);
    if (response.statusCode != 200) return null;

    final decoded = json.decode(utf8.decode(response.bodyBytes));
    final features = decoded is Map ? decoded['features'] : null;
    if (features is! List) return null;

    final seen = <String>{};
    final results = <Map<String, dynamic>>[];
    for (final f in features) {
      if (f is! Map) continue;
      final coords = (f['geometry'] is Map) ? f['geometry']['coordinates'] : null;
      final props = f['properties'];
      if (coords is! List || coords.length < 2 || props is! Map) continue;
      final name = _photonDisplayName(Map<String, dynamic>.from(props));
      if (name.isEmpty || !seen.add(name)) continue;
      results.add({
        'display_name': name,
        'lat': '${coords[1]}',
        'lon': '${coords[0]}',
      });
    }
    return results;
  } catch (_) {
    return null;
  }
}

/// Address search for every search box: Photon from the app first, the
/// `geocode` Edge Function if Photon can't be reached. Results are
/// Nominatim-shaped maps: {display_name, lat, lon}.
Future<List<Map<String, dynamic>>> searchPlaces(
  String query, {
  LatLng? near,
  int limit = 5,
}) async {
  final direct = await _photonSearch(query, near: near, limit: limit);
  if (direct != null) return direct;

  try {
    final response = await http.get(
      geocodeSuggestionsUri(query, near: near, limit: limit),
    );
    if (response.statusCode != 200) return [];
    final decoded = json.decode(response.body);
    if (decoded is! List) return [];
    return decoded.whereType<Map<String, dynamic>>().toList();
  } catch (_) {
    return [];
  }
}

/// The single best match for [query] as a point, or null.
Future<LatLng?> geocodeFirst(String query, {LatLng? near}) async {
  final results = await searchPlaces(query, near: near, limit: 1);
  if (results.isEmpty) return null;
  final lat = double.tryParse('${results.first['lat']}');
  final lon = double.tryParse('${results.first['lon']}');
  return (lat != null && lon != null) ? LatLng(lat, lon) : null;
}

/// One live-suggestions result — display text plus its already-known
/// coordinate, so selecting a suggestion never needs a second geocoding
/// round-trip (unlike HomeScreen's own suggestion list, which re-runs
/// _geocodeAddress on tap; not changed here, out of scope).
class AddressSuggestion {
  final String primary;
  final String secondary;
  final LatLng point;

  AddressSuggestion({
    required this.primary,
    required this.secondary,
    required this.point,
  });

  /// What a field should actually be filled with on selection — `primary`
  /// alone is only the text before the first comma (e.g. a bare house
  /// number like "96"), which reads as a broken/incomplete address once
  /// it's the only thing left in the field.
  String get full => secondary.isEmpty ? primary : '$primary, $secondary';
}

/// Same `geocode` Edge Function HomeScreen's own search box already uses
/// for its live-as-you-type dropdown (see _fetchSuggestions there) —
/// reused here rather than re-implemented, and already unrestricted by
/// country (unlike geocodeAddress above), so it works for Brazil out of
/// the box.
///
/// [near] biases results toward that point (the function forwards it to
/// Photon) — without it a short query like "Copacaba" also returns
/// Colombian and Bolivian places ahead of the one in Rio.
Future<List<AddressSuggestion>> fetchAddressSuggestions(
  String query, {
  LatLng? near,
}) async {
  if (query.trim().length < 3) return [];

  try {
    final decoded = await searchPlaces(query, near: near);

    return decoded.map((item) {
      final display = (item['display_name'] as String? ?? '');
      final parts = display.split(',');
      final primary = parts.first.trim();
      final secondary =
          parts.length > 1 ? parts.sublist(1).join(',').trim() : '';
      final lat = double.tryParse('${item['lat']}');
      final lon = double.tryParse('${item['lon']}');
      return (lat != null && lon != null)
          ? AddressSuggestion(
              primary: primary.isEmpty ? display : primary,
              secondary: secondary,
              point: LatLng(lat, lon),
            )
          : null;
    }).whereType<AddressSuggestion>().toList();
  } catch (_) {
    return [];
  }
}

/// Nominatim address search, scoped to BeeAware's two current markets
/// (UK, Brazil) rather than unrestricted — an unrestricted query can
/// return an ambiguous top match from anywhere in the world for a common
/// place name. HomeScreen has its own separate, UK-only _geocodeAddress
/// for the main search box (unchanged, out of scope here) — this is a
/// second, Brazil-aware geocoder for Route Awareness, not a replacement
/// for it.
/// Where a point is, as [reverseGeocode] resolves it. [label] is what the
/// Início location card shows; [state] is kept separate because the news
/// section needs the state on its own (see NewsApi.fetchNearby), and the
/// label no longer always ends in it.
class PlaceName {
  final String label;
  final String? state;

  const PlaceName({required this.label, this.state});
}

/// Reverse geocode a point for the Início location card — "Bairro,
/// Cidade" (e.g. "Bela Vista, São Paulo") from the `geocode` Edge
/// Function's reverse mode (Photon). Calling Nominatim straight from the
/// app got 429-rate-limited, leaving the card on "Localização
/// indisponível" even with a good GPS fix; Nominatim stays only as a
/// fallback for while the function update isn't deployed.
Future<PlaceName?> reverseGeocode(LatLng point) async {
  // Photon straight from the app first (see the note above _photonHost).
  try {
    final response = await http
        .get(
          Uri.https(_photonHost, '/reverse', {
            'lat': '${point.latitude}',
            'lon': '${point.longitude}',
            'limit': '1',
          }),
          headers: _photonHeaders,
        )
        .timeout(_photonTimeout);
    if (response.statusCode == 200) {
      final decoded = json.decode(utf8.decode(response.bodyBytes));
      final features = decoded is Map ? decoded['features'] : null;
      if (features is List && features.isNotEmpty) {
        final props = features.first is Map ? features.first['properties'] : null;
        if (props is Map) {
          final p = Map<String, dynamic>.from(props);
          final label = _photonShortLabel(p);
          if (label != null) {
            return PlaceName(label: label, state: _nonEmpty(p['state']));
          }
        }
      }
    }
  } catch (_) {
    // Falls through to the Edge Function, then Nominatim.
  }

  try {
    final response = await http.get(Uri.https(
      'brjzkdtkmewbodpqjhkj.supabase.co',
      '/functions/v1/geocode',
      {'lat': '${point.latitude}', 'lon': '${point.longitude}'},
    ));
    if (response.statusCode == 200) {
      final decoded = json.decode(response.body);
      if (decoded is Map<String, dynamic>) {
        final label = decoded['label'];
        final state = decoded['state'];
        if (label is String && label.isNotEmpty) {
          return PlaceName(label: label, state: state is String ? state : null);
        }
      }
    }
  } catch (_) {
    // Falls through to Nominatim below.
  }
  return _nominatimReverseGeocode(point);
}

/// "City, State" from Nominatim, scoped to UK/Brazil like [geocodeAddress]
/// above; falls back through city/town/village since Nominatim doesn't
/// always populate `city`.
Future<PlaceName?> _nominatimReverseGeocode(LatLng point) async {
  try {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/reverse'
      '?lat=${point.latitude}&lon=${point.longitude}&format=json&countrycodes=gb,br',
    );

    final response = await http.get(url, headers: _nominatimHeaders);

    if (response.statusCode != 200) return null;

    final decoded = json.decode(response.body);
    if (decoded is! Map<String, dynamic>) return null;

    final address = decoded['address'];
    if (address is! Map<String, dynamic>) return null;

    final city = address['city'] ?? address['town'] ?? address['village'];
    final state = address['state'];

    if (city == null && state == null) return null;
    return PlaceName(
      label: city != null && state != null ? '$city, $state' : '${city ?? state}',
      state: state is String ? state : null,
    );
  } catch (_) {
    return null;
  }
}

Future<LatLng?> geocodeAddress(String query, {LatLng? near}) async {
  final viaPhoton = await geocodeFirst(query, near: near);
  if (viaPhoton != null) return viaPhoton;

  try {
    final url = Uri.parse(
      'https://nominatim.openstreetmap.org/search'
      '?q=${Uri.encodeComponent(query)}&format=json&limit=1&countrycodes=gb,br',
    );

    final response = await http.get(url, headers: _nominatimHeaders);

    if (response.statusCode != 200) return null;

    final decoded = json.decode(response.body);
    if (decoded is! List || decoded.isEmpty) return null;

    final lat = double.tryParse(decoded[0]['lat'] as String? ?? '');
    final lon = double.tryParse(decoded[0]['lon'] as String? ?? '');
    if (lat == null || lon == null) return null;

    return LatLng(lat, lon);
  } catch (_) {
    return null;
  }
}
