import 'package:latlong2/latlong.dart';

enum IncidentSeverity {
  low,
  medium,
  high,
}

class MapIncident {
  final String id;
  final LatLng location;
  final IncidentSeverity severity;
  final String category;
  final String subcategory;
  final String description;
  final DateTime dateTime;

  final bool isPending;
  final DateTime? visibleAt;

  // 🔐 anti-abuso
  final String? hash;

  // 🆕 origem do dado
  final bool isOfficial;
  final String? source;

  /// An official event's raw coarse category — the security_event_category
  /// enum value (e.g. "PROPERTY", "VIOLENCE"), not a display string.
  /// Deliberately kept raw rather than pre-resolving a label here the way
  /// an earlier version did: that label got baked in at fetch time (the
  /// only point a BuildContext/locale was available), so it silently kept
  /// showing whatever language was active when the incident was first
  /// loaded even after the user switched languages — nothing re-fetches
  /// on a locale change. Resolving the label at render time instead
  /// (IncidentBottomSheet, which has a fresh `loc` on every rebuild) is
  /// what ReportLabels.category already does for community reports; this
  /// keeps official events on the same footing. Null for community
  /// reports, which use ReportLabels.category directly instead.
  final String? officialEventCategory;

  /// City/state for an official event's description sentence, rebuilt at
  /// render time (IncidentBottomSheet) the same way and for the same
  /// reason as officialEventCategory above — the sentence itself
  /// ("{category} in {city}, {state}." / "... em ...") is locale-
  /// dependent even though the category/city/state values it's built
  /// from aren't. Null for community reports, which use their own
  /// free-text `description` directly instead.
  final String? officialCity;
  final String? officialState;

  /// Brazilian official-statistics events only (BrazilSecurityApi): the raw
  /// event_type ("robbery") and neighbourhood ("UMARIZAL"), so
  /// IncidentBottomSheet can build a readable headline and place line via
  /// OfficialIncidentText. Null for every other source, which keeps the
  /// older "{type} in {city}, {state}." sentence.
  final String? officialEventType;
  final String? officialNeighborhood;

  /// True when `location` is a city-level approximation (a municipality's
  /// polygon centroid, from a news article that only named a city/state —
  /// see NewsPinsApi) rather than a real reported point. Kept
  /// separate from isOfficial: an approximate pin still shares the
  /// official-style category/city/state rendering (it has a real
  /// classified event_category and no user-authored description, same
  /// shape as a government-statistics pin), but must never be drawn or
  /// described as if the exact spot were known. false for every existing
  /// pin source (official statistics, community reports).
  final bool isApproximate;

  /// Link to the source article — only ever set for news-derived pins
  /// (NewsPinsApi), so IncidentBottomSheet can offer "read the
  /// article" instead of pretending to have more detail than a headline.
  final String? articleUrl;

  MapIncident({
    required this.id,
    required this.location,
    required this.severity,
    required this.category,
    required this.subcategory,
    required this.description,
    required this.dateTime,
    this.isPending = false,
    this.visibleAt,
    this.hash,
    this.isOfficial = false, // ✅ default seguro
    this.source,
    this.officialEventCategory,
    this.officialCity,
    this.officialState,
    this.officialEventType,
    this.officialNeighborhood,
    this.isApproximate = false,
    this.articleUrl,
  });

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'lat': location.latitude,
      'lng': location.longitude,
      'severity': severity.name,
      'category': category,
      'subcategory': subcategory,
      'description': description,
      'date_time': dateTime.toIso8601String(),
      'is_pending': isPending,
      'visible_at': visibleAt?.toIso8601String(),
      'hash': hash,
      'is_official': isOfficial, // ✅ único campo de origem
    };
  }

  factory MapIncident.fromJson(Map<String, dynamic> json) {
    // 🔄 compatibilidade com versões antigas
    final legacySource = json['source'] as String?;

    return MapIncident(
      id: json['id'] as String,
      location: LatLng(
        (json['lat'] as num).toDouble(),
        (json['lng'] as num).toDouble(),
      ),
      severity: IncidentSeverity.values.firstWhere(
        (e) => e.name == json['severity'],
        orElse: () => IncidentSeverity.low,
      ),
      category: json['category'] as String,
      subcategory: json['subcategory'] as String,
      description: stripTypeTag(json['description'] as String),
      dateTime: DateTime.parse(json['date_time']),
      isPending: json['is_pending'] == true,
      visibleAt: json['visible_at'] != null
          ? DateTime.parse(json['visible_at'])
          : null,
      hash: json['hash'] as String?,
      isOfficial: json['is_official'] == true ||
          legacySource == 'official', // ✅ fallback seguro
    );
  }

  /// Some reports arrive with the reporting pipeline's internal type tag
  /// in front ("[Commercial building fire] Incêndio atinge ..."), which
  /// isn't meant for people to read. A leading "[...]" is dropped.
  static String stripTypeTag(String description) =>
      description.replaceFirst(_typeTag, '');

  static final RegExp _typeTag = RegExp(r'^\s*\[[^\]\n]{1,80}\]\s*');

  factory MapIncident.fromSupabase(Map<String, dynamic> row) {
    print('SUPABASE ROW: $row');

    return MapIncident(
      id: row['id'].toString(),
      location: LatLng(
        (row['lat'] as num).toDouble(),
        (row['lng'] as num).toDouble(),
      ),
      severity: IncidentSeverity.values.firstWhere(
        (e) => e.name == row['severity'],
        orElse: () => IncidentSeverity.low,
      ),
      category: row['category'],
      subcategory: row['subcategory'],
      description: stripTypeTag(row['description'] ?? ''),
      dateTime: DateTime.parse(row['created_at']),
      visibleAt:
          row['visible_at'] != null ? DateTime.parse(row['visible_at']) : null,
      hash: row['hash_fingerprint'],
      source: row['source'] as String?,
      isOfficial: row['is_official'] == true, // ✅ Supabase manda a verdade
    );
  }
}
