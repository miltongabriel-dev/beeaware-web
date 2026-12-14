import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:phosphoricons_flutter/phosphoricons_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../backend/news_api.dart';
import '../config/emergency_numbers.dart';
import '../l10n/app_localizations.dart';
import '../map/incident_store.dart';
import '../map/map_incident.dart';
import '../report/report_category_screen.dart';
import '../report/report_icons.dart';
import '../report/report_labels.dart';
import '../theme/app_card.dart';
import '../theme/beeaware_theme.dart';
import '../theme/emergency_sos.dart';
import '../utils/geocoding.dart';
import '../utils/official_incident_text.dart';
import '../utils/preferred_country_code.dart';
import '../utils/relative_time.dart';
import 'widgets/incident_bottom_sheet.dart';
import 'widgets/install_app_banner.dart';
import '../config/app_brand.dart';
import '../config/app_config.dart';
import 'desktop_map_chrome.dart';

/// The "Início" tab: greeting, current location, a full-width "Reportar"
/// CTA, a short line on where the data comes from, and a "Atividade
/// recente" feed of the nearest incidents. Unlike the Mapa tab, this
/// screen never triggers its own incident fetch — it only reads whatever
/// IncidentStore already holds (Mapa's own periodic sync keeps that fresh
/// regardless of which tab is active, since both stay mounted via the
/// IndexedStack in RootScreen).
class HomeDashboardScreen extends StatefulWidget {
  final VoidCallback onOpenProfile;
  final void Function(LatLng? point) onOpenMap;
  final VoidCallback onOpenRoute;

  /// Desktop layout only (see RootScreen): builds the live map that fills
  /// the window, given the panels this screen provides to float over it
  /// (DesktopMapChrome). null = the mobile Início tab.
  final Widget Function(DesktopMapChrome chrome)? desktopMapBuilder;

  const HomeDashboardScreen({
    super.key,
    required this.onOpenProfile,
    required this.onOpenMap,
    required this.onOpenRoute,
    this.desktopMapBuilder,
  });

  @override
  State<HomeDashboardScreen> createState() => _HomeDashboardScreenState();
}

class _HomeDashboardScreenState extends State<HomeDashboardScreen> {
  static const Distance _distanceCalc = Distance();
  static const int _maxItems = 6;

  // Matches the ~2-month "recent" window already used elsewhere in the
  // app (BrazilSecurityApi, IncidentApi.fetchVisibleIncidents) — needed
  // here specifically because IncidentStore's own list has no age cap of
  // its own: UkPoliceApi.fetchForArea deliberately widens its own fetch
  // window to 4 months (2 of them a deliberate lag buffer, since the UK
  // Police API publishes with a real reporting delay) to keep the MAP's
  // pin density reasonable, and IncidentStore never prunes by age
  // afterward. Without this filter, a section literally titled "Atividade
  // recente" could — and did, confirmed live for a UK location — surface
  // an item close to 120 days old just because it happened to be the
  // nearest one geographically.
  static const int _maxAgeDays = 60;

  // "Nearest first, no cap" used to mean the section could surface
  // whatever incident was closest in the ENTIRE globally-accumulated
  // list (IncidentStore holds every community report worldwide —
  // IncidentApi.fetchVisibleIncidents() has no location filter at all —
  // plus every official region ever synced from any map viewport,
  // cached indefinitely via IncidentPersistence). Confirmed live: a
  // visitor outside Brazil with few/no real nearby reports was shown
  // Brazilian incidents thousands of km away just because nothing
  // closer existed. 75km keeps this a genuinely LOCAL feed — wide
  // enough to cover a metro area/UK police force area, nowhere near
  // wide enough to cross into another country/state — and an empty
  // list (recentActivityEmpty) is the correct result when nothing real
  // is that close, not a fallback to the nearest thing on Earth.
  static const double _maxDistanceMeters = 75000;

  LatLng? _userLocation;
  String? _locationLabel;
  // State of the point the news section is showing, resolved by
  // _loadNews — not parsed out of _locationLabel, which is "Bairro,
  // Cidade" (or a picked address) and doesn't end in the state.
  String? _locationState;
  bool _locationLoading = true;

  List<MapIncident> _incidents = List.unmodifiable(const []);
  StreamSubscription<List<MapIncident>>? _subscription;

  List<NewsItem> _news = const [];
  bool _newsLoaded = false;

  // Desktop: links the activity list to the map (see DesktopMapChrome).
  final ValueNotifier<MapIncident?> _hoveredIncident = ValueNotifier(null);
  final ValueNotifier<MapIncident?> _focusedIncident = ValueNotifier(null);

  @override
  void initState() {
    super.initState();
    _subscription = IncidentStore.stream.listen((data) {
      if (!mounted) return;
      setState(() => _incidents = data);
    });
    _loadLocation();
  }

  @override
  void dispose() {
    _subscription?.cancel();
    _hoveredIncident.dispose();
    _focusedIncident.dispose();
    super.dispose();
  }

  Future<void> _loadLocation() async {
    try {
      LocationPermission permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }

      if (permission == LocationPermission.whileInUse ||
          permission == LocationPermission.always) {
        // A cold GPS fix on a real device can take well over 5s, and this
        // screen's card/feed depend on _userLocation ever being set at
        // all — a timeout here used to fall straight into the silent
        // catch below with nothing shown as a result (map preview card,
        // "Atividade Recente" distances, etc. all stayed blank/unsorted
        // indefinitely). getLastKnownPosition() is near-instant (cached
        // by the OS, no new fix needed) and gives the UI something to
        // show immediately; getCurrentPosition() then still runs for a
        // fresh, more accurate point, with a more realistic timeout.
        // Not supported on web — it throws there, which used to skip the
        // getCurrentPosition() below too and leave Início stuck on
        // "Localização indisponível" (and the SOS pill on the UK 999).
        final lastKnown =
            kIsWeb ? null : await Geolocator.getLastKnownPosition();
        if (lastKnown != null && mounted) {
          final cachedPoint = LatLng(lastKnown.latitude, lastKnown.longitude);
          setState(() => _userLocation = cachedPoint);
          _loadNews(cachedPoint);
        }

        final position = await Geolocator.getCurrentPosition(
          desiredAccuracy: LocationAccuracy.high,
          timeLimit: const Duration(seconds: 15),
        );
        final point = LatLng(position.latitude, position.longitude);
        if (!mounted) return;
        setState(() => _userLocation = point);
        _loadNews(point);

        final place = await reverseGeocode(point);
        if (!mounted) return;
        setState(() {
          _locationLabel = place?.label;
          _locationLoading = false;
        });
        return;
      }
    } catch (e) {
      // Falls through to the "unavailable" state below — the Mapa tab is
      // where permission-denied/blocked get their own explicit messaging;
      // here it just means the activity feed sorts by recency instead of
      // distance (see _nearestIncidents). Logged (not surfaced to the
      // user) since this used to fail completely silently, which made a
      // GPS timeout indistinguishable from every other cause.
      debugPrint('HomeDashboardScreen location fetch failed: $e');
    }

    if (mounted) setState(() => _locationLoading = false);
  }

  /// Lets the user search for and pick any address instead of only ever
  /// seeing their live GPS position — the location pill was read-only
  /// before this, with the crosshair button only able to re-fetch the
  /// device's real position. The crosshair still does exactly that
  /// (via _loadLocation), so picking an address here is a temporary
  /// override, not a permanent replacement of "where I actually am".
  Future<void> _openAddressPicker() async {
    // _AddressPickerSheet gives itself a fixed height (see its own header
    // for why) instead of sizing to its content, so no extra constraint
    // is needed here.
    final selected = await showModalBottomSheet<AddressSuggestion>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(AppRadius.lg)),
      ),
      builder: (_) => _AddressPickerSheet(near: _userLocation),
    );
    if (selected == null || !mounted) return;

    setState(() {
      _userLocation = selected.point;
      _locationLabel = selected.full;
      _locationLoading = false;
    });
    _loadNews(selected.point);
  }

  // Resolves its own state name via reverseGeocode rather than trusting
  // whatever _locationLabel already holds — neither a picked address's
  // label (AddressSuggestion.full) nor the "Bairro, Cidade" label ends in
  // the state, and this hint has to be right for it to be
  // useful at all (see NewsApi.fetchNearby's own doc comment for why it
  // exists: some Brazilian states, e.g. Rondônia, have zero backfilled
  // municipality geometry, so this external geocode is the only thing
  // that can place a point in them).
  Future<void> _loadNews(LatLng point) async {
    final stateHint = (await reverseGeocode(point))?.state;
    if (mounted) setState(() => _locationState = stateHint);

    final items = await NewsApi.fetchNearby(point, stateNameHint: stateHint);
    if (!mounted) return;
    setState(() {
      _news = items;
      _newsLoaded = true;
    });
  }

  Future<void> _openArticle(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null) return;
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  /// Plain time-of-day greeting — replaces the old "Olá, {name}" (derived
  /// from the user's email local-part, which was often an ugly guess like
  /// "joao123" and revealed the account's email even to someone glancing
  /// at the screen over the user's shoulder).
  String _timeGreeting(AppLocalizations loc) {
    final hour = DateTime.now().hour;
    if (hour >= 5 && hour < 12) return loc.homeGreetingMorning;
    if (hour >= 12 && hour < 18) return loc.homeGreetingAfternoon;
    return loc.homeGreetingEvening;
  }

  List<MapIncident> _nearestIncidents() {
    final cutoff = DateTime.now().subtract(const Duration(days: _maxAgeDays));
    var list = _incidents.where((i) => i.dateTime.isAfter(cutoff)).toList();
    final origin = _userLocation;

    if (origin != null) {
      list = list
          .where((i) =>
              _distanceCalc.as(LengthUnit.Meter, origin, i.location) <=
              _maxDistanceMeters)
          .toList();
      list.sort((a, b) => _distanceCalc
          .as(LengthUnit.Meter, origin, a.location)
          .compareTo(_distanceCalc.as(LengthUnit.Meter, origin, b.location)));
    } else {
      list.sort((a, b) => b.dateTime.compareTo(a.dateTime));
    }

    return list.take(_maxItems).toList();
  }

  /// Best available scope name for the news section's title. A GB row has
  /// no state_code at all (BbcNewsAdapter is country-wide — see its own
  /// header for why), so it's checked first and always labelled "United
  /// Kingdom"/"Reino Unido" — never the UK city/county Nominatim resolved
  /// for the location pill, which would overstate the precision this
  /// source actually has. For Brazil, prefers the free-text state
  /// reverseGeocode() already resolved for the news fetch ([_locationState])
  /// — available as soon as reverseGeocode() returns, whether or
  /// not any news exists yet for that state — falling back to the state
  /// code carried by an actual news row for the rare case the news fetch
  /// resolves first; empty only when nothing has resolved yet.
  String get _newsStateLabel {
    if (_news.isNotEmpty && _news.first.countryCode == 'GB') {
      return AppLocalizations.of(context)!.unitedKingdomLabel;
    }

    final state = _locationState;
    if (state != null) return state;
    if (_news.isNotEmpty) {
      final stateCode = _news.first.stateCode;
      if (stateCode != null) return brazilianStateNames[stateCode] ?? stateCode;
    }
    return '';
  }

  String _formatDistance(double meters) {
    if (meters < 1000) return '${meters.round()} m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  void _openReport() {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ReportCategoryScreen()),
    );
  }

  void _openIncident(MapIncident incident) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => IncidentBottomSheet(incident: incident),
    );
  }

  /// Reportar: the screen's main action, in both the mobile list and the
  /// desktop left panel.
  Widget _buildReportCta(AppLocalizations loc) {
    return Material(
      color: BeeAwareTheme.primary,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: _openReport,
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  PhosphorIconsFill.flag,
                  color: BeeAwareTheme.textPrimary,
                  size: 20,
                ),
              ),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      loc.reportBarLabel,
                      style: const TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w800,
                        color: BeeAwareTheme.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      loc.homeReportCta,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: BeeAwareTheme.textPrimary
                            .withValues(alpha: 0.75),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final nearest = _nearestIncidents();

    final desktopMapBuilder = widget.desktopMapBuilder;
    if (desktopMapBuilder != null) {
      return desktopMapBuilder(DesktopMapChrome(
        leftPanel: (context, routeSection) =>
            _buildDesktopLeftPanel(context, loc, routeSection),
        rightPanel: _buildDesktopRightPanel(loc, nearest),
        onOpenProfile: widget.onOpenProfile,
        highlighted: _hoveredIncident,
        focusRequest: _focusedIncident,
      ));
    }

    return Scaffold(
      backgroundColor: BeeAwareTheme.background,
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg, AppSpacing.md, AppSpacing.lg, AppSpacing.xxl),
          children: [
            Row(
              children: [
                AppBrand.symbol(context, width: 32, height: 32),
                const SizedBox(width: AppSpacing.sm),
                Text(
                  AppBrand.name(context),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.w800,
                    color: BeeAwareTheme.primary,
                    letterSpacing: -0.3,
                  ),
                ),
                const Spacer(),
                SosButton(
                  label: loc.sosBarLabel(
                      emergencyNumbersFor(preferredCountryCode(_userLocation))
                          .primary),
                  onTap: () => showEmergencySheet(
                      context, preferredCountryCode(_userLocation),
                      location: _userLocation),
                ),
                const SizedBox(width: AppSpacing.sm),
                Tooltip(
                  message: loc.bottomNavProfile,
                  child: GestureDetector(
                    onTap: widget.onOpenProfile,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: BeeAwareTheme.surface,
                        shape: BoxShape.circle,
                        boxShadow: BeeAwareTheme.cardShadow,
                      ),
                      child: const Icon(
                        PhosphorIconsRegular.user,
                        color: BeeAwareTheme.textPrimary,
                        size: 20,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),
            const InstallAppBanner(),
            Text(
              _timeGreeting(loc),
              style: const TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w700,
                color: BeeAwareTheme.textPrimary,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              loc.homeSubtitle,
              style: const TextStyle(
                fontSize: 14,
                color: BeeAwareTheme.textSecondary,
              ),
            ),
            const SizedBox(height: AppSpacing.lg),

            // Localização — só leitura; buscar um endereço específico
            // continua sendo função da aba Mapa. Pílula + botão circular
            // separado (em vez de um único card) para casar com a
            // referência; o botão redispara _loadLocation.
            Row(
              children: [
                Expanded(
                  child: AppCard(
                    onTap: _openAddressPicker,
                    padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.lg, vertical: AppSpacing.md),
                    border: Border.all(color: Colors.transparent),
                    child: Row(
                      children: [
                        const Icon(PhosphorIconsRegular.mapPin,
                            color: BeeAwareTheme.primary, size: 20),
                        const SizedBox(width: AppSpacing.sm),
                        Expanded(
                          child: Text(
                            _locationLoading
                                ? loc.homeLocationLoading
                                : (_locationLabel ?? loc.homeLocationUnavailable),
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: BeeAwareTheme.textPrimary,
                            ),
                          ),
                        ),
                        const Icon(PhosphorIconsRegular.pencilSimple,
                            color: BeeAwareTheme.textAux, size: 16),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                GestureDetector(
                  onTap: () {
                    setState(() => _locationLoading = true);
                    _loadLocation();
                  },
                  child: Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: BeeAwareTheme.surface,
                      shape: BoxShape.circle,
                      boxShadow: BeeAwareTheme.cardShadow,
                    ),
                    child: const Icon(PhosphorIconsRegular.crosshairSimple,
                        color: BeeAwareTheme.textPrimary, size: 20),
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.lg),

            // CTA principal — Container próprio em vez do ElevatedButton
            // padrão do tema: precisa de mais raio de borda e mais altura
            // do que o resto do app usa para ganhar o peso visual de
            // destaque principal da tela.
            _buildReportCta(loc),
            const SizedBox(height: AppSpacing.md),

            // "Mind the Path" — route safety, promoted here from a small
            // unlabelled FAB buried on the Mapa tab (PhosphorIconsRegular
            // .signpost, easy to miss). Deliberately built on AppCard
            // (white surface, border, shadow) rather than Reportar's
            // solid-primary Material block above: Reportar is BeeAware's
            // main feature and must stay the visually loudest thing on
            // this screen, so this card uses a tinted icon badge and
            // lighter type weights instead of a filled colour block —
            // present, but clearly second in the visual hierarchy.
            AppCard(
              onTap: widget.onOpenRoute,
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: BeeAwareTheme.primary.withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      PhosphorIconsRegular.personSimpleWalk,
                      color: BeeAwareTheme.primary,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          loc.mindThePathLabel,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: BeeAwareTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          loc.mindThePathCta,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: BeeAwareTheme.textPrimary
                                .withValues(alpha: 0.6),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Icon(
                    PhosphorIconsRegular.caretRight,
                    color: BeeAwareTheme.textPrimary.withValues(alpha: 0.35),
                    size: 18,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),

            Text(
              loc.exploreSectionTitle,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: BeeAwareTheme.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),
            _MapPreviewCard(
              location: _userLocation,
              onTap: () => widget.onOpenMap(_userLocation),
            ),
            const SizedBox(height: AppSpacing.xl),

            Text(
              loc.areaIntelligenceRecent,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: BeeAwareTheme.textPrimary,
              ),
            ),
            const SizedBox(height: AppSpacing.sm),

            if (nearest.isEmpty)
              Text(
                loc.recentActivityEmpty,
                style: const TextStyle(
                  fontSize: 13,
                  color: BeeAwareTheme.textSecondary,
                ),
              )
            else
              for (final incident in nearest) ...[
                _ActivityItem(
                  incident: incident,
                  distanceLabel: _userLocation == null
                      ? null
                      : loc.distanceAway(_formatDistance(_distanceCalc.as(
                          LengthUnit.Meter, _userLocation!, incident.location))),
                  onTap: () => _openIncident(incident),
                ),
                const SizedBox(height: AppSpacing.sm),
              ],

            // News is a genuinely different scope from everything above —
            // Atividade Recente is sorted by real distance in metres,
            // this is whatever G1NewsAdapter classified anywhere in the
            // user's whole STATE (see g1_news.ts's header on why: the
            // source's own precision stops there). Kept in its own titled
            // section rather than merged into the list above so that
            // difference in scope is never implied to be "nearby" —
            // labelling it by state name is the whole point, not a detail.
            if (_newsLoaded) ...[
              const SizedBox(height: AppSpacing.xl),
              Text(
                loc.newsSectionTitle(_newsStateLabel),
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: BeeAwareTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                loc.newsSectionSubtitle,
                style: const TextStyle(
                  fontSize: 12,
                  color: BeeAwareTheme.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.sm),
              if (_news.isEmpty)
                Text(
                  loc.newsSectionEmpty,
                  style: const TextStyle(
                    fontSize: 13,
                    color: BeeAwareTheme.textSecondary,
                  ),
                )
              else
                for (final item in _news) ...[
                  _NewsCard(
                    item: item,
                    onTap: item.articleUrl == null
                        ? null
                        : () => _openArticle(item.articleUrl!),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                ],
            ],
          ],
        ),
      ),
    );
  }

  // ================= DESKTOP PANELS =================
  // Waze Live Map pattern: the live map fills the window and these float
  // over it. Left: who/where + actions (Reportar, Caminho Seguro). Right:
  // Atividade Recente and the news, each in its own scrolling box.

  static final List<BoxShadow> _floatingShadow = [
    BoxShadow(
      color: Colors.black.withValues(alpha: 0.14),
      blurRadius: 18,
      offset: const Offset(0, 4),
    ),
  ];

  BoxDecoration get _floatingPanel => BoxDecoration(
        color: BeeAwareTheme.surface,
        borderRadius: BorderRadius.circular(18),
        boxShadow: _floatingShadow,
      );

  Widget _buildDesktopLeftPanel(
      BuildContext context, AppLocalizations loc, Widget routeSection) {
    return Container(
      decoration: _floatingPanel,
      child: Material(
        type: MaterialType.transparency,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg + 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  AppBrand.symbol(context, width: 34, height: 34),
                  const SizedBox(width: AppSpacing.sm),
                  Text(
                    AppBrand.name(context),
                    style: const TextStyle(
                      fontSize: 21,
                      fontWeight: FontWeight.w800,
                      color: BeeAwareTheme.primary,
                      letterSpacing: -0.3,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                _timeGreeting(loc),
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w700,
                  color: BeeAwareTheme.textPrimary,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                loc.homeSubtitle,
                style: const TextStyle(
                  fontSize: 13,
                  color: BeeAwareTheme.textSecondary,
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              _buildDesktopLocationField(loc),
              const SizedBox(height: AppSpacing.md),
              _buildReportCta(loc),
              const SizedBox(height: AppSpacing.lg),
              routeSection,
              if (kIsWeb) ...[
                const SizedBox(height: AppSpacing.md),
                const Divider(height: 1),
                const SizedBox(height: AppSpacing.sm),
                Row(
                  children: [
                    const Icon(PhosphorIconsRegular.deviceMobile,
                        size: 16, color: BeeAwareTheme.textSecondary),
                    const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: Text(
                        loc.installBannerIosTitle(AppBrand.name(context)),
                        style: const TextStyle(
                          fontSize: 12,
                          color: BeeAwareTheme.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () => launchUrl(
                        Uri.parse(AppConfig.appStoreUrl),
                        mode: LaunchMode.externalApplication,
                      ),
                      child: const Text('App Store'),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// Same behaviour as the mobile location pill (tap = pick an address,
  /// crosshair = back to GPS), styled as a field like Waze's inputs.
  Widget _buildDesktopLocationField(AppLocalizations loc) {
    return Material(
      color: const Color(0xFFF4F5F7),
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: _openAddressPicker,
        child: Padding(
          padding: const EdgeInsets.only(left: AppSpacing.md),
          child: Row(
            children: [
              const Icon(PhosphorIconsRegular.mapPin,
                  color: BeeAwareTheme.primary, size: 20),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  _locationLoading
                      ? loc.homeLocationLoading
                      : (_locationLabel ?? loc.homeLocationUnavailable),
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: BeeAwareTheme.textPrimary,
                  ),
                ),
              ),
              IconButton(
                tooltip: loc.routeAwarenessUseMyLocation,
                icon: const Icon(PhosphorIconsRegular.crosshairSimple,
                    color: BeeAwareTheme.textSecondary, size: 20),
                onPressed: () {
                  setState(() => _locationLoading = true);
                  _loadLocation();
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDesktopRightPanel(
      AppLocalizations loc, List<MapIncident> nearest) {
    return Column(
      children: [
        Expanded(
          child: _buildDesktopBox(
            title: loc.areaIntelligenceRecent,
            child: nearest.isEmpty
                ? _desktopEmptyText(loc.recentActivityEmpty)
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                    itemCount: nearest.length,
                    separatorBuilder: (_, __) =>
                        const SizedBox(height: AppSpacing.sm),
                    itemBuilder: (context, i) {
                      final incident = nearest[i];
                      return MouseRegion(
                        onEnter: (_) => _hoveredIncident.value = incident,
                        onExit: (_) {
                          if (_hoveredIncident.value == incident) {
                            _hoveredIncident.value = null;
                          }
                        },
                        child: _ActivityItem(
                          incident: incident,
                          distanceLabel: _userLocation == null
                              ? null
                              : loc.distanceAway(_formatDistance(
                                  _distanceCalc.as(LengthUnit.Meter,
                                      _userLocation!, incident.location))),
                          onTap: () {
                            // Re-set even if it is the same incident, so a
                            // second click pans back to it.
                            _focusedIncident.value = null;
                            _focusedIncident.value = incident;
                            _openIncident(incident);
                          },
                        ),
                      );
                    },
                  ),
          ),
        ),
        const SizedBox(height: AppSpacing.md + 2),
        Expanded(
          child: _buildDesktopBox(
            title: loc.newsSectionTitle(_newsStateLabel),
            subtitle: loc.newsSectionSubtitle,
            child: !_newsLoaded
                ? const Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : _news.isEmpty
                    ? _desktopEmptyText(loc.newsSectionEmpty)
                    : ListView.separated(
                        padding: const EdgeInsets.only(bottom: AppSpacing.lg),
                        itemCount: _news.length,
                        separatorBuilder: (_, __) =>
                            const SizedBox(height: AppSpacing.sm),
                        itemBuilder: (context, i) {
                          final item = _news[i];
                          return _NewsCard(
                            item: item,
                            onTap: item.articleUrl == null
                                ? null
                                : () => _openArticle(item.articleUrl!),
                          );
                        },
                      ),
          ),
        ),
      ],
    );
  }

  Widget _buildDesktopBox({
    required String title,
    String? subtitle,
    required Widget child,
  }) {
    return Container(
      width: double.infinity,
      decoration: _floatingPanel,
      padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg, AppSpacing.lg, AppSpacing.lg, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: BeeAwareTheme.textPrimary,
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle,
              style: const TextStyle(
                fontSize: 12,
                color: BeeAwareTheme.textSecondary,
              ),
            ),
          ],
          const SizedBox(height: AppSpacing.sm),
          Expanded(child: child),
        ],
      ),
    );
  }

  Widget _desktopEmptyText(String text) => Padding(
        padding: const EdgeInsets.only(top: AppSpacing.xs),
        child: Text(
          text,
          style: const TextStyle(
            fontSize: 13,
            color: BeeAwareTheme.textSecondary,
          ),
        ),
      );
}

/// Replaces the old "Explorar" 3-card grid (Dados públicos/Notícias/
/// Comunidade, all dead ends with no real screen behind them) with a real
/// shortcut: a small non-interactive snapshot of the map tiles around the
/// user, tapping through to the actual Mapa tab.
///
/// This stitches a handful of OSM raster tiles into a Stack rather than
/// embedding a second live `FlutterMap` — the Mapa tab already runs one
/// full interactive map (its own MapController, tile cache, incident
/// clustering); mounting a second live map here (IndexedStack keeps every
/// tab mounted at once) would double tile-fetching and memory for a
/// thumbnail that's never panned or zoomed. Standard slippy-map tile math
/// (see _lonToTileX/_latToTileY) positions the stitched tiles so the
/// user's exact coordinate lands under the fixed center pin, rather than
/// just centering on whichever tile happens to contain it.
class _MapPreviewCard extends StatelessWidget {
  static const int _zoom = 15;
  static const double _tileSize = 256;
  static const double _height = 150;

  final LatLng? location;
  final VoidCallback onTap;

  const _MapPreviewCard({required this.location, required this.onTap});

  static double _lonToTileX(double lon, int z) =>
      (lon + 180.0) / 360.0 * (1 << z);

  static double _latToTileY(double lat, int z) {
    final latRad = lat * math.pi / 180.0;
    return (1.0 - math.log(math.tan(latRad) + 1.0 / math.cos(latRad)) / math.pi) /
        2.0 *
        (1 << z);
  }

  @override
  Widget build(BuildContext context) {
    return AppCard(
      onTap: onTap,
      padding: EdgeInsets.zero,
      border: Border.all(color: Colors.transparent),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(AppRadius.lg),
        child: SizedBox(
          height: _height,
          width: double.infinity,
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (location == null)
                Container(color: BeeAwareTheme.background)
              else
                LayoutBuilder(
                  builder: (context, constraints) => _tileGrid(
                    location!,
                    constraints.maxWidth,
                    _height,
                  ),
                ),
              const Center(
                child: Icon(
                  PhosphorIconsFill.mapPin,
                  color: BeeAwareTheme.primary,
                  size: 34,
                ),
              ),
              Positioned(
                left: AppSpacing.md,
                bottom: AppSpacing.md,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm, vertical: 4),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(AppRadius.pill),
                  ),
                  child: Text(
                    AppLocalizations.of(context)!.mapPreviewOpenHint,
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: BeeAwareTheme.textPrimary,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _tileGrid(LatLng point, double width, double height) {
    final xTile = _lonToTileX(point.longitude, _zoom);
    final yTile = _latToTileY(point.latitude, _zoom);

    // Top-left corner of the viewport, in fractional tile coordinates —
    // everything below just draws whichever tiles overlap this window and
    // places them at the pixel offset that keeps (xTile, yTile) exactly
    // under the box's center, where the pin above is drawn.
    final viewportLeft = xTile - (width / 2) / _tileSize;
    final viewportTop = yTile - (height / 2) / _tileSize;

    final firstCol = viewportLeft.floor();
    final firstRow = viewportTop.floor();
    final lastCol = (viewportLeft + width / _tileSize).floor();
    final lastRow = (viewportTop + height / _tileSize).floor();
    final tileCount = 1 << _zoom;

    final tiles = <Widget>[];
    for (var row = firstRow; row <= lastRow; row++) {
      if (row < 0 || row >= tileCount) continue;
      for (var col = firstCol; col <= lastCol; col++) {
        final wrappedCol = col % tileCount;
        tiles.add(Positioned(
          left: (col - viewportLeft) * _tileSize,
          top: (row - viewportTop) * _tileSize,
          width: _tileSize,
          height: _tileSize,
          child: Image.network(
            'https://tile.openstreetmap.org/$_zoom/$wrappedCol/$row.png',
            fit: BoxFit.cover,
            // OSM's tile usage policy requires a User-Agent identifying
            // the app; requests without one are blocked/rate-limited,
            // which is why this card was rendering blank while the Mapa
            // tab (flutter_map, which sets userAgentPackageName itself)
            // worked fine. Matches the identifier used there.
            headers: const {
              'User-Agent': 'io.beeaware.app (BeeAware iOS/Android app)',
            },
            errorBuilder: (_, __, ___) =>
                Container(color: BeeAwareTheme.background),
          ),
        ));
      }
    }

    return Stack(children: tiles);
  }
}

Color _newsSeverityColor(String? severity) {
  switch (severity) {
    case 'high':
      return SeverityColors.high;
    case 'medium':
      return SeverityColors.medium;
    case 'low':
      return SeverityColors.low;
    default:
      return SeverityColors.medium;
  }
}

/// A news-derived card — visually similar to [_ActivityItem] (same
/// severity-coloured circle, same two-line layout) but with a newspaper
/// icon instead of the community/official ones, and a headline + source
/// byline instead of a category label, since what this card is showing is
/// fundamentally an article, not a normalized incident record. Tapping it
/// opens the real article (url_launcher, externalApplication) — a real
/// link a user can independently verify is exactly what this project's
/// news source, and only this source, can actually offer.
class _NewsCard extends StatelessWidget {
  final NewsItem item;
  final VoidCallback? onTap;

  const _NewsCard({required this.item, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final categoryLabel = ReportLabels.officialCategory(context, item.eventCategory);
    // item.city (set only when G1NewsAdapter matched a real municipality
    // in the article's own text — see g1_news.ts) is the one piece of
    // per-item location this source can offer beyond the section's own
    // state-wide header, so it's surfaced here rather than only used for
    // nearby_news's ranking — most items still have no city and just
    // fall back to source + subtitle exactly as before.
    final byline = [
      item.sourceOrganisation,
      item.city,
      if (item.subtitle != null && item.subtitle!.isNotEmpty) item.subtitle,
    ].whereType<String>().where((s) => s.isNotEmpty).join(' · ');

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      border: Border.all(color: Colors.transparent),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: _newsSeverityColor(item.severity),
            ),
            child: const Icon(
              PhosphorIconsFill.newspaperClipping,
              size: 20,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      categoryLabel,
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: BeeAwareTheme.textAux,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.sm),
                    Text(
                      relativeTime(context, item.occurredAt),
                      style: const TextStyle(
                        fontSize: 11,
                        color: BeeAwareTheme.textAux,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  item.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: BeeAwareTheme.textPrimary,
                  ),
                ),
                if (byline.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    byline,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: BeeAwareTheme.textSecondary,
                    ),
                  ),
                ],
                if (onTap != null) ...[
                  const SizedBox(height: 4),
                  Text(
                    loc.newsReadArticle,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: BeeAwareTheme.primary,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Search-and-pick address sheet opened by tapping the Início location
/// pill. Reuses fetchAddressSuggestions (geocoding.dart) — the same
/// Brazil-and-UK-aware live-suggestions endpoint the Mapa tab's search box
/// already calls — rather than introducing a second geocoding path.
class _AddressPickerSheet extends StatefulWidget {
  /// Biases suggestions toward the user's current position, if known.
  final LatLng? near;

  const _AddressPickerSheet({this.near});

  @override
  State<_AddressPickerSheet> createState() => _AddressPickerSheetState();
}

class _AddressPickerSheetState extends State<_AddressPickerSheet> {
  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  List<AddressSuggestion> _suggestions = const [];
  bool _loading = false;
  // Only the latest request's response is applied — see HomeScreen's
  // _onRouteFromChanged for why the debounce alone isn't enough.
  int _request = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final request = ++_request;
    if (value.trim().length < 3) {
      setState(() {
        _suggestions = const [];
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 300), () async {
      setState(() => _loading = true);
      final results = await fetchAddressSuggestions(value, near: widget.near);
      if (!mounted || request != _request) return;
      setState(() {
        _suggestions = results;
        _loading = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final loc = AppLocalizations.of(context)!;
    final media = MediaQuery.of(context);
    final keyboardHeight = media.viewInsets.bottom;

    // A fixed height, not just a max — with mainAxisSize.min the sheet
    // used to size itself to however many suggestions came back, so the
    // search field (sharing the same Column) physically moved up and down
    // the screen on every keystroke: short with 0 results, tall with 10,
    // occasionally tall enough to push itself off the top of the screen
    // entirely. Deriving this once from the screen size and current
    // keyboard height (not from _suggestions.length) keeps the field's
    // position constant; only the space below it — via Expanded — grows
    // or shrinks, scrolling internally instead of resizing the sheet.
    final availableAboveKeyboard =
        media.size.height - keyboardHeight - media.padding.top;
    final contentHeight = (availableAboveKeyboard * 0.65)
        .clamp(0.0, availableAboveKeyboard)
        .toDouble();
    final sheetHeight = contentHeight + keyboardHeight;

    return SizedBox(
      height: sheetHeight,
      child: Padding(
        padding: EdgeInsets.only(
          left: AppSpacing.lg,
          right: AppSpacing.lg,
          top: AppSpacing.md,
          bottom: keyboardHeight + AppSpacing.lg,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: BeeAwareTheme.border,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            const SizedBox(height: AppSpacing.lg),
            TextField(
              controller: _controller,
              autofocus: true,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: loc.searchAnAddressHint,
                prefixIcon: const Icon(PhosphorIconsRegular.magnifyingGlass),
                filled: true,
                fillColor: BeeAwareTheme.background,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(AppRadius.md),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: _onChanged,
            ),
            const SizedBox(height: AppSpacing.sm),
            Expanded(
              child: _loading
                  ? const Center(
                      child: SizedBox(
                        width: 24,
                        height: 24,
                        child: CircularProgressIndicator(strokeWidth: 2.5),
                      ),
                    )
                  : _suggestions.isEmpty
                      ? const SizedBox.shrink()
                      : ListView.builder(
                          itemCount: _suggestions.length,
                          itemBuilder: (context, index) {
                            final suggestion = _suggestions[index];
                            return ListTile(
                              contentPadding: EdgeInsets.zero,
                              leading: const Icon(PhosphorIconsRegular.mapPin,
                                  color: BeeAwareTheme.primary),
                              title: Text(
                                suggestion.primary,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style:
                                    const TextStyle(fontWeight: FontWeight.w600),
                              ),
                              subtitle: suggestion.secondary.isEmpty
                                  ? null
                                  : Text(
                                      suggestion.secondary,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                              onTap: () => Navigator.pop(context, suggestion),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ActivityItem extends StatelessWidget {
  final MapIncident incident;
  final String? distanceLabel;
  final VoidCallback onTap;

  const _ActivityItem({
    required this.incident,
    required this.distanceLabel,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final brText = (incident.isOfficial && incident.officialEventType != null)
        ? OfficialIncidentText.build(
            languageCode: Localizations.localeOf(context).languageCode,
            eventType: incident.officialEventType,
            originalCategory: incident.subcategory,
            neighborhood: incident.officialNeighborhood,
            city: incident.officialCity,
            state: incident.officialState,
            occurredAt: incident.dateTime,
            source: incident.source,
          )
        : null;

    final categoryLabel = brText != null
        ? brText.headline
        : incident.isOfficial
            ? ReportLabels.officialCategory(
                context, incident.officialEventCategory)
            : ReportLabels.category(context, incident.category);

    final place = brText != null
        ? [incident.officialNeighborhood, incident.officialCity]
            .whereType<String>()
            .where((s) => s.trim().isNotEmpty)
            .map(OfficialIncidentText.prettyPlaceName)
            .join(', ')
        : incident.isOfficial
        ? [incident.officialCity, incident.officialState]
            .whereType<String>()
            .where((s) => s.isNotEmpty)
            .join(', ')
        : incident.description;

    final subtitleParts = [
      if (distanceLabel != null) distanceLabel!,
      if (place.trim().isNotEmpty) place.trim(),
    ];

    final severityColor = SeverityColors.of(incident.severity);

    return AppCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AppSpacing.md),
      border: Border.all(color: Colors.transparent),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: severityColor,
            ),
            child: incident.isOfficial
                ? SvgPicture.asset(
                    'assets/icons/verified.svg',
                    width: 20,
                    height: 20,
                    colorFilter: const ColorFilter.mode(
                      Colors.white,
                      BlendMode.srcIn,
                    ),
                  )
                : Icon(
                    ReportIcons.category(incident.category),
                    size: 20,
                    color: Colors.white,
                  ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  categoryLabel,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: BeeAwareTheme.textPrimary,
                  ),
                ),
                if (subtitleParts.isNotEmpty)
                  Text(
                    subtitleParts.join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12,
                      color: BeeAwareTheme.textSecondary,
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Text(
            relativeTime(context, incident.dateTime),
            style: const TextStyle(
              fontSize: 11,
              color: BeeAwareTheme.textAux,
            ),
          ),
        ],
      ),
    );
  }
}
