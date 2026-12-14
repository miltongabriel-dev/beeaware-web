import 'package:aware/backend/load_failures.dart';
import 'package:aware/backend/uk_police_api.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('LoadFailures flags any failing source until it succeeds again', () {
    expect(LoadFailures.any.value, isFalse);

    LoadFailures.failed('a');
    LoadFailures.failed('b');
    expect(LoadFailures.any.value, isTrue);
    expect(LoadFailures.isFailing('a'), isTrue);

    LoadFailures.succeeded('a');
    expect(LoadFailures.any.value, isTrue, reason: 'b is still failing');

    LoadFailures.succeeded('b');
    expect(LoadFailures.any.value, isFalse);
    expect(LoadFailures.isFailing('b'), isFalse);
  });

  test('UK Police API is only used inside the UK', () {
    expect(UkPoliceApi.covers(51.5117, -0.1240), isTrue); // London
    expect(UkPoliceApi.covers(54.5973, -5.9301), isTrue); // Belfast
    expect(UkPoliceApi.covers(55.9533, -3.1883), isTrue); // Edinburgh
    expect(UkPoliceApi.covers(-23.5614, -46.6559), isFalse); // São Paulo
    expect(UkPoliceApi.covers(38.7223, -9.1393), isFalse); // Lisbon
    expect(UkPoliceApi.covers(48.8566, 2.3522), isFalse); // Paris
  });
}
