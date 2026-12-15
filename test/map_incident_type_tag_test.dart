import 'package:flutter_test/flutter_test.dart';
import 'package:aware/map/map_incident.dart';

void main() {
  test('drops a leading [type] tag', () {
    expect(
        MapIncident.stripTypeTag(
            '[Commercial building fire] Incêndio atinge prédio'),
        'Incêndio atinge prédio');
    expect(MapIncident.stripTypeTag('  [Armed robbery]   Durante a madrugada'),
        'Durante a madrugada');
  });

  test('leaves other text alone', () {
    expect(MapIncident.stripTypeTag('Idoso tem cordão roubado'),
        'Idoso tem cordão roubado');
    expect(MapIncident.stripTypeTag('Assalto na rua [perto do metrô]'),
        'Assalto na rua [perto do metrô]');
    expect(MapIncident.stripTypeTag(''), '');
  });
}
