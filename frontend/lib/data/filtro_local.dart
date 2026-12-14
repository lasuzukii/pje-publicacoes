import '../core/formatos.dart';
import '../core/prazos.dart';
import '../core/texto.dart';
import 'models/acompanhamento.dart';
import 'models/filtros.dart';
import 'models/publicacao.dart';
import 'models/respostas.dart';

/// Busca local com as mesmas regras do servidor (docs/API.md, histórico):
/// todas as palavras precisam aparecer, sem diferenciar acento/maiúscula;
/// aspas para frase exata; número de processo com ou sem pontuação.
bool bateTexto(Publicacao p, String q) {
  final consulta = q.trim();
  if (consulta.isEmpty) return true;
  final digitos = somenteDigitos(consulta);
  if (digitos.length >= 7 &&
      digitos.length == consulta.replaceAll(RegExp(r'[\s.\-/]'), '').length) {
    return p.numeroProcesso.contains(digitos);
  }
  final termos = <String>[];
  final aspas = RegExp(r'"([^"]+)"');
  for (final m in aspas.allMatches(consulta)) {
    termos.add(normalizar(m.group(1)!));
  }
  termos.addAll(
    normalizar(consulta.replaceAll(aspas, ' '))
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty),
  );
  final alvo = normalizar(
    [
      p.texto,
      p.orgao,
      p.classe,
      p.tribunal,
      p.numeroProcessoMascara,
      p.tipoComunicacao,
      p.tipoDocumento,
      p.nota,
      ...p.destinatarios.map((d) => d.nome),
    ].join(' '),
  );
  return termos.every(alvo.contains);
}

bool bateFiltro(Publicacao p, FiltroPublicacoes f) {
  if (f.inicio != null && p.dataDisponibilizacao.isBefore(soData(f.inicio!))) {
    return false;
  }
  if (f.fim != null && p.dataDisponibilizacao.isAfter(soData(f.fim!))) {
    return false;
  }
  if (f.tribunal.isNotEmpty &&
      p.tribunal.toUpperCase() != f.tribunal.toUpperCase()) {
    return false;
  }
  if (f.somenteNaoLidas && p.lida) return false;
  if (f.somenteFavoritas && !p.favorita) return false;
  if (f.pastaId != null && !p.pastas.contains(f.pastaId)) return false;
  if (f.categorias.isNotEmpty && !f.categorias.contains(p.categoria.id)) {
    return false;
  }
  if (f.semPasta && (!p.favorita || p.pastas.isNotEmpty)) return false;
  if (f.processo.isNotEmpty && p.numeroProcesso != f.processo) return false;
  if (f.clienteNome.isNotEmpty &&
      !ClienteAcompanhado(id: 0, nome: f.clienteNome).aparecemEm(p)) {
    return false;
  }
  return bateTexto(p, f.q);
}

/// Mais recentes primeiro; empate pelo id (como o servidor).
int ordenarPublicacoes(Publicacao a, Publicacao b) {
  final c = b.dataDisponibilizacao.compareTo(a.dataDisponibilizacao);
  return c != 0 ? c : b.id.compareTo(a.id);
}

Pagina paginar(List<Publicacao> lista, int pagina, int porPagina) {
  final ini = (pagina - 1) * porPagina;
  final itens = lista.skip(ini).take(porPagina).toList();
  return Pagina(
    itens: itens,
    pagina: pagina,
    itensPorPagina: porPagina,
    total: lista.length,
    temMais: ini + itens.length < lista.length,
  );
}

Pagina filtrarEPaginar(
  Iterable<Publicacao> todas,
  FiltroPublicacoes f, {
  int pagina = 1,
  int itensPorPagina = 20,
}) {
  final lista = ordenarLista(
    todas.where((p) => bateFiltro(p, f)).toList(),
    f.ordem,
  );
  return paginar(lista, pagina, itensPorPagina);
}
