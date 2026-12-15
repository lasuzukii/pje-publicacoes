import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/prazo_para.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

Publicacao _pub(
  String texto, {
  List<Destinatario> partes = _duas,
  String classe = 'Procedimento Comum Cível',
}) => Publicacao(
  id: 1,
  dataDisponibilizacao: DateTime(2026, 12, 14),
  classe: classe,
  tribunal: 'TJSP',
  texto: texto,
  destinatarios: partes,
);

const _duas = [
  Destinatario(nome: 'João da Silva', polo: 'A'),
  Destinatario(nome: 'Banco X S.A.', polo: 'P'),
];

Set<String> _polos(String texto, {String classe = ''}) =>
    quemDeveAgir(texto, classe: classe).polos;

void main() {
  group('quem o texto manda agir', () {
    test('papéis depois de intime-se, manifeste-se, diga...', () {
      expect(_polos('Vistos. Manifeste-se a ré sobre a petição, em 5 dias.'), {
        'P',
      });
      expect(_polos('Intime-se a parte autora para manifestação em 15 dias.'), {
        'A',
      });
      expect(_polos('Diga o exequente sobre a impugnação.'), {'A'});
      expect(_polos('Intime-se o executado para pagar em 15 dias.'), {'P'});
      expect(_polos('Ao autor para réplica.'), {'A'});
      expect(_polos('Fica a reclamada intimada a juntar os documentos.'), {
        'P',
      });
      expect(_polos('Intimação da parte ré para contrarrazões.'), {'P'});
      expect(_polos('O réu deverá comparecer à audiência.'), {'P'});
      expect(
        _polos('Concedo à parte autora o prazo de 15 dias para emendar.'),
        {'A'},
      );
    });

    test('quem apresentou algo não é quem deve agir', () {
      expect(
        _polos('Manifeste-se o autor sobre a contestação apresentada pela ré.'),
        {'A'},
      );
      expect(
        quemDeveAgir(
          'Manifeste-se sobre a petição apresentada pela ré, em 5 dias.',
        ).vazio,
        isTrue,
      );
    });

    test('"o autor e o réu" conta os dois', () {
      expect(_polos('Intimem-se o autor e o réu para especificar provas.'), {
        'A',
        'P',
      });
    });

    test('"as partes", "P.R.I." e "Intimem-se." no fim: as duas partes', () {
      for (final t in [
        'Ciência às partes do laudo pericial juntado. Prazo de 10 dias.',
        'Especifiquem as partes as provas que pretendem produzir.',
        'Julgo procedente o pedido. P.R.I.',
        'Julgo improcedente o pedido. Publique-se. Intimem-se.',
      ]) {
        final q = quemDeveAgir(t);
        expect(q.asDuasPartes, isTrue, reason: t);
        expect(q.polos, isEmpty, reason: t);
      }
    });

    test('papel citado vale mais que "as partes"', () {
      final q = quemDeveAgir(
        'Intimem-se as partes. Manifeste-se o réu sobre o laudo em 15 dias.',
      );
      expect(q.polos, {'P'});
      expect(q.trecho, 'Manifeste-se o réu sobre o laudo em 15 dias');
    });

    test('cabeçalho com AUTOR:/RÉU: não conta', () {
      expect(
        quemDeveAgir(
          'INTIMAÇÃO\nProcesso 0001234-56.2026.8.26.0100\nAUTOR: JOÃO\n'
          'RÉU: BANCO X\nPenhora on-line deferida. Aguarde-se.',
        ).vazio,
        isTrue,
      );
    });

    test('em recurso, "autor" e "réu" não dizem o lado', () {
      expect(_polos('Intime-se o réu.', classe: 'Apelação Cível'), isEmpty);
      expect(
        _polos(
          'Intime-se o apelado para contrarrazões.',
          classe: 'Apelação Cível',
        ),
        {'P'},
      );
    });

    test('sem ninguém mandado agir: vazio', () {
      expect(
        quemDeveAgir('Penhora on-line deferida. Aguarde-se.').vazio,
        isTrue,
      );
      expect(
        quemDeveAgir(
          'Julgo procedente em parte o pedido. Custas pela '
          'reclamada.',
        ).vazio,
        isTrue,
      );
    });
  });

  group('para quem é o prazo', () {
    test('texto manda a ré agir: só a ré, mesmo com os dois intimados', () {
      final r = paraQuemEhOPrazo(
        _pub('Vistos. Manifeste-se a ré sobre a petição, em 5 dias.'),
        const [],
      );
      expect(r.origem, OrigemPara.texto);
      expect(r.resumo, 'Banco X S.A. (réu)');
      expect(r.intimadas.length, 2);
      expect(r.explicacao, contains('Manifeste-se a ré'));
    });

    test('nome da parte no texto', () {
      final r = paraQuemEhOPrazo(
        _pub('Intime-se João da Silva para juntar o comprovante.'),
        const [],
      );
      expect(r.origem, OrigemPara.texto);
      expect(r.resumo, 'João da Silva (autor)');
    });

    test('"ciência às partes": os dois lados', () {
      final r = paraQuemEhOPrazo(
        _pub('Ciência às partes do laudo pericial juntado. Prazo de 10 dias.'),
        const [],
      );
      expect(r.origem, OrigemPara.asDuasPartes);
      expect(r.partes.length, 2);
      expect(r.explicacao, contains('dois lados'));
    });

    test('texto não diz e o Diário intimou um lado só: esse lado', () {
      final r = paraQuemEhOPrazo(
        _pub(
          'Designo audiência para 20/01/2027 às 14h.',
          partes: const [Destinatario(nome: 'Carlos Lima', polo: 'A')],
        ),
        const [],
      );
      expect(r.origem, OrigemPara.diario);
      expect(r.resumo, 'Carlos Lima (autor)');
    });

    test(
      'texto não diz e os dois lados foram intimados: não dá para saber',
      () {
        final r = paraQuemEhOPrazo(
          _pub('Designo audiência para 20/01/2027 às 14h.'),
          const [],
        );
        expect(r.origem, OrigemPara.indefinido);
        expect(r.indefinido, isTrue);
        expect(r.resumo, PrazoPara.textoIndefinido);
        expect(r.partes.length, 2);
      },
    );

    test('texto cita um lado que o Diário não intimou: fica com o Diário', () {
      final r = paraQuemEhOPrazo(
        _pub(
          'Manifeste-se a ré em 5 dias.',
          partes: const [Destinatario(nome: 'João da Silva', polo: 'A')],
        ),
        const [],
      );
      expect(r.origem, OrigemPara.diario);
      expect(r.resumo, 'João da Silva (autor)');
    });
  });
}
