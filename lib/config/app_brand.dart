import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/widgets.dart';
import 'package:flutter_svg/flutter_svg.dart';

import 'brand_signal_stub.dart'
    if (dart.library.js_interop) 'brand_signal_web.dart';

/// BeeAware is branded VêAí in Brazil: same app, same backend, a name the
/// Brazilian market relates to.
///
/// Who decides the brand:
/// - Web: where the visitor is. web/index.html sets window.__brand before
///   Flutter starts: always VêAí on a VêAí domain; otherwise VêAí when
///   Vercel's edge places the visitor in Brazil (middleware.js); the
///   browser language (pt-BR) only when the country is unknown.
/// - iOS/Android: the device language (pt_BR), because that is what the
///   store listing (App Store Connect / Play Console pt-BR localization)
///   and the home-screen name (ios/Runner/pt-BR.lproj/InfoPlist.strings,
///   android/app/src/main/res/values-pt-rBR/strings.xml) follow, so a user
///   never sees VêAí on the store and BeeAware inside the app.
///
/// The brand is independent of the text language: strings that name it
/// take it as a {brand} placeholder (lib/l10n/*.arb), filled with [name].
class AppBrand {
  static const veAiName = 'VêAí';
  static const beeAwareName = 'BeeAware';

  static bool isVeAi(BuildContext context) {
    final web = webBrandIsVeAi();
    if (web != null) return web;
    final locale = Localizations.localeOf(context);
    return locale.languageCode == 'pt' && locale.countryCode == 'BR';
  }

  static String name(BuildContext context) =>
      isVeAi(context) ? veAiName : beeAwareName;

  /// MaterialApp locale for a manual language override. The picker stores
  /// only a language code (LocaleState), so a Brazilian who picks
  /// "Português" would otherwise resolve to plain `pt` and lose the VêAí
  /// brand on native, where the brand follows pt_BR. Brazilian Portuguese
  /// is chosen when the device region is Brazil or the web page already
  /// decided on VêAí.
  static Locale? resolveOverride(Locale? override) {
    if (override?.languageCode != 'pt') return override;
    final inBrazil = webBrandIsVeAi() ??
        PlatformDispatcher.instance.locale.countryCode == 'BR';
    return inBrazil ? const Locale('pt', 'BR') : override;
  }

  /// Horizontal-ish logo for headers and hero areas. VêAí's logo is
  /// stacked (mascot above the name), so callers size it by height.
  static String wordmarkAsset(BuildContext context) {
    if (isVeAi(context)) return 'assets/logo/veai_logo.png';
    return Localizations.localeOf(context).languageCode == 'pt'
        ? 'assets/logo/beeaware_wordmark_pt.png'
        : 'assets/logo/beeaware_wordmark_en.png';
  }

  static Widget symbol(BuildContext context, {double? width, double? height}) {
    if (isVeAi(context)) {
      return Image.asset('assets/logo/veai_symbol.png',
          width: width, height: height);
    }
    return SvgPicture.asset('assets/logo/beeaware_symbol.svg',
        width: width, height: height);
  }
}
