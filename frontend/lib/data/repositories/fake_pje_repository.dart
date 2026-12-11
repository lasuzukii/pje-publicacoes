import 'dart:math';
import 'dart:typed_data';

import '../../core/erros.dart';
import '../../core/formatos.dart';
import '../../core/texto.dart';
import '../filtro_local.dart';
import '../models/filtros.dart';
import '../models/pasta.dart';
import '../models/perfil.dart';
import '../models/publicacao.dart';
import '../models/respostas.dart';
import 'pje_repository.dart';

class _Vinculo {
  bool lida = false;
  bool favorita = false;
  String nota = '';
  final Set<int> pastas = {};
  final List<(Anexo, Uint8List)> anexos = [];
}

class _PerfilFake {
  _PerfilFake(this.dados);
  Perfil dados;
  final Map<int, _Vinculo> vinculos = {};
  final Map<String, DateTime> resumosEnviados = {};
  final Map<int, Pasta> pastas = {};
}

/// Repositório em memória que imita o backend (mesmas regras e erros do
/// contrato). Usado no **modo demonstração** e nos **testes**.
///
/// - [atraso]: espera artificial em cada chamada (deixa a demonstração
///   realista; nos testes fica zero).
/// - [simularErro]: devolve um erro para a operação informada (ex.:
///   `'listarPublicacoes'`), para testar telas de erro.
class FakePjeRepository implements PjeRepository {
  FakePjeRepository({
    DateTime? hoje,
    this.atraso = Duration.zero,
    bool comPerfil = true,
    this.simularErro,
  }) : hoje = soData(hoje ?? DateTime.now()) {
    _gerarUniverso();
    if (comPerfil) {
      final p = _novoPerfil(
        const PerfilEntrada(
          nome: 'Maria Souza',
          oabNumero: '123456',
          oabUf: 'SP',
          email: 'maria@exemplo.com',
        ),
      );
      // Tudo dos últimos 30 dias já está salvo, menos as que "chegaram
      // atrasadas" (aparecem ao tocar em Atualizar).
      _vincular(p, dias: 30, exceto: _atrasadas);
      final rnd = Random(3);
      for (final e in p.vinculos.entries) {
        final pub = _universo[e.key]!;
        if (soData(pub.dataDisponibilizacao) != this.hoje) {
          e.value.lida = rnd.nextDouble() < 0.7;
        }
      }
      // Nada vem salvo: só as pastas prontas, vazias.
      final primeira = p.vinculos.entries.firstWhere(
        (e) => soData(_universo[e.key]!.dataDisponibilizacao) == this.hoje,
      );
      primeira.value.lida = true;
      p.dados = p.dados.copyWith(
        ultimaSincronizacao: this.hoje.add(const Duration(hours: 7)),
      );
    }
  }

  final DateTime hoje;
  final Duration atraso;
  ApiException? Function(String operacao)? simularErro;

  /// Quantas vezes cada operação foi chamada (útil nos testes).
  final Map<String, int> chamadas = {};

  final Map<int, Publicacao> _universo = {};
  final Set<int> _atrasadas = {};
  final Map<int, _PerfilFake> _perfis = {};
  int _proximoPerfil = 1;
  int _proximaPasta = 1;
  int _proximoAnexo = 1;

  /// E-mails encaminhados (para os testes): (para, id da publicação).
  final List<(String, int)> encaminhados = [];

  // ---------------------------------------------------------------- dados

  static const _advogadaDemo = AdvogadoPublicacao(
    nome: 'MARIA SOUZA',
    numeroOab: '123456',
    ufOab: 'SP',
  );
  static const _outrosAdvogados = [
    AdvogadoPublicacao(nome: 'CARLOS PEREIRA', numeroOab: '98765', ufOab: 'RJ'),
    AdvogadoPublicacao(nome: 'FERNANDA LIMA', numeroOab: '55443', ufOab: 'MG'),
    AdvogadoPublicacao(nome: 'ROBERTO NUNES', numeroOab: '20202', ufOab: 'SP'),
  ];
  static const _tribunais = {
    'TJSP': (
      '8.26',
      [
        '1ª Vara Cível do Foro Central',
        '3ª Vara da Família e Sucessões',
        '2ª Vara Empresarial',
      ],
    ),
    'TJRJ': ('8.19', ['5ª Vara Cível da Capital', '1º Juizado Especial Cível']),
    'TRF3': ('4.03', ['1ª Vara Federal de São Paulo', '6ª Turma']),
    'TRT2': ('5.02', ['10ª Vara do Trabalho de São Paulo', '4ª Turma']),
    'TJMG': ('8.13', ['2ª Vara Cível de Belo Horizonte']),
    'TJPR': ('8.16', ['Vara da Fazenda Pública de Curitiba']),
  };
  static const _classes = [
    'PROCEDIMENTO COMUM CÍVEL', 'EXECUÇÃO DE TÍTULO EXTRAJUDICIAL', //
    'CUMPRIMENTO DE SENTENÇA', 'AÇÃO TRABALHISTA - RITO ORDINÁRIO',
    'MANDADO DE SEGURANÇA', 'DIVÓRCIO LITIGIOSO', 'APELAÇÃO CÍVEL',
  ];
  static const _partes = [
    'JOÃO DA SILVA', 'ANA PAULA OLIVEIRA', 'BANCO EXEMPLO S.A.', //
    'CONSTRUTORA HORIZONTE LTDA', 'JOSÉ CARLOS DE SOUZA',
    'MUNICÍPIO DE SÃO PAULO', 'EMPRESA DE ENERGIA ALFA S.A.',
    'PEDRO HENRIQUE ALMEIDA', 'LÚCIA FERREIRA', 'SEGURADORA BETA S.A.',
  ];
  static const _modelos = [
    (
      'Intimação',
      'Despacho',
      'Fica a parte autora intimada, por seu advogado, para se manifestar sobre a contestação no prazo de 15 (quinze) dias.',
    ),
    (
      'Intimação',
      'Decisão',
      'Vistos. Presentes os requisitos legais, defiro a tutela de urgência requerida para determinar que a parte ré se abstenha de incluir o nome de {A} nos cadastros de inadimplentes, sob pena de multa diária de R\$ 500,00. Intimem-se.',
    ),
    (
      'Intimação',
      'Ato ordinatório',
      'Designo audiência de conciliação para o dia {D}, às 14h00, a ser realizada por videoconferência. Ficam as partes intimadas na pessoa de seus advogados.',
    ),
    (
      'Intimação',
      'Despacho',
      'Intime-se a parte executada, {B}, para pagamento do débito no prazo de 15 (quinze) dias, sob pena de multa de 10% e honorários de 10%.',
    ),
    (
      'Intimação',
      'Sentença',
      'Ante o exposto, JULGO PROCEDENTE o pedido formulado por {A} em face de {B}, para condenar a ré ao pagamento de indenização por danos morais. Custas pela ré. P.R.I.',
    ),
    (
      'Intimação',
      'Acórdão',
      'Acordam os desembargadores, por unanimidade, em negar provimento ao recurso, mantida a sentença por seus próprios fundamentos.',
    ),
    (
      'Intimação',
      'Despacho',
      'Manifeste-se a parte autora sobre o laudo pericial juntado aos autos, no prazo de 15 (quinze) dias.',
    ),
    (
      'Citação',
      'Despacho',
      'Cite-se a parte ré, {B}, para, querendo, apresentar contestação no prazo legal.',
    ),
    (
      'Edital',
      'Edital',
      'EDITAL DE INTIMAÇÃO com prazo de 20 dias. Faz saber a {B}, em lugar incerto, que fica intimada do bloqueio de valores realizado nos autos.',
    ),
    (
      'Intimação',
      'Ato ordinatório',
      'Ficam as partes intimadas do retorno dos autos do Tribunal. Requeiram o que de direito no prazo de 5 (cinco) dias.',
    ),
  ];

  void _gerarUniverso() {
    final rnd = Random(42);
    var id = 456789000;
    Publicacao gerar(DateTime data, AdvogadoPublicacao adv, {int? modelo}) {
      final trib = _tribunais.keys.elementAt(rnd.nextInt(_tribunais.length));
      final (segmento, orgaos) = _tribunais[trib]!;
      final (tipo, doc, base) =
          _modelos[modelo ?? rnd.nextInt(_modelos.length)];
      final a = _partes[rnd.nextInt(_partes.length)];
      var b = _partes[rnd.nextInt(_partes.length)];
      if (b == a) b = _partes[(_partes.indexOf(a) + 1) % _partes.length];
      final texto = base
          .replaceAll('{A}', a)
          .replaceAll('{B}', b)
          .replaceAll(
            '{D}',
            dataCurta(data.add(Duration(days: 20 + rnd.nextInt(30)))),
          );
      final seq = (1000000 + rnd.nextInt(8999999)).toString();
      final dv = (10 + rnd.nextInt(89)).toString();
      final ano = (data.year - rnd.nextInt(3)).toString();
      final origem = (100 + rnd.nextInt(899)).toString().padLeft(4, '0');
      final numero = '$seq$dv$ano${segmento.replaceAll('.', '')}$origem';
      id++;
      return Publicacao(
        id: id,
        dataDisponibilizacao: data,
        tribunal: trib,
        tipoComunicacao: tipo,
        orgao: orgaos[rnd.nextInt(orgaos.length)],
        numeroProcesso: numero,
        numeroProcessoMascara: mascaraProcesso(numero),
        classe: _classes[rnd.nextInt(_classes.length)],
        tipoDocumento: doc,
        link: 'https://comunica.pje.jus.br/consulta?numeroProcesso=$numero',
        texto: texto,
        textoHtml: '<p>$texto</p>',
        destinatarios: [
          Destinatario(nome: a, polo: 'A'),
          Destinatario(nome: b, polo: 'P'),
        ],
        advogados: [adv],
      );
    }

    void add(Publicacao p) => _universo[p.id] = p;

    // Hoje: 3 já salvas + 2 que entram ao atualizar.
    for (var i = 0; i < 3; i++) {
      add(gerar(hoje, _advogadaDemo, modelo: i + 1));
    }
    for (var i = 0; i < 2; i++) {
      final p = gerar(hoje, _advogadaDemo, modelo: 7 + i);
      add(p);
      _atrasadas.add(p.id);
    }
    // Últimos 40 dias (dias úteis): ~1,5 por dia para a advogada da demo.
    for (var d = 1; d <= 40; d++) {
      final data = hoje.subtract(Duration(days: d));
      if (data.weekday >= DateTime.saturday) continue;
      final n = rnd.nextInt(3);
      for (var i = 0; i < n; i++) {
        add(gerar(data, _advogadaDemo));
      }
      if (rnd.nextBool()) {
        add(
          gerar(data, _outrosAdvogados[rnd.nextInt(_outrosAdvogados.length)]),
        );
      }
    }
  }

  _PerfilFake _novoPerfil(PerfilEntrada e) {
    final id = _proximoPerfil++;
    final p = _PerfilFake(
      Perfil(
        id: id,
        nome: e.nome.trim(),
        oabNumero: e.oabNumero,
        oabUf: e.oabNumero.isEmpty ? '' : e.oabUf,
        email: e.email.trim(),
        receberEmail: e.receberEmail,
        estagiario: e.estagiario,
        resumoHora: e.resumoHora,
        criadoEm: DateTime.now(),
      ),
    );
    for (final (nome, cor) in pastasProntas) {
      final x = Pasta(id: _proximaPasta++, nome: nome, cor: cor);
      p.pastas[x.id] = x;
    }
    _perfis[id] = p;
    return p;
  }

  /// Pastas que todo perfil novo já ganha (servem de etiqueta).
  static const pastasProntas = [
    ('Audiência', '#E53935'),
    ('Citação', '#FB8C00'),
    ('Intimação', '#1E88E5'),
    ('Notificação', '#43A047'),
    ('Edital', '#8E24AA'),
    ('Sentença', '#6D4C41'),
    ('Decisão', '#FDD835'),
    ('Despacho', '#546E7A'),
  ];

  bool _ehDoPerfil(Perfil perfil, Publicacao pub) {
    final nome = normalizar(perfil.nome);
    return pub.advogados.any(
      (a) =>
          (perfil.oabNumero.isNotEmpty &&
              a.numeroOab == perfil.oabNumero &&
              a.ufOab == perfil.oabUf) ||
          normalizar(a.nome) == nome,
    );
  }

  int _vincular(
    _PerfilFake p, {
    required int dias,
    Set<int> exceto = const {},
  }) {
    final inicio = hoje.subtract(Duration(days: dias - 1));
    var novas = 0;
    for (final pub in _universo.values) {
      if (exceto.contains(pub.id)) continue;
      if (pub.dataDisponibilizacao.isBefore(inicio)) continue;
      if (!_ehDoPerfil(p.dados, pub)) continue;
      if (p.vinculos.containsKey(pub.id)) continue;
      p.vinculos[pub.id] = _Vinculo();
      novas++;
    }
    return novas;
  }

  _PerfilFake _perfil(int id) =>
      _perfis[id] ??
      (throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      ));

  Perfil _comContagem(_PerfilFake p) => p.dados.copyWith(
    total: p.vinculos.length,
    naoLidas: p.vinculos.values.where((v) => !v.lida).length,
  );

  Publicacao _comVinculo(Publicacao pub, _PerfilFake? p) {
    final v = p?.vinculos[pub.id];
    if (v == null) return pub.copyWith(salva: false);
    return pub.copyWith(
      lida: v.lida,
      favorita: v.favorita,
      nota: v.nota,
      salva: true,
      pastas: v.pastas.toList()..sort(),
      anexos: [for (final (a, _) in v.anexos) a],
    );
  }

  static ApiException _invalido(String msg) =>
      ApiException(CodigosErro.parametrosInvalidos, msg, status: 422);

  Future<T> _executar<T>(String op, T Function() acao) async {
    chamadas[op] = (chamadas[op] ?? 0) + 1;
    if (atraso > Duration.zero) await Future<void>.delayed(atraso);
    final erro = simularErro?.call(op);
    if (erro != null) throw erro;
    return acao();
  }

  // ------------------------------------------------------------ contrato

  @override
  Future<Saude> saude({bool verificarPje = false}) => _executar(
    'saude',
    () => Saude(
      versao: '1.0.0 (demonstração)',
      horaServidor: DateTime.now(),
      fuso: 'America/Sao_Paulo',
      emailAtivo: true,
      pjeAlcancavel: verificarPje ? true : null,
      pjeMensagem: verificarPje ? 'OK' : null,
    ),
  );

  @override
  Future<List<Perfil>> listarPerfis() => _executar(
    'listarPerfis',
    () => [for (final p in _perfis.values) _comContagem(p)],
  );

  @override
  Future<Perfil> obterPerfil(int id) =>
      _executar('obterPerfil', () => _comContagem(_perfil(id)));

  @override
  Future<Perfil> criarPerfil(
    PerfilEntrada entrada, {
    bool sincronizar = true,
  }) => _executar('criarPerfil', () {
    final erro = entrada.validar();
    if (erro != null) throw _invalido(erro);
    final p = _novoPerfil(entrada);
    if (sincronizar) {
      _vincular(p, dias: 30);
      p.dados = p.dados.copyWith(ultimaSincronizacao: DateTime.now());
    }
    return _comContagem(p);
  });

  @override
  Future<Perfil> atualizarPerfil(int id, PerfilEntrada entrada) =>
      _executar('atualizarPerfil', () {
        final erro = entrada.validar();
        if (erro != null) throw _invalido(erro);
        final p = _perfil(id);
        p.dados = p.dados.copyWith(
          nome: entrada.nome.trim(),
          oabNumero: entrada.oabNumero,
          oabUf: entrada.oabNumero.isEmpty ? '' : entrada.oabUf,
          email: entrada.email.trim(),
          receberEmail: entrada.receberEmail,
          estagiario: entrada.estagiario,
          resumoHora: entrada.resumoHora,
        );
        return _comContagem(p);
      });

  @override
  Future<void> excluirPerfil(int id) => _executar('excluirPerfil', () {
    _perfil(id);
    _perfis.remove(id);
  });

  @override
  Future<Sincronizacao> sincronizar(int perfilId, {int dias = 30}) => _executar(
    'sincronizar',
    () {
      if (dias < 1 || dias > 90) {
        throw _invalido('O período deve ser de 1 a 90 dias.');
      }
      final p = _perfil(perfilId);
      final antes = p.vinculos.length;
      final novas = _vincular(p, dias: dias);
      p.dados = p.dados.copyWith(ultimaSincronizacao: DateTime.now());
      final inicio = hoje.subtract(Duration(days: dias - 1));
      final encontradas = p.vinculos.keys
          .where((id) => !_universo[id]!.dataDisponibilizacao.isBefore(inicio))
          .length;
      assert(p.vinculos.length == antes + novas);
      return Sincronizacao(
        encontradas: encontradas,
        novas: novas,
        inicio: inicio,
        fim: hoje,
      );
    },
  );

  @override
  Future<Pagina> listarPublicacoes(
    int perfilId,
    FiltroPublicacoes f, {
    int pagina = 1,
    int itensPorPagina = 20,
  }) => _executar('listarPublicacoes', () {
    if (f.inicio != null && f.fim != null && f.inicio!.isAfter(f.fim!)) {
      throw _invalido('A data inicial deve ser antes da final.');
    }
    final p = _perfil(perfilId);
    return filtrarEPaginar(
      [for (final id in p.vinculos.keys) _comVinculo(_universo[id]!, p)],
      f,
      pagina: pagina,
      itensPorPagina: itensPorPagina,
    );
  });

  @override
  Future<Publicacao> obterPublicacao(int perfilId, int publicacaoId) =>
      _executar('obterPublicacao', () {
        final p = _perfil(perfilId);
        final pub = _universo[publicacaoId];
        if (pub == null || !p.vinculos.containsKey(publicacaoId)) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
        return _comVinculo(pub, p);
      });

  @override
  Future<Publicacao> atualizarPublicacao(
    int perfilId,
    int publicacaoId, {
    bool? lida,
    bool? favorita,
    String? nota,
  }) => _executar('atualizarPublicacao', () {
    final p = _perfil(perfilId);
    final v = p.vinculos[publicacaoId];
    if (v == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (lida != null) v.lida = lida;
    if (favorita != null) v.favorita = favorita;
    if (favorita == false) v.pastas.clear();
    if (nota != null) v.nota = nota;
    return _comVinculo(_universo[publicacaoId]!, p);
  });

  @override
  Future<Publicacao> salvarPublicacao(int perfilId, int publicacaoId) =>
      _executar('salvarPublicacao', () {
        final p = _perfil(perfilId);
        final pub = _universo[publicacaoId];
        if (pub == null) {
          throw const ApiException(
            CodigosErro.naoEncontrado,
            MensagensErro.naoEncontrado,
            status: 404,
          );
        }
        p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
        return _comVinculo(pub, p);
      });

  @override
  Future<int> marcarTodasLidas(int perfilId, {DateTime? data}) =>
      _executar('marcarTodasLidas', () {
        final p = _perfil(perfilId);
        var n = 0;
        for (final e in p.vinculos.entries) {
          if (data != null &&
              soData(_universo[e.key]!.dataDisponibilizacao) != soData(data)) {
            continue;
          }
          if (!e.value.lida) {
            e.value.lida = true;
            n++;
          }
        }
        return n;
      });

  Pasta _comTotal(_PerfilFake p, Pasta x) => x.copyWith(
    total: p.vinculos.values.where((v) => v.pastas.contains(x.id)).length,
  );

  void _validarNomePasta(_PerfilFake p, String nome, {int? exceto}) {
    if (nome.trim().isEmpty) throw _invalido('Informe o nome da pasta.');
    final n = normalizar(nome.trim());
    if (p.pastas.values.any((x) => x.id != exceto && normalizar(x.nome) == n)) {
      throw _invalido('Já existe uma pasta com esse nome.');
    }
  }

  Pasta _pasta(_PerfilFake p, int id) =>
      p.pastas[id] ??
      (throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      ));

  @override
  Future<Publicacao> definirPastas(
    int perfilId,
    int publicacaoId,
    List<int> pastas,
  ) => _executar('definirPastas', () {
    final p = _perfil(perfilId);
    final pub = _universo[publicacaoId];
    if (pub == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    for (final id in pastas) {
      _pasta(p, id);
    }
    final v = p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    v.pastas
      ..clear()
      ..addAll(pastas);
    if (pastas.isNotEmpty) v.favorita = true;
    return _comVinculo(pub, p);
  });

  @override
  Future<List<Pasta>> listarPastas(int perfilId) =>
      _executar('listarPastas', () {
        final p = _perfil(perfilId);
        return [for (final x in p.pastas.values) _comTotal(p, x)]
          ..sort((a, b) => normalizar(a.nome).compareTo(normalizar(b.nome)));
      });

  @override
  Future<Pasta> criarPasta(int perfilId, String nome, {String cor = ''}) =>
      _executar('criarPasta', () {
        final p = _perfil(perfilId);
        _validarNomePasta(p, nome);
        final x = Pasta(
          id: _proximaPasta++,
          nome: nome.trim(),
          cor: cor,
          criadoEm: DateTime.now(),
        );
        p.pastas[x.id] = x;
        return x;
      });

  @override
  Future<Pasta> atualizarPasta(
    int perfilId,
    int pastaId, {
    required String nome,
    String cor = '',
  }) => _executar('atualizarPasta', () {
    final p = _perfil(perfilId);
    final x = _pasta(p, pastaId);
    _validarNomePasta(p, nome, exceto: pastaId);
    return _comTotal(
      p,
      p.pastas[pastaId] = x.copyWith(nome: nome.trim(), cor: cor),
    );
  });

  @override
  Future<void> excluirPasta(int perfilId, int pastaId) =>
      _executar('excluirPasta', () {
        final p = _perfil(perfilId);
        _pasta(p, pastaId);
        p.pastas.remove(pastaId);
        for (final v in p.vinculos.values) {
          v.pastas.remove(pastaId);
        }
      });

  /// E-mails "enviados" pelo teste (para os testes conferirem).
  final List<String> emailsDeTeste = [];

  @override
  Future<void> enviarEmailTeste(String para) =>
      _executar('enviarEmailTeste', () {
        if (!para.contains('@')) throw _invalido('E-mail inválido.');
        emailsDeTeste.add(para);
      });

  Resumo _montarResumo(_PerfilFake p, DateTime? data) {
    final dia = soData(data ?? hoje);
    final pubs = [
      for (final id in p.vinculos.keys)
        if (soData(_universo[id]!.dataDisponibilizacao) == dia)
          _comVinculo(_universo[id]!, p),
    ]..sort(ordenarPublicacoes);
    return Resumo(
      perfilId: p.dados.id,
      data: dia,
      total: pubs.length,
      novas: pubs.where((x) => !x.lida).length,
      geradoEm: dia.add(const Duration(hours: 7)),
      enviadoEmailEm: p.resumosEnviados[dataApi(dia)],
      publicacoes: pubs,
    );
  }

  @override
  Future<Resumo> resumo(int perfilId, {DateTime? data}) =>
      _executar('resumo', () => _montarResumo(_perfil(perfilId), data));

  @override
  Future<Resumo> enviarResumo(int perfilId, {DateTime? data}) => _executar(
    'enviarResumo',
    () {
      final p = _perfil(perfilId);
      if (p.dados.email.isEmpty) {
        throw _invalido('Cadastre um e-mail no perfil para receber o resumo.');
      }
      p.resumosEnviados[dataApi(soData(data ?? hoje))] = DateTime.now();
      return _montarResumo(p, data);
    },
  );

  @override
  Future<Pagina> buscarNoPje(FiltroBusca f, {int? perfilId, int pagina = 1}) =>
      _executar('buscarNoPje', () {
        final erro = f.validar();
        if (erro != null) throw _invalido(erro);
        final p = perfilId == null ? null : _perfil(perfilId);
        // Mesmos padrões do servidor (app/services/busca.py).
        var inicio = f.inicio == null ? null : soData(f.inicio!);
        var fim = f.fim == null ? null : soData(f.fim!);
        if (inicio == null && fim == null) {
          fim = hoje;
          inicio = hoje.subtract(const Duration(days: 29));
        } else if (fim == null) {
          final limite = inicio!.add(
            const Duration(days: FiltroBusca.maxDiasSemFiltro - 1),
          );
          fim = limite.isAfter(hoje) ? hoje : limite;
        } else {
          inicio ??= fim.subtract(const Duration(days: 29));
        }
        final de = inicio, ate = fim;
        final nome = normalizar(f.nome.trim());
        final parte = normalizar(f.parte.trim());
        final processo = somenteDigitos(f.processo);
        final texto = normalizar(f.texto.trim());
        final lista =
            _universo.values
                .where((pub) {
                  if (pub.dataDisponibilizacao.isBefore(de) ||
                      pub.dataDisponibilizacao.isAfter(ate)) {
                    return false;
                  }
                  if (nome.isNotEmpty &&
                      !pub.advogados.any(
                        (a) => normalizar(a.nome).contains(nome),
                      )) {
                    return false;
                  }
                  if (f.oab.trim().isNotEmpty &&
                      !pub.advogados.any(
                        (a) =>
                            a.numeroOab == somenteDigitos(f.oab) &&
                            (f.uf.isEmpty || a.ufOab == f.uf),
                      )) {
                    return false;
                  }
                  if (parte.isNotEmpty &&
                      !pub.destinatarios.any(
                        (d) => normalizar(d.nome).contains(parte),
                      )) {
                    return false;
                  }
                  if (processo.isNotEmpty &&
                      !pub.numeroProcesso.contains(processo)) {
                    return false;
                  }
                  if (f.tribunal.isNotEmpty &&
                      pub.tribunal.toUpperCase() != f.tribunal.toUpperCase()) {
                    return false;
                  }
                  if (texto.isNotEmpty &&
                      !normalizar(pub.texto).contains(texto)) {
                    return false;
                  }
                  return true;
                })
                .map((pub) => _comVinculo(pub, p))
                .toList()
              ..sort(ordenarPublicacoes);
        // Só período: o PJe devolve no máximo 5 por página.
        return paginar(lista, pagina, f.temFiltro ? 100 : 5);
      });

  static const tamanhoMaximoAnexo = 10 * 1024 * 1024;

  _Vinculo _vinculoOu404(_PerfilFake p, int publicacaoId) {
    final v = p.vinculos[publicacaoId];
    if (v == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    return v;
  }

  @override
  Future<void> encaminharPorEmail(
    int perfilId,
    int publicacaoId, {
    required String para,
    String mensagem = '',
    bool incluirAnexos = true,
  }) => _executar('encaminharPorEmail', () {
    final p = _perfil(perfilId);
    if (_universo[publicacaoId] == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(para.trim())) {
      throw _invalido('E-mail inválido.');
    }
    p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    encaminhados.add((para.trim(), publicacaoId));
  });

  @override
  Future<Anexo> anexar(
    int perfilId,
    int publicacaoId, {
    required String nome,
    required List<int> bytes,
    required String tipo,
  }) => _executar('anexar', () {
    final p = _perfil(perfilId);
    if (_universo[publicacaoId] == null) {
      throw const ApiException(
        CodigosErro.naoEncontrado,
        MensagensErro.naoEncontrado,
        status: 404,
      );
    }
    if (bytes.length > tamanhoMaximoAnexo) {
      throw _invalido('O arquivo passa de 10 MB.');
    }
    final v = p.vinculos.putIfAbsent(publicacaoId, _Vinculo.new);
    final a = Anexo(
      id: _proximoAnexo++,
      nome: nome,
      tipo: tipo,
      tamanho: bytes.length,
      criadoEm: DateTime.now(),
    );
    v.anexos.add((a, Uint8List.fromList(bytes)));
    return a;
  });

  @override
  Future<Uint8List> baixarAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar('baixarAnexo', () {
        final v = _vinculoOu404(_perfil(perfilId), publicacaoId);
        for (final (a, b) in v.anexos) {
          if (a.id == anexoId) return b;
        }
        throw const ApiException(
          CodigosErro.naoEncontrado,
          MensagensErro.naoEncontrado,
          status: 404,
        );
      });

  @override
  Future<void> excluirAnexo(int perfilId, int publicacaoId, int anexoId) =>
      _executar('excluirAnexo', () {
        final v = _vinculoOu404(_perfil(perfilId), publicacaoId);
        v.anexos.removeWhere((x) => x.$1.id == anexoId);
      });

  @override
  Future<Uint8List> baixarOriginal(int perfilId, int publicacaoId) =>
      _executar('baixarOriginal', () {
        _vinculoOu404(_perfil(perfilId), publicacaoId);
        // Como no servidor: algumas não têm original (sem hash).
        if (publicacaoId % 5 == 0) {
          throw const ApiException(CodigosErro.originalIndisponivel,
              'O documento original não está disponível.',
              status: 404);
        }
        return pdfDeExemplo(
            'Documento original da publicacao $publicacaoId (demonstracao)');
      });
}

/// PDF mínimo e válido de uma página com uma linha de texto (só ASCII).
Uint8List pdfDeExemplo(String linha) {
  final texto = linha.replaceAll(RegExp(r'[()\\]'), '');
  final conteudo = 'BT /F1 14 Tf 60 780 Td ($texto) Tj ET';
  final objetos = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${conteudo.length} >>\nstream\n$conteudo\nendstream',
  ];
  final b = StringBuffer('%PDF-1.4\n');
  final posicoes = <int>[];
  for (var i = 0; i < objetos.length; i++) {
    posicoes.add(b.length);
    b.write('${i + 1} 0 obj\n${objetos[i]}\nendobj\n');
  }
  final xref = b.length;
  b.write('xref\n0 ${objetos.length + 1}\n0000000000 65535 f \n');
  for (final p in posicoes) {
    b.write('${p.toString().padLeft(10, '0')} 00000 n \n');
  }
  b.write('trailer\n<< /Size ${objetos.length + 1} /Root 1 0 R >>\n'
      'startxref\n$xref\n%%EOF\n');
  return Uint8List.fromList(b.toString().codeUnits);
}
