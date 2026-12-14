import 'package:flutter/widgets.dart';

/// Window width from which the app switches to its desktop layout: the live
/// map full-screen with floating panels over it (Waze Live Map pattern, see
/// HomeDashboardScreen.desktopMapBuilder). Below this, phones and portrait
/// tablets keep the tabbed mobile layout unchanged.
///
/// 1100 rather than the common 1024: the desktop layout puts a 390px panel
/// on the left and a 400px panel on the right, and the map between them
/// needs ~300px to still be useful.
const double kDesktopBreakpoint = 1100;

bool isDesktopLayout(BuildContext context) =>
    MediaQuery.sizeOf(context).width >= kDesktopBreakpoint;
