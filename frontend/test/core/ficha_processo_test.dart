import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/ficha_processo.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

Publicacao _pub({
  String tribunal = 'TJSP',
  String numero = '10234567820258260001',
  String orgao = '',
  String classe = '',
}) => Publicacao(
  id: 1,
  dataDisponibilizacao: DateTime(2026, 12, 15),
  tribunal: tribunal,
  numeroProcesso: numero,
  orgao: orgao,
  classe: classe,
);

void main() {
  test('vara e fórum separados; cível, comum, 1º grau', () {
    final f = fichaDoProcesso(
      _pub(
        orgao: '7ª Vara Cível do Foro Regional de Santana',
        classe: 'Procedimento Comum Cível',
      ),
    );
    expect(f.vara, '7ª Vara Cível');
    expect(f.forum, 'Foro Regional de Santana');
    expect(f.rotuloVara, 'Vara');
    expect(f.natureza, 'Cível');
    expect(f.rito, 'Comum');
    expect(f.instancia, '1º grau');
  });

  test('comarca e vara única', () {
    final f = fichaDoProcesso(_pub(orgao: 'Vara Única da Comarca de Itu'));
    expect(f.vara, 'Vara Única');
    expect(f.forum, 'Comarca de Itu');
  });

  test('foro no começo do nome', () {
    final f = fichaDoProcesso(_pub(orgao: 'Foro de Campinas - 3ª Vara Cível'));
    expect(f.forum, 'Foro de Campinas');
    expect(f.vara, '3ª Vara Cível');
  });

  test('sem fórum no nome: vara inteira, fórum vazio', () {
    final f = fichaDoProcesso(_pub(orgao: '2ª Vara de Família e Sucessões'));
    expect(f.vara, '2ª Vara de Família e Sucessões');
    expect(f.forum, '');
  });

  test('trabalhista, rito ordinário', () {
    final f = fichaDoProcesso(
      _pub(
        tribunal: 'TRT2',
        numero: '41765803920265020724',
        orgao: '24ª Vara do Trabalho de São Paulo',
        classe: 'Ação Trabalhista - Rito Ordinário',
      ),
    );
    expect(f.natureza, 'Trabalhista');
    expect(f.rito, 'Ordinário');
    expect(f.instancia, '1º grau');
  });

  test('câmara do tribunal: 2º grau e órgão julgador; recurso sem rito', () {
    final f = fichaDoProcesso(
      _pub(orgao: '5ª Câmara de Direito Privado', classe: 'Apelação Cível'),
    );
    expect(f.instancia, '2º grau');
    expect(f.rotuloVara, 'Órgão julgador');
    expect(f.rito, '');
  });

  test('juizado especial e justiça federal', () {
    final f = fichaDoProcesso(
      _pub(
        tribunal: 'TRF3',
        numero: '50012345620264036100',
        orgao: '1º Juizado Especial Federal Cível de São Paulo',
        classe: 'Procedimento do Juizado Especial Cível',
      ),
    );
    expect(f.rito, 'Juizado Especial');
    expect(f.natureza, 'Cível · Justiça Federal');
    expect(f.instancia, '1º grau');
  });

  test('turma recursal e tribunal superior', () {
    expect(
      fichaDoProcesso(_pub(orgao: '3ª Turma Recursal Cível')).instancia,
      'Turma Recursal',
    );
    expect(
      fichaDoProcesso(_pub(tribunal: 'STJ', orgao: 'Terceira Turma')).instancia,
      'Tribunal superior',
    );
  });
}
