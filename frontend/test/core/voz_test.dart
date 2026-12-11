import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/texto.dart';
import 'package:pje_publicacoes/core/voz.dart';

void main() {
  test('nome em grafia normal', () {
    expect(nomeProprio('JOÃO DA SILVA'), 'João da Silva');
    expect(nomeProprio('MARIA DOS SANTOS E SOUZA'), 'Maria dos Santos e Souza');
    expect(nomeProprio('Empresa XYZ Ltda'), 'Empresa XYZ Ltda');
    expect(nomeProprio('ANA PEREIRA-LIMA'), 'Ana Pereira-Lima');
    expect(nomeProprio('BANCO EXEMPLO S.A.'), 'Banco Exemplo S.A.');
  });

  test('saudação pelo horário', () {
    expect(Voz.saudacao('MARIA'), 'Olá, doutor Maria.');
    expect(Voz.saudacao('João'), 'Olá, doutor João.');
    expect(Voz.saudacao(''), 'Olá, doutor.');
  });

  test('frase-resumo', () {
    expect(
      Voz.resumo(total: 0, novas: 0, comDestaque: 0),
      'Nada novo no Diário hoje. Fico de olho e aviso.',
    );
    expect(
      Voz.resumo(total: 3, novas: 2, comDestaque: 2),
      'Separei 3 publicações para hoje. 2 são novas e 2 têm prazo ou audiência.',
    );
    expect(
      Voz.resumo(total: 1, novas: 1, comDestaque: 0),
      'Separei 1 publicação para hoje. É nova.',
    );
    expect(
      Voz.resumo(total: 2, novas: 0, comDestaque: 1, outroDia: true),
      'Separei 2 publicações neste dia. 1 tem prazo ou audiência.',
    );
  });
}
