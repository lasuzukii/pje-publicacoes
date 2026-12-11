import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/prazos.dart';

void main() {
  test('prazo em dias', () {
    expect(
      encontrarDestaque(
        'Intime-se a parte autora para manifestação em 15 dias.',
      ),
      const Destaque(TipoDestaque.prazo, 'Prazo: 15 dias'),
    );
    expect(
      encontrarDestaque('Ciência às partes do laudo. Prazo de 10 dias.'),
      const Destaque(TipoDestaque.prazo, 'Prazo: 10 dias'),
    );
    expect(
      encontrarDestaque('Manifeste-se a ré, em 5 dias.'),
      const Destaque(TipoDestaque.prazo, 'Prazo: 5 dias'),
    );
  });

  test('prazo por extenso e dias úteis', () {
    expect(
      encontrarDestaque('no prazo de quinze (15) dias úteis'),
      const Destaque(TipoDestaque.prazo, 'Prazo: 15 dias úteis'),
    );
    expect(
      encontrarDestaque('no prazo de 1 dia'),
      const Destaque(TipoDestaque.prazo, 'Prazo: 1 dia'),
    );
  });

  test('audiência com data e hora', () {
    expect(
      encontrarDestaque(
        'Designo audiência de conciliação para 20/01/2027 às 14h.',
      ),
      const Destaque(TipoDestaque.audiencia, 'Audiência: 20/01/2027 às 14h'),
    );
    expect(
      encontrarDestaque('Audiência UNA em 3/2/27, às 09:30.'),
      const Destaque(TipoDestaque.audiencia, 'Audiência: 03/02/2027 às 9h30'),
    );
  });

  test('sem destaque', () {
    expect(
      encontrarDestaque(
        'Julgo procedente em parte o pedido. Custas pela reclamada.',
      ),
      isNull,
    );
    expect(encontrarDestaque(''), isNull);
    expect(encontrarDestaque('Valor de R\$ 15 mil.'), isNull);
  });

  test('dias corridos aparecem no rótulo', () {
    expect(
      encontrarDestaque('no prazo de 10 dias corridos.'),
      const Destaque(TipoDestaque.prazo, 'Prazo: 10 dias corridos'),
    );
  });

  // Mesmos casos de backend/tests/test_api.py::test_data_final_estimada_cpc.
  test('data final estimada igual ao servidor', () {
    expect(
      dataFinalEstimada(DateTime(2026, 12, 10), 5),
      DateTime(2026, 12, 18),
    );
    expect(
      dataFinalEstimada(DateTime(2026, 12, 10), 1),
      DateTime(2026, 12, 14),
    );
    expect(
      dataFinalEstimada(DateTime(2026, 12, 10), 15, uteis: false),
      DateTime(2027, 1, 29),
    );
    expect(dataFinalEstimada(DateTime(2026, 12, 11), 15), DateTime(2027, 2, 4));
    expect(dataFinalEstimada(DateTime(2027, 2, 5), 3), DateTime(2027, 2, 15));
    expect(
      dataFinalEstimada(DateTime(2026, 11, 16), 5),
      DateTime(2026, 11, 25),
    );
    expect(
      dataFinalEstimada(DateTime(2026, 12, 11), 1),
      DateTime(2026, 12, 15),
    );
    expect(
      estimarPrazo(
        'Intime-se para manifestação em 15 dias.',
        DateTime(2026, 12, 10),
      )!.data,
      DateTime(2027, 2, 3),
    );
    final c = estimarPrazo(
      'no prazo de 10 dias corridos.',
      DateTime(2026, 11, 2),
    )!;
    expect(c.rotulo, 'Prazo: 10 dias corridos');
    expect(c.data, DateTime(2026, 11, 13));
    expect(
      estimarPrazo('audiência em 31/02/2027', DateTime(2026, 12, 10)),
      isNull,
    );
    expect(estimarPrazo('Penhora deferida', DateTime(2026, 12, 10)), isNull);
  });

  test('feriados móveis de 2027', () {
    final f = feriadosNacionais(2027);
    expect(f, contains(DateTime(2027, 2, 8))); // carnaval
    expect(f, contains(DateTime(2027, 2, 9)));
    expect(f, contains(DateTime(2027, 3, 26))); // sexta-feira santa
    expect(f, contains(DateTime(2027, 5, 27))); // Corpus Christi
  });
}
