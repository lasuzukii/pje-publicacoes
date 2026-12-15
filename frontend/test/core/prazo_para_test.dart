import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/prazo_para.dart';
import 'package:pje_publicacoes/data/models/perfil.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

Publicacao _pub({
  List<Destinatario> partes = const [],
  List<AdvogadoPublicacao> advogados = const [],
  String classe = 'Procedimento Comum Cível',
  String tribunal = 'TJSP',
}) => Publicacao(
  id: 1,
  dataDisponibilizacao: DateTime(2026, 12, 14),
  classe: classe,
  tribunal: tribunal,
  destinatarios: partes,
  advogados: advogados,
);

const _maria = AdvogadoPublicacao(
  nome: 'Maria Souza',
  numeroOab: '123456',
  ufOab: 'SP',
);
const _outro = AdvogadoPublicacao(
  nome: 'Pedro Lima',
  numeroOab: '999',
  ufOab: 'RJ',
);
const _perfilMaria = Perfil(
  id: 1,
  nome: 'Maria Souza',
  oabNumero: '123456',
  oabUf: 'SP',
);

void main() {
  test('papel pelo polo e pela classe', () {
    expect(papelDaParte('A'), 'Autor');
    expect(papelDaParte('P'), 'Réu');
    expect(papelDaParte(''), '');
    expect(papelDaParte('A', classe: 'Apelação Cível'), 'Apelante');
    expect(papelDaParte('P', classe: 'Cumprimento de Sentença'), 'Executado');
    expect(papelDaParte('P', classe: 'Embargos à Execução'), 'Embargado');
    expect(
      papelDaParte('A', classe: 'Ação Trabalhista - Rito Ordinário'),
      'Reclamante',
    );
    expect(papelDaParte('P', tribunal: 'TRT2'), 'Reclamado');
    expect(
      papelDaParte('A', classe: 'Recurso Ordinário Trabalhista'),
      'Recorrente',
    );
    expect(
      papelDaParte('A', classe: 'Mandado de Segurança Cível'),
      'Impetrante',
    );
  });

  test('advogado monitorado pela OAB (com ou sem zeros e UF) ou pelo nome', () {
    expect(advogadoMonitorado(_maria, [_perfilMaria]), isTrue);
    expect(
      advogadoMonitorado(
        const AdvogadoPublicacao(nome: 'X', numeroOab: '0123456', ufOab: 'SP'),
        [_perfilMaria],
      ),
      isTrue,
    );
    expect(
      advogadoMonitorado(
        const AdvogadoPublicacao(nome: 'X', numeroOab: '123456', ufOab: 'RJ'),
        [_perfilMaria],
      ),
      isFalse,
    );
    expect(
      advogadoMonitorado(const AdvogadoPublicacao(nome: 'MARIA SOUZA'), [
        _perfilMaria,
      ]),
      isTrue,
    );
    expect(advogadoMonitorado(_outro, [_perfilMaria]), isFalse);
  });

  test('parte do lado do advogado monitorado é provável cliente', () {
    final r = paraQuemEhOPrazo(
      _pub(
        partes: const [Destinatario(nome: 'João da Silva', polo: 'A')],
        advogados: const [_maria, _outro],
      ),
      [_perfilMaria],
    );
    expect(r.partes.single.papel, 'Autor');
    expect(r.partes.single.provavelCliente, isTrue);
    expect(r.ladosMisturados, isFalse);
    expect(r.advogados.where((a) => a.monitorado).single.advogado, _maria);
    expect(r.resumo, 'João da Silva (autor)');
  });

  test('partes dos dois lados: ninguém marcado, avisa', () {
    final r = paraQuemEhOPrazo(
      _pub(
        partes: const [
          Destinatario(nome: 'João da Silva', polo: 'A'),
          Destinatario(nome: 'Banco X S.A.', polo: 'P'),
        ],
        advogados: const [_maria],
      ),
      [_perfilMaria],
    );
    expect(r.provaveisClientes, isEmpty);
    expect(r.ladosMisturados, isTrue);
    // Sem texto que diga quem deve agir: não dá para saber.
    expect(r.origem, OrigemPara.indefinido);
    expect(r.resumo, PrazoPara.textoIndefinido);
    expect(r.todas, 'João da Silva (autor), Banco X S.A. (réu)');
    expect(r.escondidas, 0);
  });

  test('sem advogado monitorado: mostra as partes, sem provável cliente', () {
    final r = paraQuemEhOPrazo(
      _pub(
        partes: const [Destinatario(nome: 'Banco X S.A.', polo: 'P')],
        advogados: const [_outro],
      ),
      [_perfilMaria],
    );
    expect(r.partes.single.descricao, 'Banco X S.A. (réu)');
    expect(r.provaveisClientes, isEmpty);
    expect(r.ladosMisturados, isFalse);
  });

  test('sem partes: resumo vazio', () {
    final r = paraQuemEhOPrazo(_pub(advogados: const [_maria]), [_perfilMaria]);
    expect(r.resumo, '');
    expect(r.partes, isEmpty);
  });

  test('mais de 3 partes: mostra 3 e "+N"; todas fica para expandir', () {
    final r = paraQuemEhOPrazo(
      _pub(
        partes: const [
          Destinatario(nome: 'Ana', polo: 'P'),
          Destinatario(nome: 'Bia', polo: 'P'),
          Destinatario(nome: 'Caio', polo: 'P'),
          Destinatario(nome: 'Davi', polo: 'P'),
          Destinatario(nome: 'Eva', polo: 'P'),
        ],
        advogados: const [_outro],
      ),
      [_perfilMaria],
    );
    expect(r.primeiras.length, 3);
    expect(r.escondidas, 2);
    expect(r.resumo, 'Ana (réu), Bia (réu), Caio (réu) e +2');
    expect(r.todas, 'Ana (réu), Bia (réu), Caio (réu), Davi (réu), Eva (réu)');
  });
}
