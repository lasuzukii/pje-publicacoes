import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/prazos.dart';

void main() {
  test('prazo em dias', () {
    expect(
        encontrarDestaque('Intime-se a parte autora para manifestação em 15 dias.'),
        const Destaque(TipoDestaque.prazo, 'Prazo: 15 dias'));
    expect(encontrarDestaque('Ciência às partes do laudo. Prazo de 10 dias.'),
        const Destaque(TipoDestaque.prazo, 'Prazo: 10 dias'));
    expect(encontrarDestaque('Manifeste-se a ré, em 5 dias.'),
        const Destaque(TipoDestaque.prazo, 'Prazo: 5 dias'));
  });

  test('prazo por extenso e dias úteis', () {
    expect(encontrarDestaque('no prazo de quinze (15) dias úteis'),
        const Destaque(TipoDestaque.prazo, 'Prazo: 15 dias úteis'));
    expect(encontrarDestaque('no prazo de 1 dia'),
        const Destaque(TipoDestaque.prazo, 'Prazo: 1 dia'));
  });

  test('audiência com data e hora', () {
    expect(
        encontrarDestaque('Designo audiência de conciliação para 20/01/2027 às 14h.'),
        const Destaque(TipoDestaque.audiencia, 'Audiência: 20/01/2027 às 14h'));
    expect(encontrarDestaque('Audiência UNA em 3/2/27, às 09:30.'),
        const Destaque(TipoDestaque.audiencia, 'Audiência: 03/02/2027 às 9h30'));
  });

  test('sem destaque', () {
    expect(encontrarDestaque('Julgo procedente em parte o pedido. Custas pela reclamada.'),
        isNull);
    expect(encontrarDestaque(''), isNull);
    expect(encontrarDestaque('Valor de R\$ 15 mil.'), isNull);
  });
}
