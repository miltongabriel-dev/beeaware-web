import 'package:aware/config/app_brand.dart';
import 'package:aware/l10n/app_localizations.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';

/// Brand name plus a branded string, as a screen would build them.
Future<(String, String)> _brandFor(WidgetTester tester, Locale locale) async {
  late String name;
  late String about;
  await tester.pumpWidget(MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('pt'), Locale('pt', 'BR'), Locale('en')],
    localizationsDelegates: const [
      AppLocalizations.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    home: Builder(builder: (context) {
      name = AppBrand.name(context);
      about = AppLocalizations.of(context)!.aboutBeeAware(name);
      return const SizedBox();
    }),
  ));
  return (name, about);
}

void main() {
  // Tests run on the Dart VM, so there is no web page signal and the
  // native rule (device language) applies.
  testWidgets('Brazilian Portuguese is branded VêAí', (tester) async {
    expect(await _brandFor(tester, const Locale('pt', 'BR')),
        ('VêAí', 'Sobre o VêAí'));
  });

  testWidgets('European Portuguese and English stay BeeAware', (tester) async {
    expect(await _brandFor(tester, const Locale('pt', 'PT')),
        ('BeeAware', 'Sobre o BeeAware'));
    expect(await _brandFor(tester, const Locale('en', 'BR')),
        ('BeeAware', 'About BeeAware'));
  });

  testWidgets('branded strings take either name in any language',
      (tester) async {
    await tester.pumpWidget(MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [AppLocalizations.delegate],
      supportedLocales: const [Locale('en')],
      home: Builder(builder: (context) {
        final loc = AppLocalizations.of(context)!;
        expect(loc.signInToBeeAware(AppBrand.veAiName), 'Sign in to VêAí');
        expect(loc.copyrightBeeAware(AppBrand.beeAwareName), '© BeeAware');
        return const SizedBox();
      }),
    ));
  });

  test('a pt override follows the device region', () {
    // The test binding's device locale is en_US, so plain pt is kept.
    expect(AppBrand.resolveOverride(const Locale('pt')), const Locale('pt'));
    expect(AppBrand.resolveOverride(const Locale('en')), const Locale('en'));
    expect(AppBrand.resolveOverride(null), isNull);
  });
}
