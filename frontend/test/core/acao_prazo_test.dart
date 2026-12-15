import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/acao_prazo.dart';
import 'package:pje_publicacoes/core/agenda.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

import '../helpers.dart';

Publicacao _pub(
  String texto, {
  String classe = 'Procedimento Comum Cível',
  String tipoComunicacao = 'Intimação',
  String tipoDocumento = 'Despacho',
  List<Destinatario> destinatarios = const [
    Destinatario(nome: 'MARIA DA SILVA', polo: 'A'),
    Destinatario(nome: 'BANCO EXEMPLO S.A.', polo: 'P'),
  ],
}) => Publicacao(
  id: 1,
  dataDisponibilizacao: DateTime(2027, 1, 4),
  numeroProcessoMascara: '0001234-56.2026.8.26.0114',
  classe: classe,
  tipoComunicacao: tipoComunicacao,
  tipoDocumento: tipoDocumento,
  texto: texto,
  destinatarios: destinatarios,
);

final _prazo = PrazoPublicacao(
  tipo: 'prazo',
  rotulo: 'Prazo: 15 dias úteis',
  data: DateTime(2027, 1, 25),
);

void main() {
  setUpAll(prepararFormatos);

  group('acaoDoAto', () {
    final casos = {
      'Cite-se a ré para, querendo, contestar no prazo legal.': 'Contestar',
      'Ao autor para réplica, no prazo de 15 dias.': 'Réplica',
      'Manifeste-se a parte autora sobre a contestação de fls. 80.': 'Réplica',
      'A ré apresentou contestação. Manifeste-se o autor em 5 dias.':
          'Manifestar-se',
      'Intime-se o apelado para apresentar contrarrazões.': 'Contrarrazões',
      'Intime-se o executado para pagar o débito em 15 dias.': 'Pagar',
      'Recolha a parte autora as custas iniciais.': 'Recolher custas',
      'Especifiquem as partes as provas que pretendem produzir.':
          'Especificar provas',
      'Emende o autor a inicial em 15 dias.': 'Emendar a inicial',
      'Cumpra a ré a decisão de fls. 30.': 'Cumprir',
      'Junte o autor comprovante de residência.': 'Juntar documentos',
      'Diga a parte ré sobre o laudo pericial.': 'Manifestar-se',
      'Vista ao Ministério Público.': 'Manifestar-se',
      'Ciência às partes do laudo pericial juntado.': 'Tomar ciência',
      'Concluso. Aguarde-se.': '',
    };
    casos.forEach((texto, acao) {
      test(texto, () => expect(acaoDoAto(_pub(texto)), acao));
    });

    test('sentença sem ordem no texto: avaliar recurso', () {
      expect(
        acaoDoAto(
          _pub('Julgo procedente o pedido.', tipoDocumento: 'Sentença'),
        ),
        'Sentença: avaliar recurso',
      );
    });

    test('citação sem verbo no texto: responder', () {
      expect(
        acaoDoAto(_pub('Fica citado.', tipoComunicacao: 'Citação')),
        'Responder à citação',
      );
    });
  });

  group('título do evento', () {
    String titulo(Publicacao p) =>
        linkGoogleAgenda(p, _prazo).queryParameters['text']!;

    test('ação e quem deve agir pelo texto', () {
      expect(
        titulo(_pub('Cite-se a ré para, querendo, contestar no prazo legal.')),
        'Contestar – Réu Banco Exemplo S.A. '
        '(proc. 0001234-56.2026.8.26.0114)',
      );
    });

    test('as duas partes', () {
      expect(
        titulo(
          _pub('Especifiquem as partes as provas que pretendem produzir.'),
        ),
        'Especificar provas – as partes (proc. 0001234-56.2026.8.26.0114)',
      );
    });

    test('só um lado intimado e texto sem papel', () {
      expect(
        titulo(
          _pub(
            'Recolha as custas finais em 5 dias.',
            destinatarios: const [
              Destinatario(nome: 'MARIA DA SILVA', polo: 'A'),
            ],
          ),
        ),
        'Recolher custas – Autor Maria da Silva '
        '(proc. 0001234-56.2026.8.26.0114)',
      );
    });

    test('sem saber quem: só a ação', () {
      expect(
        titulo(_pub('Cumpra-se a decisão anterior.')),
        'Cumprir (proc. 0001234-56.2026.8.26.0114)',
      );
    });

    test('detalhes dizem quem deve agir e de onde saiu', () {
      final d = linkGoogleAgenda(
        _pub('Ao autor para réplica.'),
        _prazo,
      ).queryParameters['details']!;
      expect(d, contains('Quem deve agir: MARIA DA SILVA (autor)'));
      expect(d, contains('Pelo texto:'));
    });
  });
}
