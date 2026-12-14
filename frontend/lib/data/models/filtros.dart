import '../../core/formatos.dart';

/// Ordem das listas (`ordem` em `/publicacoes` e `/busca`).
enum OrdemPublicacoes {
  dataDesc('data_desc', 'Mais recentes primeiro', 'Recentes'),
  dataAsc('data_asc', 'Mais antigas primeiro', 'Antigas'),
  prazo('prazo', 'Prazo mais próximo', 'Prazo');

  const OrdemPublicacoes(this.api, this.rotulo, this.curto);
  final String api;
  final String rotulo;

  /// Cabe no botão "Ordenar" do celular.
  final String curto;
}

/// Filtros da busca no histórico salvo (`GET /perfis/{id}/publicacoes`).
class FiltroPublicacoes {
  const FiltroPublicacoes({
    this.q = '',
    this.inicio,
    this.fim,
    this.tribunal = '',
    this.somenteNaoLidas = false,
    this.somenteFavoritas = false,
    this.pastaId,
    this.semPasta = false,
    this.ordem = OrdemPublicacoes.dataDesc,
    this.categorias = const {},
    this.escritorio = false,
    this.advogados = const {},
    this.todosMeus = false,
    this.processo = '',
    this.clienteId,
    this.clienteNome = '',
  });

  /// Todas as publicações conhecidas deste processo (só dígitos), estejam ou
  /// não no perfil (Salvas > Processos).
  final String processo;

  /// Todas as publicações conhecidas com este cliente entre as partes
  /// (Salvas > Clientes). [clienteNome] serve para filtrar no aparelho.
  final int? clienteId;
  final String clienteNome;

  /// "Advogado: Todos": publicações de todos os advogados da conta, cada uma
  /// com o `perfil_id` do advogado dela.
  final bool todosMeus;

  /// Pesquisa no escritório: publicações de todos os advogados (perfis) do
  /// escritório, com as marcas (lida, salva) do perfil de quem pesquisa.
  final bool escritorio;

  /// Só destes advogados (ids de perfil do escritório). Vazio = todos.
  final Set<int> advogados;

  /// Só destas categorias (ids de `Categoria`, ex.: intimacao). Vazio = todas.
  final Set<String> categorias;

  /// Com [OrdemPublicacoes.prazo] só vêm as que têm prazo ou audiência por vir.
  final OrdemPublicacoes ordem;

  final String q;
  final DateTime? inicio;
  final DateTime? fim;
  final String tribunal;
  final bool somenteNaoLidas;
  final bool somenteFavoritas;

  /// Só publicações desta pasta.
  final int? pastaId;

  /// Só salvas que não estão em nenhuma pasta.
  final bool semPasta;

  bool get vazio =>
      q.trim().isEmpty &&
      inicio == null &&
      fim == null &&
      tribunal.isEmpty &&
      pastaId == null &&
      categorias.isEmpty &&
      !semPasta &&
      !somenteNaoLidas &&
      !somenteFavoritas;

  Map<String, Object?> paraParametros() => {
    'q': q,
    'inicio': inicio,
    'fim': fim,
    'tribunal': tribunal,
    if (somenteNaoLidas) 'somente_nao_lidas': true,
    if (somenteFavoritas) 'somente_favoritas': true,
    'pasta_id': pastaId,
    if (semPasta) 'sem_pasta': true,
    if (ordem != OrdemPublicacoes.dataDesc) 'ordem': ordem.api,
    if (categorias.isNotEmpty)
      'categoria': (categorias.toList()..sort()).join(','),
    if (escritorio) 'escritorio': true,
    if (advogados.isNotEmpty)
      'advogados': (advogados.toList()..sort()).join(','),
    if (todosMeus && !escritorio) 'todos_meus': true,
    if (processo.isNotEmpty) 'processo': processo,
    'cliente_id': clienteId,
  };

  FiltroPublicacoes copyWith({
    String? q,
    DateTime? Function()? inicio,
    DateTime? Function()? fim,
    String? tribunal,
    bool? somenteNaoLidas,
    bool? somenteFavoritas,
    OrdemPublicacoes? ordem,
    int? Function()? pastaId,
    Set<String>? categorias,
    bool? escritorio,
    Set<int>? advogados,
    bool? todosMeus,
  }) => FiltroPublicacoes(
    q: q ?? this.q,
    inicio: inicio != null ? inicio() : this.inicio,
    fim: fim != null ? fim() : this.fim,
    tribunal: tribunal ?? this.tribunal,
    somenteNaoLidas: somenteNaoLidas ?? this.somenteNaoLidas,
    somenteFavoritas: somenteFavoritas ?? this.somenteFavoritas,
    pastaId: pastaId != null ? pastaId() : this.pastaId,
    semPasta: semPasta,
    ordem: ordem ?? this.ordem,
    categorias: categorias ?? this.categorias,
    escritorio: escritorio ?? this.escritorio,
    advogados: advogados ?? this.advogados,
    todosMeus: todosMeus ?? this.todosMeus,
    processo: processo,
    clienteId: clienteId,
    clienteNome: clienteNome,
  );

  /// Quantos filtros estão ligados (para o selo do botão Filtrar).
  int get quantosFiltros =>
      (inicio != null || fim != null ? 1 : 0) +
      (tribunal.isNotEmpty ? 1 : 0) +
      (somenteNaoLidas ? 1 : 0) +
      (somenteFavoritas ? 1 : 0) +
      (pastaId != null ? 1 : 0) +
      categorias.length;
}

/// Filtros da busca ao vivo no PJe (`GET /busca`).
class FiltroBusca {
  const FiltroBusca({
    this.nome = '',
    this.oab = '',
    this.uf = '',
    this.parte = '',
    this.processo = '',
    this.tribunal = '',
    this.inicio,
    this.fim,
    this.texto = '',
  });

  final String nome;
  final String oab;
  final String uf;
  final String parte;
  final String processo;
  final String tribunal;
  final DateTime? inicio;
  final DateTime? fim;
  final String texto;

  static const maxDiasSemFiltro = 31;

  /// Filtros que o PJe aceita sozinhos (docs/API.md, busca ao vivo).
  bool get temFiltro =>
      nome.trim().isNotEmpty ||
      oab.trim().isNotEmpty ||
      parte.trim().isNotEmpty ||
      processo.trim().isNotEmpty ||
      tribunal.trim().isNotEmpty ||
      texto.trim().isNotEmpty;

  /// Mesmas regras do servidor (docs/API.md). Devolve a mensagem ou null.
  String? validar() {
    if (inicio != null && fim != null && inicio!.isAfter(fim!)) {
      return 'A data inicial deve ser antes da final.';
    }
    if (oab.trim().isNotEmpty && uf.isEmpty) {
      return 'Escolha a UF da OAB.';
    }
    if (temFiltro) return null;
    if (inicio == null && fim == null) {
      // O período padrão (últimos 30 dias) sozinho traria o Diário inteiro.
      return 'Preencha nome, OAB, parte ou nº do processo '
          '(ou tribunal ou palavra).';
    }
    // Sem período o servidor usa os últimos 30 dias (cabe no limite).
    if (inicio != null &&
        fim != null &&
        fim!.difference(inicio!).inDays + 1 > maxDiasSemFiltro) {
      return 'Só com período (sem outro campo), o período pode ter no '
          'máximo $maxDiasSemFiltro dias.';
    }
    return null;
  }

  Map<String, Object?> paraParametros() => {
    'nome': nome,
    'oab': oab,
    'uf': oab.trim().isEmpty ? '' : uf,
    'parte': parte,
    'processo': processo,
    'tribunal': tribunal,
    'inicio': inicio,
    'fim': fim,
    'texto': texto,
  };
}

/// Texto curto do filtro, para títulos e PDFs.
String descreverFiltro(FiltroPublicacoes f) {
  String data(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';
  final partes = <String>[
    if (f.q.trim().isNotEmpty) 'Busca: "${f.q.trim()}"',
    if (f.inicio != null && f.fim != null)
      'Período: ${data(f.inicio!)} a ${data(f.fim!)}',
    if (f.tribunal.isNotEmpty) 'Tribunal: ${f.tribunal}',
    if (f.somenteNaoLidas) 'Só não lidas',
    if (f.somenteFavoritas) 'Só salvas',
    if (f.semPasta) 'Salvas sem pasta',
  ];
  return partes.isEmpty ? 'Todas as publicações' : partes.join(' · ');
}

/// O que a pessoa digitou no campo principal da busca, já separado.
class TermoBusca {
  const TermoBusca({
    this.nome = '',
    this.oab = '',
    this.uf = '',
    this.processo = '',
  });
  final String nome;
  final String oab;
  final String uf;
  final String processo;

  /// "0001234-56.2026.8.26.0100" → processo; "123456/SP", "123456 SP",
  /// "SP123456" ou "OAB 123456/SP" → OAB e UF; "123456" → OAB sem UF;
  /// qualquer outra coisa → nome do advogado.
  factory TermoBusca.interpretar(String texto) {
    final t = texto.trim();
    if (t.isEmpty) return const TermoBusca();
    final digitos = t.replaceAll(RegExp(r'\D'), '');
    if (digitos.length == 20 && RegExp(r'^[\d.\-\s]+$').hasMatch(t)) {
      return TermoBusca(processo: t);
    }
    final semOab = t.replaceFirst(
      RegExp(r'^oab\s*:?\s*', caseSensitive: false),
      '',
    );
    final m1 = RegExp(r'^(\d{1,8})\s*[/\-\s]?\s*([A-Za-z]{2})?$')
        .firstMatch(semOab);
    if (m1 != null) {
      return TermoBusca(
        oab: m1.group(1)!,
        uf: (m1.group(2) ?? '').toUpperCase(),
      );
    }
    final m2 = RegExp(r'^([A-Za-z]{2})\s*[/\-\s]?\s*(\d{1,8})$')
        .firstMatch(semOab);
    if (m2 != null) {
      return TermoBusca(oab: m2.group(2)!, uf: m2.group(1)!.toUpperCase());
    }
    return TermoBusca(nome: t);
  }
}

/// Texto curto com o que foi pedido na busca ao vivo.
String descreverBusca(FiltroBusca f) => [
  if (f.nome.isNotEmpty) f.nome,
  if (f.oab.isNotEmpty) 'OAB ${f.oab}/${f.uf}',
  if (f.parte.isNotEmpty) 'Parte: ${f.parte}',
  if (f.processo.isNotEmpty) 'Processo ${f.processo}',
  if (f.tribunal.isNotEmpty) f.tribunal,
  f.inicio == null ? 'Últimos 30 dias' : periodo(f.inicio, f.fim),
  if (f.texto.isNotEmpty) '"${f.texto}"',
].join(' · ');
