import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/agenda.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

import '../helpers.dart';

void main() {
  setUpAll(prepararFormatos);

  final pub = Publicacao(
    id: 7,
    dataDisponibilizacao: DateTime(2027, 1, 4),
    tribunal: 'TJSP',
    orgao: '2ª Vara Cível de Campinas',
    tipoComunicacao: 'Intimação',
    tipoDocumento: 'Despacho',
    numeroProcessoMascara: '0001234-56.2026.8.26.0114',
    classe: 'Procedimento Comum Cível',
    link: 'https://comunica.pje.jus.br/consulta?x=1',
    destinatarios: const [
      Destinatario(nome: 'Maria da Silva', polo: 'A'),
      Destinatario(nome: 'Banco Exemplo S.A.', polo: 'P'),
    ],
  );

  test('prazo vira evento de dia inteiro na data final', () {
    final pr = PrazoPublicacao(
      tipo: 'prazo',
      rotulo: 'Prazo: 15 dias úteis',
      data: DateTime(2027, 1, 25),
    );
    final uri = linkGoogleAgenda(pub, pr);
    expect(uri.host, 'calendar.google.com');
    expect(uri.path, '/calendar/render');
    final q = uri.queryParameters;
    expect(q['action'], 'TEMPLATE');
    expect(q['dates'], '20270125/20270126');
    expect(
      q['text'],
      'Fim do prazo (15 dias úteis) · 0001234-56.2026.8.26.0114',
    );
    expect(q['location'], '2ª Vara Cível de Campinas');
    expect(q.containsKey('ctz'), isFalse);
    final d = q['details']!;
    expect(d, contains('Processo: 0001234-56.2026.8.26.0114'));
    expect(d, contains('Tipo: Intimação · Despacho'));
    expect(
      d,
      contains(
        'Partes: Maria da Silva (polo ativo); Banco Exemplo S.A. (polo passivo)',
      ),
    );
    expect(d, contains('estimada'));
    expect(d, contains('Ver no PJe: https://comunica.pje.jus.br/consulta?x=1'));
  });

  test('data corrigida pela pessoa é a que vai para a agenda', () {
    final pr = PrazoPublicacao(
      tipo: 'prazo',
      rotulo: 'Prazo: 5 dias',
      data: DateTime(2027, 12, 31),
      editada: true,
      dataCalculada: DateTime(2027, 12, 24),
    );
    final q = linkGoogleAgenda(pub, pr).queryParameters;
    expect(q['dates'], '20271231/20280101');
    expect(q['details'], contains('Prazo definido no app'));
  });

  test('audiência com horário vira evento de 1 hora em Brasília', () {
    final pr = PrazoPublicacao(
      tipo: 'audiencia',
      rotulo: 'Audiência: 20/01/2027 às 14h30',
      data: DateTime(2027, 1, 20),
      estimada: false,
    );
    final q = linkGoogleAgenda(pub, pr).queryParameters;
    expect(q['text'], 'Audiência · 0001234-56.2026.8.26.0114');
    expect(q['dates'], '20270120T143000/20270120T153000');
    expect(q['ctz'], 'America/Sao_Paulo');
    expect(q['details'], isNot(contains('estimada')));
  });

  test('audiência sem horário fica o dia inteiro', () {
    final pr = PrazoPublicacao(
      tipo: 'audiencia',
      rotulo: 'Audiência: 20/01/2027',
      data: DateTime(2027, 1, 20),
      estimada: false,
    );
    final q = linkGoogleAgenda(pub, pr).queryParameters;
    expect(q['dates'], '20270120/20270121');
    expect(q.containsKey('ctz'), isFalse);
  });

  test('sem número de processo nem partes', () {
    final p = Publicacao(id: 1, dataDisponibilizacao: DateTime(2027, 1, 4));
    final pr = PrazoPublicacao(
      tipo: 'prazo',
      rotulo: 'Prazo: 10 dias',
      data: DateTime(2027, 1, 18),
    );
    final q = linkGoogleAgenda(p, pr).queryParameters;
    expect(q['text'], 'Fim do prazo (10 dias)');
    expect(q['details'], isNot(contains('Partes:')));
    expect(q.containsKey('location'), isFalse);
  });
}
