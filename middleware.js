// Vercel Routing Middleware: tells the page which country the visitor is
// in, so web/index.html can brand the app VêAí in Brazil and BeeAware
// elsewhere before Flutter starts (see lib/config/app_brand.dart).
//
// The country comes from Vercel's edge (IP geolocation, country level
// only). It is not stored anywhere: it only rides along in a short-lived,
// first-party cookie that the page's own script reads.
import { geolocation, next } from '@vercel/functions';

export const config = {
  // Page navigations only (paths without a file extension, plus the
  // index itself). Flutter's JS, wasm, fonts and images skip the
  // middleware entirely, so they cost no extra invocations.
  matcher: ['/', '/index.html', '/((?!_vercel/)(?!.*\\.).*)'],
};

export default function middleware(request) {
  const country = (geolocation(request).country || '').toUpperCase();
  if (!/^[A-Z]{2}$/.test(country)) return next();

  return next({
    headers: {
      'Set-Cookie': `geo_country=${country}; Path=/; Max-Age=86400; SameSite=Lax; Secure`,
    },
  });
}
