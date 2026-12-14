import 'package:flutter/foundation.dart';

/// Which map data loads are currently failing (Supabase down, statement
/// timeouts, offline). Every fetcher behind the map still returns an empty
/// list on error, so callers keep working, but it also reports here: an
/// empty map then says "couldn't load" and retries instead of looking like
/// a safe area with nothing going on. Found 2026-12-14, when the database
/// was unreachable for three hours and the map just showed nothing.
class LoadFailures {
  static final Set<String> _failing = {};

  /// True while at least one source is failing — drives the map's
  /// "couldn't load data" banner and its automatic retry.
  static final ValueNotifier<bool> any = ValueNotifier(false);

  static bool isFailing(String source) => _failing.contains(source);

  static void failed(String source) {
    _failing.add(source);
    any.value = true;
  }

  static void succeeded(String source) {
    if (_failing.remove(source)) any.value = _failing.isNotEmpty;
  }
}
