// Readable text for Brazilian official-statistics incidents
// (BrazilSecurityApi → MapIncident).
//
// Why this exists: the state open-data exports carry no narrative at all —
// only a crime type, a police "especificação" code, a neighbourhood, a city
// and a date/time. Rendering those raw produced lines like
// "CELULAR/TRANSEUNTE in BELEM, PA." This turns the same fields into
// "Roubo de celular a pedestre" / "Umarizal, Belém · 14 de novembro, por
// volta das 19h" without inventing anything the source didn't say.
//
// Strings live here (pt + en, keyed by language code) instead of the ARB
// files because they are a data dictionary for one family of sources, not
// UI copy; anything that isn't 'pt' falls back to English.

class OfficialIncidentText {
  final String headline;
  final String placeAndTime;
  final String sourceLine;

  const OfficialIncidentText({
    required this.headline,
    required this.placeAndTime,
    required this.sourceLine,
  });

  static OfficialIncidentText build({
    required String languageCode,
    required String? eventType,
    required String? originalCategory,
    required String? neighborhood,
    required String? city,
    required String? state,
    required DateTime occurredAt,
    required String? source,
    DateTime? now,
  }) {
    final pt = languageCode == 'pt';
    final headline = buildHeadline(
      pt: pt,
      eventType: eventType,
      originalCategory: originalCategory,
    );

    final place = [
      if (neighborhood != null && neighborhood.trim().isNotEmpty)
        prettyPlaceName(neighborhood),
      if (city != null && city.trim().isNotEmpty) prettyPlaceName(city),
    ];
    // Avoid "Coqueiro Belém, Belém"-style repetition only when they're
    // literally identical.
    if (place.length == 2 && place[0] == place[1]) place.removeAt(1);
    final where = place.join(', ');
    final when = formatWhen(occurredAt, pt: pt, now: now ?? DateTime.now());
    final placeAndTime = [where, when].where((s) => s.isNotEmpty).join(' · ');

    final org = shortSource(source);
    final record = pt ? 'Registro oficial' : 'Official record';
    final sourceLine = org == null
        ? record
        : '$record · ${pt ? 'Fonte' : 'Source'}: $org';

    return OfficialIncidentText(
      headline: headline,
      placeAndTime: placeAndTime,
      sourceLine: sourceLine,
    );
  }

  // ------------------------------------------------------------------
  // Headline
  // ------------------------------------------------------------------

  static String buildHeadline({
    required bool pt,
    required String? eventType,
    required String? originalCategory,
  }) {
    final typeLabel = eventTypeLabel(eventType, pt: pt);
    final raw = originalCategory?.trim() ?? '';
    if (raw.isEmpty || raw == eventType) return typeLabel;

    // Sources that already publish readable, properly-cased categories
    // (PRF: "Colisão traseira", SSP-AL, …) are shown as published.
    if (raw != raw.toUpperCase()) return _capitalize(raw);

    final tokens = raw
        .split('/')
        .map((t) => t.trim())
        .where((t) => t.isNotEmpty)
        .toList();

    String? kind;
    final objects = <String>[];
    final places = <String>[];
    final modifiers = <String>[];
    var recognized = false;

    for (final t in tokens) {
      if (_ignored.contains(t) || RegExp(r'^\d+$').hasMatch(t)) {
        recognized = true;
        continue;
      }
      final k = _kinds[t];
      if (k != null) {
        recognized = true;
        kind ??= pt ? k.$1 : k.$2;
        continue;
      }
      final o = _objects[t];
      if (o != null) {
        recognized = true;
        final v = pt ? o.$1 : o.$2;
        if (!objects.contains(v)) objects.add(v);
        continue;
      }
      final p = _places[t];
      if (p != null) {
        recognized = true;
        final v = pt ? p.$1 : p.$2;
        if (!places.contains(v)) places.add(v);
        continue;
      }
      final m = _modifiers[t];
      if (m != null) {
        recognized = true;
        final v = pt ? m.$1 : m.$2;
        if (!modifiers.contains(v)) modifiers.add(v);
        continue;
      }
    }

    if (!recognized) {
      // Unknown all-caps text (e.g. MS legal descriptions such as
      // "HOMICIDIO QUALIFICADO POR MOTIVO FUTIL, ..."): keep the first
      // clause, sentence-cased, with common accents restored.
      final first = raw.split(',').first.trim();
      return _sentenceCase(first);
    }

    final base = kind ?? typeLabel;
    final buf = StringBuffer(base);
    // The event type can already name the object ("phone_robbery" →
    // "Roubo de celular"); don't repeat it.
    objects.removeWhere((o) => base.toLowerCase().contains(o.toLowerCase()));
    if (objects.isNotEmpty) {
      buf.write(pt ? ' de ' : ' of ');
      buf.write(_joinList(objects, pt: pt));
    }
    for (final p in places) {
      buf.write(' $p');
    }
    for (final m in modifiers) {
      buf.write(' $m');
    }
    return buf.toString();
  }

  static String _joinList(List<String> items, {required bool pt}) {
    if (items.length == 1) return items.first;
    final head = items.sublist(0, items.length - 1).join(', ');
    return '$head ${pt ? 'e' : 'and'} ${items.last}';
  }

  static String eventTypeLabel(String? eventType, {required bool pt}) {
    final l = _eventTypes[eventType];
    if (l != null) return pt ? l.$1 : l.$2;
    return pt ? 'Ocorrência policial' : 'Police report';
  }

  static const Map<String, (String, String)> _eventTypes = {
    'homicide': ('Homicídio', 'Homicide'),
    'attempted_homicide': ('Tentativa de homicídio', 'Attempted homicide'),
    'femicide': ('Feminicídio', 'Femicide'),
    'attempted_femicide': ('Tentativa de feminicídio', 'Attempted femicide'),
    'infanticide': ('Infanticídio', 'Infanticide'),
    'police_intervention':
        ('Morte por intervenção policial', 'Death from police intervention'),
    'assault': ('Agressão', 'Assault'),
    'domestic_violence': ('Violência doméstica', 'Domestic violence'),
    'sexual_violence': ('Violência sexual', 'Sexual violence'),
    'sexual_harassment': ('Assédio sexual', 'Sexual harassment'),
    'kidnapping': ('Sequestro', 'Kidnapping'),
    'extortion': ('Extorsão', 'Extortion'),
    'theft': ('Furto', 'Theft'),
    'robbery': ('Roubo', 'Robbery'),
    'vehicle_theft': ('Furto de veículo', 'Vehicle theft'),
    'vehicle_robbery': ('Roubo de veículo', 'Vehicle robbery'),
    'phone_theft': ('Furto de celular', 'Phone theft'),
    'phone_robbery': ('Roubo de celular', 'Phone robbery'),
    'cargo_robbery': ('Roubo de carga', 'Cargo robbery'),
    'burglary': ('Arrombamento', 'Burglary'),
    'trespass': ('Invasão de domicílio', 'Trespassing'),
    'drugs': ('Tráfico de drogas', 'Drug trafficking'),
    'weapon': ('Porte ilegal de arma', 'Illegal weapon'),
    'disturbance': ('Perturbação da ordem', 'Public disturbance'),
    'defamation': ('Crime contra a honra', 'Defamation'),
    'cybercrime': ('Crime virtual', 'Cybercrime'),
    'hate_speech': ('Crime de ódio', 'Hate crime'),
    'document_suppression':
        ('Supressão de documento', 'Document suppression'),
    'accident': ('Acidente de trânsito', 'Traffic accident'),
    'serious_accident':
        ('Acidente de trânsito com feridos', 'Traffic accident with injuries'),
    'fatal_accident': ('Acidente de trânsito fatal', 'Fatal traffic accident'),
    'fire': ('Incêndio', 'Fire'),
    'emergency': ('Emergência', 'Emergency'),
  };

  // Tokens of the SEGUP-PA "ESPECIFICAÇÃO CRIME" column (and similar
  // all-caps codes elsewhere). Each is (pt, en).

  static const Set<String> _ignored = {
    'OUTROS',
    'OUTRAS ESPECIFICACOES',
    'PREJUDICADO',
    'LEVE',
    'PESADO',
    'ERA DO FATO',
    'POSSIVEL EXCLUDENTE DE ILICITUDE',
  };

  /// Tokens that name the offence itself; the first one found replaces the
  /// generic event-type label.
  static const Map<String, (String, String)> _kinds = {
    'ROUBO': ('Roubo', 'Robbery'),
    'FURTO': ('Furto', 'Theft'),
    'LESAO CORPORAL': ('Lesão corporal', 'Bodily harm'),
    'TRAFICO DE DROGAS': ('Tráfico de drogas', 'Drug trafficking'),
    'HOMICIDIO': ('Homicídio', 'Homicide'),
    'ESTUPRO': ('Estupro', 'Rape'),
    'ESTUPRO DE VULNERAVEL':
        ('Estupro de vulnerável', 'Rape of a vulnerable person'),
    'LINCHAMENTO': ('Linchamento', 'Lynching'),
    'TENTATIVA DE LATROCINIO':
        ('Tentativa de latrocínio', 'Attempted robbery-homicide'),
    'ATROPELAMENTO': ('Atropelamento', 'Pedestrian hit by a vehicle'),
    'QUEDA DE MOTO': ('Queda de moto', 'Motorcycle fall'),
    'CHOQUE COM OBJETO FIXO':
        ('Colisão com objeto fixo', 'Collision with a fixed object'),
    'QUEDA EM RESIDENCIA': ('Queda em residência', 'Fall at a home'),
  };

  static const Map<String, (String, String)> _objects = {
    'CELULAR': ('celular', 'a cell phone'),
    'MOTO': ('moto', 'a motorcycle'),
    'BICICLETA': ('bicicleta', 'a bicycle'),
    'CORDAO': ('cordão', 'a necklace'),
    'CABO': ('cabos', 'cables'),
    'JOIAS': ('joias', 'jewelry'),
    'SEMI JOIAS': ('semijoias', 'costume jewelry'),
    'ALIANCA': ('aliança', 'a ring'),
    'ANEL': ('anel', 'a ring'),
    'PULSEIRA': ('pulseira', 'a bracelet'),
    'DINHEIRO': ('dinheiro', 'cash'),
    'HIDROMETRO': ('hidrômetro', 'a water meter'),
    'MEDIDOR DE ENERGIA': ('medidor de energia', 'a power meter'),
    'ENERGIA ELETRICA': ('energia elétrica', 'electricity'),
    'CARGA': ('carga', 'cargo'),
    'BATERIA': ('bateria', 'a battery'),
    'COMBUSTIVEL': ('combustível', 'fuel'),
    'EMBARCACAO': ('embarcação', 'a boat'),
    'PLACA': ('placa', 'a licence plate'),
    'PLACA SOLAR': ('placa solar', 'a solar panel'),
    'MUNICAO': ('munição', 'ammunition'),
    'INVERSOR': ('inversor', 'an inverter'),
    'ALIMENTOS': ('alimentos', 'food'),
  };

  static const Map<String, (String, String)> _places = {
    'TRANSEUNTE': ('a pedestre', 'from a pedestrian'),
    'EM COLETIVO': ('em ônibus', 'on a bus'),
    'AO COLETIVO': ('a ônibus', 'of a bus'),
    'EM VEICULO': ('em veículo', 'in a vehicle'),
    'EM ESTABELECIMENTO COMERCIAL':
        ('em estabelecimento comercial', 'at a business'),
    'AO ESTABELECIMENTO COMERCIAL':
        ('a estabelecimento comercial', 'of a business'),
    'EM RESIDENCIA': ('em residência', 'at a home'),
    'EM ESTABELECIMENTO PUBLICO': ('em órgão público', 'at a public building'),
    'AO ESTABELECIMENTO PUBLICO': ('a órgão público', 'of a public building'),
    'EM ESTABELECIMENTO DE SAUDE':
        ('em unidade de saúde', 'at a health facility'),
    'AO ESTABELECIMENTO DE SAUDE':
        ('a unidade de saúde', 'of a health facility'),
    'EM ESTABELECIMENTO DE ENSINO': ('em escola', 'at a school'),
    'AO ESTABELECIMENTO DE ENSINO': ('a escola', 'of a school'),
    'EM ESTABELECIMENTO BANCARIO': ('em banco', 'at a bank'),
    'AO ESTABELECIMENTO BANCARIO': ('a banco', 'of a bank'),
    'EM ESTABELECIMENTO RELIGIOSO':
        ('em templo religioso', 'at a place of worship'),
    'AO ESTABELECIMENTO RELIGIOSO':
        ('a templo religioso', 'of a place of worship'),
    'AO ESTABELECIMENTO LOTERICO': ('a casa lotérica', 'of a lottery shop'),
    'EM EMBARCACAO': ('em embarcação', 'on a boat'),
    'EM AERONAVE': ('em aeronave', 'on an aircraft'),
    'PROPRIEDADE AGROPASTORIL': ('em propriedade rural', 'on a farm'),
    'APLICATIVO DE TRANSPORTE':
        ('em aplicativo de transporte', 'on a ride-hailing trip'),
    'APLICATIVO DE ENTREGA':
        ('a entregador de aplicativo', 'from a delivery rider'),
    'MOTORISTA': ('a motorista', 'from a driver'),
    'PASSAGEIRO': ('a passageiro', 'from a passenger'),
    'MOTOTAXI': ('a mototaxista', 'from a motorcycle-taxi driver'),
    'ATLETA': ('a atleta', 'from an athlete'),
  };

  static const Map<String, (String, String)> _modifiers = {
    'COM ARROMBAMENTO': ('com arrombamento', 'with break-in'),
    'MEDIANTE FRAUDE': ('mediante fraude', 'by fraud'),
    'VIOLENCIA DOMESTICA': ('(violência doméstica)', '(domestic violence)'),
    'CRIME VIRTUAL': ('(crime virtual)', '(online)'),
    'REDE SOCIAL': ('via rede social', 'via social media'),
    'MERCADO DIGITAL': ('em comércio online', 'via online marketplace'),
    'PIX': ('via Pix', 'via Pix'),
    'TRANSFERENCIA': ('via transferência', 'via bank transfer'),
    'TRANSFERENCIA BANCARIA': ('via transferência', 'via bank transfer'),
    'CARTAO APROXIMADO':
        ('com cartão por aproximação', 'via contactless card'),
    'SAQUE': ('com saque', 'with a cash withdrawal'),
    'ARMA DE FOGO': ('com arma de fogo', 'with a firearm'),
    'RESTRICAO DE LIBERDADE':
        ('com restrição de liberdade', 'with the victim held'),
    'COM LESAO': ('com lesão', 'with injury'),
    'CARACTERISTICA DE EXECUCAO':
        ('com características de execução', 'execution-style'),
    'MENOR': ('contra menor', 'against a minor'),
    'IDOSO(A)': ('contra idoso', 'against an elderly person'),
    'PESSOA COM DEFICIENCIA':
        ('contra pessoa com deficiência', 'against a person with a disability'),
    'LGBTFOBIA': ('(LGBTfobia)', '(anti-LGBT)'),
    'DOPADO(A)': ('com vítima dopada', 'victim drugged'),
    'ALCOOLIZADO(A)': ('com vítima alcoolizada', 'victim intoxicated'),
    'CONTO DO PACO': ('(golpe)', '(scam)'),
  };

  // ------------------------------------------------------------------
  // Place names
  // ------------------------------------------------------------------

  /// "TELEGRAFO SEM FIO" → "Telégrafo sem Fio", "BELEM" → "Belém".
  /// Leaves already mixed-case names ("Rio de Janeiro") untouched.
  static String prettyPlaceName(String raw) {
    final s = raw.trim();
    if (s.isEmpty || s != s.toUpperCase()) {
      // Mixed or lower case ("guajará-mirim"): just fix fully-lowercase.
      if (s.isNotEmpty && s == s.toLowerCase()) return _titleCase(s);
      return s;
    }
    final special = _specialPlaces[s];
    if (special != null) return special;
    return _titleCase(s);
  }

  static const Map<String, String> _specialPlaces = {
    'S.PAULO': 'São Paulo',
    'VAL-DE-CANS': 'Val-de-Cães',
  };

  static const Set<String> _smallWords = {
    'de', 'da', 'do', 'das', 'dos', 'e', 'sem', 'em', 'a', 'o',
  };

  static final RegExp _roman = RegExp(r'^(I|II|III|IV|V|VI|VII|VIII|IX|X)$');

  static String _titleCase(String s) {
    final words = s.toLowerCase().split(' ');
    final out = <String>[];
    for (var i = 0; i < words.length; i++) {
      final w = words[i];
      if (w.isEmpty) continue;
      // Hyphenated parts and parenthesised words are cased piecewise.
      out.add(w.split('-').map((part) {
        final lead = part.startsWith('(') ? '(' : '';
        final trail = part.endsWith(')') ? ')' : '';
        var core = part.substring(lead.length, part.length - trail.length);
        if (_roman.hasMatch(core.toUpperCase()) && core.length > 1) {
          core = core.toUpperCase();
        } else if (core == 'cohab') {
          core = 'COHAB';
        } else {
          core = _accent(core);
          if (!(i > 0 && _smallWords.contains(core))) {
            core = core.isEmpty
                ? core
                : core[0].toUpperCase() + core.substring(1);
          }
        }
        return '$lead$core$trail';
      }).join('-'));
    }
    return out.join(' ');
  }

  static String _sentenceCase(String s) {
    final words = s.toLowerCase().split(RegExp(r'\s+')).map(_accent).toList();
    final joined = words.join(' ');
    return _capitalize(joined);
  }

  static String _capitalize(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  /// Restores accents the all-caps exports drop, for common words only —
  /// a wrong guess is worse than a missing accent, so unknown words pass
  /// through unchanged.
  static String _accent(String lower) => _accents[lower] ?? lower;

  static const Map<String, String> _accents = {
    // Places
    'belem': 'belém', 'sao': 'são', 'joao': 'joão', 'jose': 'josé',
    'nazare': 'nazaré', 'guama': 'guamá', 'telegrafo': 'telégrafo',
    'cremacao': 'cremação', 'mangueirao': 'mangueirão', 'tapana': 'tapanã',
    'bengui': 'benguí', 'agua': 'água', 'aguas': 'águas', 'curio': 'curió',
    'fatima': 'fátima', 'guajara': 'guajará', 'chapeu': 'chapéu',
    'brasilia': 'brasília', 'baia': 'baía', 'paraiso': 'paraíso',
    'maracaja': 'maracajá', 'conceicao': 'conceição', 'maraba': 'marabá',
    'santarem': 'santarém', 'varzea': 'várzea', 'cuiaba': 'cuiabá',
    'goiania': 'goiânia', 'vitoria': 'vitória', 'maceio': 'maceió',
    'luis': 'luís', 'jatiuca': 'jatiúca', 'parauapebas': 'parauapebas',
    'icoaraci': 'icoaraci', 'eulalia': 'eulália', 'conj.': 'conj.',
    'hab.': 'hab.', 'jardim': 'jardim', 'vila': 'vila', 'pintolandia':
        'pintolândia', 'sidrolandia': 'sidrolândia', 'rondonopolis':
        'rondonópolis', 'petropolis': 'petrópolis', 'florianopolis':
        'florianópolis', 'antonio': 'antônio', 'sebastiao': 'sebastião',
    'cristovao': 'cristóvão', 'gonçalo': 'gonçalo', 'goncalo': 'gonçalo',
    'niteroi': 'niterói', 'macapa': 'macapá', 'jacarepagua': 'jacarepaguá',
    // Offences (MS/RO legal text)
    'homicidio': 'homicídio', 'lesao': 'lesão', 'trafico': 'tráfico',
    'violencia': 'violência', 'domestica': 'doméstica',
    'feminicidio': 'feminicídio', 'traicao': 'traição',
    'latrocinio': 'latrocínio', 'perturbacao': 'perturbação',
    'futil': 'fútil', 'vulneravel': 'vulnerável', 'ameaca': 'ameaça',
    'injuria': 'injúria', 'calunia': 'calúnia', 'difamacao': 'difamação',
    'extorsao': 'extorsão', 'receptacao': 'receptação',
    'apropriacao': 'apropriação', 'indebita': 'indébita',
    'dissimulacao': 'dissimulação', 'protecao': 'proteção',
    'urgencia': 'urgência', 'mediante': 'mediante',
  };

  // ------------------------------------------------------------------
  // Date / time
  // ------------------------------------------------------------------

  /// Brazilian sources are stored at Brasília time (UTC−3; Brazil has no
  /// DST). Shown in that zone so a Belém robbery at 19h reads 19h for a
  /// viewer anywhere. Midnight exactly means the source only had a date.
  static String formatWhen(DateTime occurredAt,
      {required bool pt, required DateTime now}) {
    final t = occurredAt.toUtc().subtract(const Duration(hours: 3));
    final nowBr = now.toUtc().subtract(const Duration(hours: 3));
    final showYear = t.year != nowBr.year;
    final hasTime = !(t.hour == 0 && t.minute == 0);

    if (pt) {
      final date =
          '${t.day} de ${_ptMonths[t.month - 1]}${showYear ? ' de ${t.year}' : ''}';
      if (!hasTime) return date;
      if (t.minute == 0) return '$date, por volta das ${t.hour}h';
      return '$date, às ${t.hour}h${t.minute.toString().padLeft(2, '0')}';
    } else {
      final date =
          '${_enMonths[t.month - 1]} ${t.day}${showYear ? ', ${t.year}' : ''}';
      if (!hasTime) return date;
      final h12 = t.hour % 12 == 0 ? 12 : t.hour % 12;
      final ampm = t.hour < 12 ? 'AM' : 'PM';
      if (t.minute == 0) return '$date, around $h12 $ampm';
      return '$date at $h12:${t.minute.toString().padLeft(2, '0')} $ampm';
    }
  }

  static const _ptMonths = [
    'janeiro', 'fevereiro', 'março', 'abril', 'maio', 'junho', 'julho',
    'agosto', 'setembro', 'outubro', 'novembro', 'dezembro',
  ];
  static const _enMonths = [
    'January', 'February', 'March', 'April', 'May', 'June', 'July',
    'August', 'September', 'October', 'November', 'December',
  ];

  // ------------------------------------------------------------------
  // Source
  // ------------------------------------------------------------------

  static String? shortSource(String? org) {
    if (org == null || org.trim().isEmpty) return null;
    return _sourceAcronyms[org.trim()] ?? org.trim();
  }

  static const Map<String, String> _sourceAcronyms = {
    'Secretaria de Estado de Segurança Pública e Defesa Social do Pará':
        'Segup-PA',
    'Secretaria de Defesa Social de Pernambuco': 'SDS-PE',
    'Secretaria da Seguranca Publica do Estado de Sao Paulo': 'SSP-SP',
    'Instituto de Segurança Pública do Rio de Janeiro': 'ISP-RJ',
    'Secretaria de Estado de Segurança Pública de Mato Grosso': 'Sesp-MT',
    'Secretaria de Estado de Justiça e Segurança Pública de Mato Grosso do Sul':
        'Sejusp-MS',
    'Secretaria de Estado de Justiça e Segurança Pública de Minas Gerais':
        'Sejusp-MG',
    'Secretaria da Segurança Pública do Rio Grande do Sul': 'SSP-RS',
    'Secretaria de Estado da Segurança Pública do Espírito Santo': 'Sesp-ES',
    'Secretaria de Estado do Planejamento, Orçamento e Gestão de Rondônia':
        'Sepog-RO',
    'Polícia Civil do Estado de Roraima': 'Polícia Civil-RR',
    'Secretaria de Estado de Segurança Pública e Paz Social do Distrito Federal':
        'SSP-DF',
    'Secretaria de Estado da Segurança Pública de Alagoas': 'SSP-AL',
    'Secretaria de Estado de Segurança Pública do Maranhão': 'SSP-MA',
    'Polícia Rodoviária Federal': 'PRF',
    'Ministério da Justiça e Segurança Pública': 'MJSP',
    'Fórum Brasileiro de Segurança Pública': 'FBSP',
  };
}
