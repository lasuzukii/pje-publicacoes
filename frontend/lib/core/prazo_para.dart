import '../data/models/perfil.dart';
import '../data/models/publicacao.dart';
import 'texto.dart';

/// Uma parte intimada pela publicação, com o papel no processo.
class ParteIntimada {
  const ParteIntimada({
    required this.nome,
    required this.polo,
    required this.papel,
    this.provavelCliente = false,
  });

  final String nome;

  /// "A" ativo, "P" passivo ou vazio (como veio do Diário).
  final String polo;

  /// "Autor", "Réu", "Reclamante", "Executado"... Vazio sem polo.
  final String papel;

  /// Do lado do advogado monitorado (ver [paraQuemEhOPrazo]).
  final bool provavelCliente;

  /// "João da Silva (autor)".
  String get descricao =>
      papel.isEmpty ? nome : '$nome (${papel.toLowerCase()})';
}

/// Advogado intimado na publicação; [monitorado] quando é um dos advogados
/// que o app acompanha (o próprio ou do escritório).
class AdvogadoIntimado {
  const AdvogadoIntimado(this.advogado, {this.monitorado = false});
  final AdvogadoPublicacao advogado;
  final bool monitorado;
}

/// Para quem é o prazo, só com o que o Diário (DJEN) traz: os destinatários
/// (nome e polo) e os advogados intimados. O Diário não diz qual advogado
/// representa qual parte, então o "provável cliente" é uma suposição para o
/// advogado conferir.
class PrazoPara {
  const PrazoPara({
    this.partes = const [],
    this.advogados = const [],
    this.ladosMisturados = false,
  });

  final List<ParteIntimada> partes;
  final List<AdvogadoIntimado> advogados;

  /// Partes dos dois lados e advogado monitorado intimado: não dá para
  /// saber qual é o cliente só pelo Diário.
  final bool ladosMisturados;

  bool get vazio => partes.isEmpty && advogados.isEmpty;

  bool get temMonitorado => advogados.any((a) => a.monitorado);

  List<ParteIntimada> get provaveisClientes => [
    for (final x in partes)
      if (x.provavelCliente) x,
  ];

  /// Quantas partes aparecem antes do "+N" (o resto fica para expandir).
  static const limite = 3;

  /// Partes com os prováveis clientes primeiro (mesma ordem do Diário
  /// dentro de cada grupo).
  List<ParteIntimada> get ordenadas => [
    ...provaveisClientes,
    for (final x in partes)
      if (!x.provavelCliente) x,
  ];

  /// As partes que aparecem sem expandir (até [limite]).
  List<ParteIntimada> get primeiras => ordenadas.take(limite).toList();

  /// Quantas partes ficam escondidas atrás do "+N".
  int get escondidas => partes.length > limite ? partes.length - limite : 0;

  /// Linha curta para o cartão: até [limite] partes, separadas por vírgula,
  /// e "e +N" quando há mais. Vazio sem partes.
  String get resumo {
    if (partes.isEmpty) return '';
    final texto = primeiras.map((x) => x.descricao).join(', ');
    return escondidas == 0 ? texto : '$texto e +$escondidas';
  }

  /// Todas as partes, separadas por vírgula (cartão expandido).
  String get todas => ordenadas.map((x) => x.descricao).join(', ');
}

/// Nome do papel pelo polo e pela classe do processo (como os tribunais
/// chamam as partes). Sem polo, vazio.
String papelDaParte(String polo, {String classe = '', String tribunal = ''}) {
  if (polo != 'A' && polo != 'P') return '';
  final ativo = polo == 'A';
  final c = normalizar(classe);
  final (String a, String p) = switch (c) {
    _ when c.contains('mandado de seguranca') => ('Impetrante', 'Impetrado'),
    _ when c.contains('apelacao') => ('Apelante', 'Apelado'),
    _ when c.contains('agravo') => ('Agravante', 'Agravado'),
    _ when c.contains('embargos') => ('Embargante', 'Embargado'),
    _ when c.contains('recurso') => ('Recorrente', 'Recorrido'),
    _ when c.contains('execucao') || c.contains('cumprimento de sentenca') => (
      'Exequente',
      'Executado',
    ),
    _
        when c.contains('trabalhista') ||
            c.contains('reclamacao') ||
            tribunal.toUpperCase().startsWith('TRT') =>
      ('Reclamante', 'Reclamado'),
    _ => ('Autor', 'Réu'),
  };
  return ativo ? a : p;
}

/// O advogado da publicação é um dos [monitorados]? Pela OAB (número e, se
/// os dois têm, UF) ou, sem OAB, pelo nome.
bool advogadoMonitorado(AdvogadoPublicacao a, Iterable<Perfil> monitorados) {
  final numero = somenteDigitos(a.numeroOab).replaceFirst(RegExp('^0+'), '');
  final nome = normalizar(a.nome).trim();
  for (final p in monitorados) {
    final n = somenteDigitos(p.oabNumero).replaceFirst(RegExp('^0+'), '');
    if (numero.isNotEmpty && n.isNotEmpty) {
      final mesmaUf =
          a.ufOab.isEmpty ||
          p.oabUf.isEmpty ||
          a.ufOab.toUpperCase() == p.oabUf.toUpperCase();
      if (numero == n && mesmaUf) return true;
      continue;
    }
    final np = normalizar(p.nome).trim();
    if (nome.isNotEmpty && nome == np) return true;
  }
  return false;
}

/// Monta o [PrazoPara] da publicação. [monitorados] são os advogados que o
/// app acompanha (o perfil aberto e os do escritório).
///
/// Provável cliente: com um advogado monitorado entre os intimados, as
/// partes intimadas são do lado dele quando estão todas no mesmo polo (ou
/// quando é uma parte só). Com partes dos dois lados, ninguém é marcado.
PrazoPara paraQuemEhOPrazo(Publicacao p, Iterable<Perfil> monitorados) {
  final advogados = [
    for (final a in p.advogados)
      AdvogadoIntimado(a, monitorado: advogadoMonitorado(a, monitorados)),
  ];
  final temMonitorado = advogados.any((a) => a.monitorado);
  final destinatarios = [
    for (final d in p.destinatarios)
      if (d.nome.trim().isNotEmpty) d,
  ];
  final polos = {
    for (final d in destinatarios)
      if (d.polo.isNotEmpty) d.polo,
  };
  final misturados = polos.length > 1;
  final marcar = temMonitorado && !misturados && destinatarios.isNotEmpty;
  return PrazoPara(
    partes: [
      for (final d in destinatarios)
        ParteIntimada(
          nome: d.nome,
          polo: d.polo,
          papel: papelDaParte(d.polo, classe: p.classe, tribunal: p.tribunal),
          provavelCliente: marcar,
        ),
    ],
    advogados: advogados,
    ladosMisturados: temMonitorado && misturados,
  );
}
