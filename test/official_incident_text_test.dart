import 'package:aware/utils/official_incident_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final now = DateTime.utc(2026, 12, 14, 12);
  String h(String type, String? cat, {bool pt = true}) =>
      OfficialIncidentText.buildHeadline(
          pt: pt, eventType: type, originalCategory: cat);

  test('PA especificação codes become readable headlines', () {
    expect(h('robbery', 'CELULAR/TRANSEUNTE'), 'Roubo de celular a pedestre');
    expect(h('robbery', 'TRANSEUNTE/CELULAR'), 'Roubo de celular a pedestre');
    expect(h('robbery', 'CELULAR/TRANSEUNTE', pt: false),
        'Robbery of a cell phone from a pedestrian');
    expect(h('theft', 'CELULAR/EM COLETIVO'), 'Furto de celular em ônibus');
    expect(h('theft', 'EM VEICULO/OUTROS'), 'Furto em veículo');
    expect(h('theft', 'CELULAR/OUTROS/TRANSEUNTE'),
        'Furto de celular a pedestre');
    expect(h('theft', 'MOTO'), 'Furto de moto');
    expect(h('robbery', 'ROUBO'), 'Roubo');
    expect(h('assault', 'LESAO CORPORAL'), 'Lesão corporal');
    expect(h('assault', 'LESAO CORPORAL/VIOLENCIA DOMESTICA'),
        'Lesão corporal (violência doméstica)');
    expect(h('theft', 'EM RESIDENCIA/COM ARROMBAMENTO'),
        'Furto em residência com arrombamento');
    expect(h('robbery', 'AO ESTABELECIMENTO COMERCIAL/OUTROS'),
        'Roubo a estabelecimento comercial');
    expect(h('drugs', 'TRAFICO DE DROGAS'), 'Tráfico de drogas');
  });

  test('other sources', () {
    expect(h('accident', 'Colisão traseira'), 'Colisão traseira');
    expect(h('homicide', null), 'Homicídio');
    expect(h('homicide', 'homicide', pt: false), 'Homicide');
    expect(
        h('homicide',
            'HOMICIDIO QUALIFICADO POR MOTIVO FUTIL, HOMICIDIO SIMPLES'),
        'Homicídio qualificado por motivo fútil');
    expect(h('phone_robbery', 'CELULAR'), 'Roubo de celular');
  });

  test('place names', () {
    final p = OfficialIncidentText.prettyPlaceName;
    expect(p('BELEM'), 'Belém');
    expect(p('UMARIZAL'), 'Umarizal');
    expect(p('TELEGRAFO SEM FIO'), 'Telégrafo sem Fio');
    expect(p('SAO JOAO DO OUTEIRO'), 'São João do Outeiro');
    expect(p('VAL-DE-CANS'), 'Val-de-Cães');
    expect(p('CURIO-UTINGA'), 'Curió-Utinga');
    expect(p('Rio de Janeiro'), 'Rio de Janeiro');
    expect(p('guajará-mirim'), 'Guajará-Mirim');
    expect(p('CONJ. HAB. EULALIA PIRES (COHAB II)'),
        'Conj. Hab. Eulália Pires (COHAB II)');
  });

  test('full text', () {
    final t = OfficialIncidentText.build(
      languageCode: 'pt',
      eventType: 'robbery',
      originalCategory: 'CELULAR/TRANSEUNTE',
      neighborhood: 'UMARIZAL',
      city: 'BELEM',
      state: 'PA',
      occurredAt: DateTime.utc(2026, 11, 14, 22),
      source:
          'Secretaria de Estado de Segurança Pública e Defesa Social do Pará',
      now: now,
    );
    expect(t.headline, 'Roubo de celular a pedestre');
    expect(t.placeAndTime,
        'Umarizal, Belém · 14 de novembro, por volta das 19h');
    expect(t.sourceLine, 'Registro oficial · Fonte: Segup-PA');

    final en = OfficialIncidentText.build(
      languageCode: 'en',
      eventType: 'robbery',
      originalCategory: 'CELULAR/TRANSEUNTE',
      neighborhood: 'UMARIZAL',
      city: 'BELEM',
      state: 'PA',
      occurredAt: DateTime.utc(2026, 11, 14, 22, 35),
      source:
          'Secretaria de Estado de Segurança Pública e Defesa Social do Pará',
      now: now,
    );
    expect(en.placeAndTime, 'Umarizal, Belém · November 14 at 7:35 PM');
    expect(en.sourceLine, 'Official record · Source: Segup-PA');

    // Date-only sources (stored at 00:00 Brasília) show no time.
    final sp = OfficialIncidentText.build(
      languageCode: 'pt',
      eventType: 'homicide',
      originalCategory: null,
      neighborhood: null,
      city: 'S.PAULO',
      state: 'SP',
      occurredAt: DateTime.utc(2025, 10, 2, 3),
      source: 'Secretaria da Seguranca Publica do Estado de Sao Paulo',
      now: now,
    );
    expect(sp.headline, 'Homicídio');
    expect(sp.placeAndTime, 'São Paulo · 2 de outubro de 2025');
  });
}
