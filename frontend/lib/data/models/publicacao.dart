import '../../core/formatos.dart';
import '../../core/texto.dart';

class Destinatario {
  const Destinatario({required this.nome, this.polo = ''});
  final String nome;

  /// "A" ativo, "P" passivo ou vazio.
  final String polo;

  String get poloDescricao => switch (polo) {
        'A' => 'Polo ativo',
        'P' => 'Polo passivo',
        _ => '',
      };

  factory Destinatario.fromJson(Map<String, dynamic> j) => Destinatario(
      nome: j['nome'] as String? ?? '', polo: j['polo'] as String? ?? '');

  Map<String, dynamic> toJson() => {'nome': nome, 'polo': polo};
}

class AdvogadoPublicacao {
  const AdvogadoPublicacao(
      {required this.nome, this.numeroOab = '', this.ufOab = ''});
  final String nome;
  final String numeroOab;
  final String ufOab;

  String get oab => numeroOab.isEmpty ? '' : 'OAB $numeroOab/$ufOab';

  factory AdvogadoPublicacao.fromJson(Map<String, dynamic> j) =>
      AdvogadoPublicacao(
        nome: j['nome'] as String? ?? '',
        numeroOab: j['numero_oab'] as String? ?? '',
        ufOab: j['uf_oab'] as String? ?? '',
      );

  Map<String, dynamic> toJson() =>
      {'nome': nome, 'numero_oab': numeroOab, 'uf_oab': ufOab};
}

class Publicacao {
  const Publicacao({
    required this.id,
    required this.dataDisponibilizacao,
    this.tribunal = '',
    this.tipoComunicacao = '',
    this.orgao = '',
    this.numeroProcesso = '',
    this.numeroProcessoMascara = '',
    this.classe = '',
    this.tipoDocumento = '',
    this.link = '',
    this.texto = '',
    this.textoHtml = '',
    this.destinatarios = const [],
    this.advogados = const [],
    this.lida = false,
    this.favorita = false,
    this.nota = '',
    this.salva = false,
    this.pastas = const [],
  });

  final int id;
  final DateTime dataDisponibilizacao;
  final String tribunal;
  final String tipoComunicacao;
  final String orgao;
  final String numeroProcesso;
  final String numeroProcessoMascara;
  final String classe;
  final String tipoDocumento;
  final String link;
  final String texto;
  final String textoHtml;
  final List<Destinatario> destinatarios;
  final List<AdvogadoPublicacao> advogados;
  final bool lida;
  final bool favorita;
  final String nota;
  final bool salva;

  /// Ids das pastas onde está (docs/API.md). Na interface, [favorita]
  /// aparece como "Salva".
  final List<int> pastas;

  String get processo => numeroProcessoMascara.isNotEmpty
      ? numeroProcessoMascara
      : mascaraProcesso(numeroProcesso);

  /// Título curto para listas: "Intimação · Despacho".
  String get titulo => [tipoComunicacao, tipoDocumento]
      .where((s) => s.isNotEmpty)
      .join(' · ');

  factory Publicacao.fromJson(Map<String, dynamic> j) => Publicacao(
        id: j['id'] as int,
        dataDisponibilizacao: lerDataApi(j['data_disponibilizacao'] as String),
        tribunal: j['tribunal'] as String? ?? '',
        tipoComunicacao: j['tipo_comunicacao'] as String? ?? '',
        orgao: j['orgao'] as String? ?? '',
        numeroProcesso: j['numero_processo'] as String? ?? '',
        numeroProcessoMascara: j['numero_processo_mascara'] as String? ?? '',
        classe: j['classe'] as String? ?? '',
        tipoDocumento: j['tipo_documento'] as String? ?? '',
        link: j['link'] as String? ?? '',
        texto: j['texto'] as String? ?? '',
        textoHtml: j['texto_html'] as String? ?? '',
        destinatarios: [
          for (final d in (j['destinatarios'] as List? ?? const []))
            Destinatario.fromJson(d as Map<String, dynamic>)
        ],
        advogados: [
          for (final a in (j['advogados'] as List? ?? const []))
            AdvogadoPublicacao.fromJson(a as Map<String, dynamic>)
        ],
        lida: j['lida'] as bool? ?? false,
        favorita: j['favorita'] as bool? ?? false,
        nota: j['nota'] as String? ?? '',
        salva: j['salva'] as bool? ?? false,
        pastas: [for (final x in (j['pastas'] as List? ?? const [])) x as int],
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'data_disponibilizacao': dataApi(dataDisponibilizacao),
        'tribunal': tribunal,
        'tipo_comunicacao': tipoComunicacao,
        'orgao': orgao,
        'numero_processo': numeroProcesso,
        'numero_processo_mascara': numeroProcessoMascara,
        'classe': classe,
        'tipo_documento': tipoDocumento,
        'link': link,
        'texto': texto,
        'texto_html': textoHtml,
        'destinatarios': [for (final d in destinatarios) d.toJson()],
        'advogados': [for (final a in advogados) a.toJson()],
        'lida': lida,
        'favorita': favorita,
        'nota': nota,
        'salva': salva,
        'pastas': pastas,
      };

  Publicacao copyWith(
          {bool? lida,
          bool? favorita,
          String? nota,
          bool? salva,
          List<int>? pastas}) =>
      Publicacao(
        id: id,
        dataDisponibilizacao: dataDisponibilizacao,
        tribunal: tribunal,
        tipoComunicacao: tipoComunicacao,
        orgao: orgao,
        numeroProcesso: numeroProcesso,
        numeroProcessoMascara: numeroProcessoMascara,
        classe: classe,
        tipoDocumento: tipoDocumento,
        link: link,
        texto: texto,
        textoHtml: textoHtml,
        destinatarios: destinatarios,
        advogados: advogados,
        lida: lida ?? this.lida,
        favorita: favorita ?? this.favorita,
        nota: nota ?? this.nota,
        salva: salva ?? this.salva,
        pastas: pastas ?? this.pastas,
      );
}
