import 'dart:js_interop';

/// Set by the inline script at the top of web/index.html (window.__brand),
/// which decides the brand before Flutter starts: VêAí domain, then the
/// visitor's country from Vercel's edge (geo_country cookie, see
/// middleware.js), then the browser language as a last resort.
@JS('__brand')
external JSString? get _brand;

/// true = VêAí, false = BeeAware, null = the page gave no answer.
bool? webBrandIsVeAi() {
  final brand = _brand?.toDart;
  if (brand == 'veai') return true;
  if (brand == 'beeaware') return false;
  return null;
}
