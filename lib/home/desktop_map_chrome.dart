import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import '../map/map_incident.dart';

/// What the desktop layout hands to the map (HomeScreen) so it can draw
/// itself full-screen with the dashboard's panels floating over it, Waze
/// Live Map style.
///
/// The dashboard (HomeDashboardScreen) owns the panel content (greeting,
/// location, Reportar, recent activity, news); the map owns the map, its
/// controls and the Caminho Seguro form. The left panel is a builder
/// because the map passes that route form in, so the form lives inside the
/// panel like Waze's directions box.
class DesktopMapChrome {
  static const double margin = 20;
  static const double leftPanelWidth = 390;
  static const double rightPanelWidth = 400;

  /// Space the panels take from each side of the screen, including the
  /// outer margin. Map controls and overlays position themselves past it.
  static const double leftInset = margin + leftPanelWidth;
  static const double rightInset = margin + rightPanelWidth;

  /// Where the right panel starts, leaving room for SOS + profile above it.
  static const double rightPanelTop = 78;

  final Widget Function(BuildContext context, Widget routeSection) leftPanel;
  final Widget rightPanel;
  final VoidCallback onOpenProfile;

  /// Incident the pointer is over in the activity list: the map rings it.
  final ValueListenable<MapIncident?> highlighted;

  /// Incident clicked in the activity list: the map pans to it.
  final ValueListenable<MapIncident?> focusRequest;

  const DesktopMapChrome({
    required this.leftPanel,
    required this.rightPanel,
    required this.onOpenProfile,
    required this.highlighted,
    required this.focusRequest,
  });
}
