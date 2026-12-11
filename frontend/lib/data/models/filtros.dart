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
  });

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
      };

  FiltroPublicacoes copyWith({
    String? q,
    DateTime? Function()? inicio,
    DateTime? Function()? fim,
    String? tribunal,
    bool? somenteNaoLidas,
    bool? somenteFavoritas,
  }) =>
      FiltroPublicacoes(
        q: q ?? this.q,
        inicio: inicio != null ? inicio() : this.inicio,
        fim: fim != null ? fim() : this.fim,
        tribunal: tribunal ?? this.tribunal,
        somenteNaoLidas: somenteNaoLidas ?? this.somenteNaoLidas,
        somenteFavoritas: somenteFavoritas ?? this.somenteFavoritas,
        pastaId: pastaId,
        semPasta: semPasta,
      );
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
      return 'Preencha pelo menos um campo: nome, OAB, parte, nº do processo, '
          'tribunal, período ou palavra.';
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
    if (f.inicio != null && f.fim != null) 'Período: ${data(f.inicio!)} a ${data(f.fim!)}',
    if (f.tribunal.isNotEmpty) 'Tribunal: ${f.tribunal}',
    if (f.somenteNaoLidas) 'Só não lidas',
    if (f.somenteFavoritas) 'Só salvas',
    if (f.semPasta) 'Salvas sem pasta',
  ];
  return partes.isEmpty ? 'Todas as publicações' : partes.join(' · ');
}
