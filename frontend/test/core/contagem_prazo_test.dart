// Mesmos casos de backend/tests/test_prazos.py: app e servidor contam igual.
import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/prazos.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

Publicacao _pub({
  String tribunal = '',
  String classe = '',
  String orgao = '',
  String numero = '',
  List<String> partes = const [],
  List<String> advogados = const [],
}) => Publicacao(
  id: 1,
  dataDisponibilizacao: DateTime(2026, 12, 14),
  tribunal: tribunal,
  classe: classe,
  orgao: orgao,
  numeroProcesso: numero,
  destinatarios: [for (final n in partes) Destinatario(nome: n)],
  advogados: [for (final n in advogados) AdvogadoPublicacao(nome: n)],
);

PrazoPublicacao _prazo(String texto, DateTime disp, [Publicacao? p]) =>
    estimarPrazo(texto, disp, pub: p)!;

void main() {
  final dia14 = DateTime(2026, 12, 14);
  final mar1 = DateTime(2027, 3, 1);

  test('cível: dias úteis, sem o recesso (15 dias de 14/12 -> 05/02)', () {
    final p = _prazo(
      'Manifeste-se em 15 dias.',
      dia14,
      _pub(tribunal: 'TJSP', classe: 'Procedimento Comum Cível'),
    );
    expect(p.data, DateTime(2027, 2, 5));
    expect(p.emDobro, isFalse);
    expect(p.regra, startsWith('Cível: dias úteis (CPC art. 219)'));
    expect(p.regra, contains('de SP'));
  });

  test('criminal: dias corridos', () {
    final pub = _pub(
      tribunal: 'TJSP',
      classe: 'Ação Penal - Procedimento Ordinário',
      orgao: '1ª Vara Criminal',
    );
    final p = _prazo('Resposta à acusação no prazo de 10 dias.', dia14, pub);
    expect(p.data, DateTime(2027, 1, 26));
    expect(p.regra, startsWith('Criminal: dias corridos (CPP art. 798)'));
    expect(_prazo('prazo de 5 dias', mar1, pub).data, DateTime(2027, 3, 8));
    expect(
      _prazo('prazo de 5 dias úteis', mar1, pub).data,
      DateTime(2027, 3, 9),
    );
    expect(
      tipoDoProcesso(_pub(orgao: '2ª Vara Criminal', classe: 'Petição')).ramo,
      'criminal',
    );
    expect(
      tipoDoProcesso(
        _pub(
          orgao: 'Vara Cível e Criminal',
          classe: 'Procedimento Comum Cível',
        ),
      ).ramo,
      'civel',
    );
  });

  test('réu preso e Maria da Penha correm no recesso', () {
    final pub = _pub(tribunal: 'TJSP', classe: 'Ação Penal');
    expect(
      _prazo('Réu preso. Prazo de 5 dias.', dia14, pub).data,
      DateTime(2026, 12, 21),
    );
    final mp = _pub(
      tribunal: 'TJRJ',
      classe: 'Medidas Protetivas de Urgência (Lei Maria da Penha) Criminal',
    );
    expect(_prazo('prazo de 5 dias', dia14, mp).data, DateTime(2026, 12, 21));
  });

  test('trabalhista pelo número CNJ: dias úteis', () {
    final p = _prazo(
      'Prazo de 8 dias para recurso.',
      dia14,
      _pub(numero: '10009876520265020003'),
    );
    expect(p.data, DateTime(2027, 1, 27));
    expect(p.regra, startsWith('Trabalhista: dias úteis (CLT art. 775)'));
  });

  test('em dobro: Fazenda, MP e Defensoria', () {
    final f = _prazo(
      'Manifeste-se em 15 dias.',
      dia14,
      _pub(tribunal: 'TJSP', partes: ['MUNICÍPIO DE SÃO PAULO']),
    );
    expect(f.emDobro, isTrue);
    expect(f.data, DateTime(2027, 3, 2));
    expect(
      _prazo(
        'em 15 dias',
        dia14,
        _pub(partes: ['Ministério Público do Estado de São Paulo']),
      ).emDobro,
      isTrue,
    );
    final defensoria = _pub(
      tribunal: 'TJSP',
      classe: 'Ação Penal',
      partes: ['José'],
      advogados: ['DEFENSORIA PÚBLICA DO ESTADO DE SÃO PAULO'],
    );
    expect(
      _prazo('prazo de 10 dias', mar1, defensoria).data,
      DateTime(2027, 3, 22),
    );
    expect(
      _prazo(
        'prazo de 10 dias',
        mar1,
        _pub(classe: 'Ação Penal', partes: ['Ministério Público']),
      ).emDobro,
      isFalse,
    );
    expect(
      _prazo(
        'em 15 dias',
        dia14,
        _pub(partes: ['União', 'João da Silva']),
      ).emDobro,
      isFalse,
    );
    expect(
      _prazo(
        'em 15 dias',
        dia14,
        _pub(partes: ['Caixa Econômica Federal']),
      ).emDobro,
      isFalse,
    );
  });

  test('em dobro pelo texto', () {
    expect(
      _prazo('no prazo de 15 (quinze) dias em dobro', dia14).emDobro,
      isTrue,
    );
    expect(
      _prazo('condeno à restituição em dobro; prazo de 15 dias', dia14).emDobro,
      isFalse,
    );
  });

  test('juizados', () {
    final jef = _pub(
      tribunal: 'TRF3',
      numero: '50011112220264036100',
      orgao: '1º Juizado Especial Federal Cível',
      partes: ['Instituto Nacional do Seguro Social - INSS'],
    );
    final p = _prazo('Manifeste-se em 15 dias.', dia14, jef);
    expect(p.emDobro, isFalse);
    expect(p.data, DateTime(2027, 2, 5));
    expect(
      p.regra,
      startsWith('Juizado Especial Federal: dias úteis (Lei 9.099 art. 12-A)'),
    );
    final jefp = _pub(
      tribunal: 'TJSP',
      classe: 'Procedimento do Juizado Especial da Fazenda Pública',
      partes: ['Fazenda Pública do Estado de São Paulo'],
    );
    expect(_prazo('em 15 dias', dia14, jefp).emDobro, isFalse);
    final jecrim = tipoDoProcesso(
      _pub(
        tribunal: 'TJSP',
        orgao: 'Juizado Especial Criminal',
        classe: 'Termo Circunstanciado',
      ),
    );
    expect(jecrim.ramo, 'criminal');
    expect(jecrim.juizado, 'criminal');
    expect(jecrim.corridos, isTrue);
  });

  test('eleitoral: dias corridos; contínuos no período eleitoral', () {
    final pub = _pub(tribunal: 'TRE-SP', classe: 'Recurso Eleitoral');
    expect(
      _prazo('prazo de 3 dias', DateTime(2027, 3, 5), pub).data,
      DateTime(2027, 3, 11),
    );
    final p = _prazo('prazo de 3 dias', DateTime(2026, 9, 9), pub);
    expect(p.data, DateTime(2026, 9, 13));
    expect(p.regra, contains('período eleitoral'));
  });

  test('feriados estaduais e da Justiça Federal', () {
    final jul5 = DateTime(2027, 7, 5);
    final ago6 = DateTime(2027, 8, 6);
    DateTime data(String t, DateTime d, String tribunal) =>
        _prazo(t, d, _pub(tribunal: tribunal)).data;
    expect(data('prazo de 5 dias', jul5, 'TJSP'), DateTime(2027, 7, 14));
    expect(data('prazo de 5 dias', jul5, 'TJMG'), DateTime(2027, 7, 13));
    expect(data('prazo de 5 dias', jul5, 'TRT2'), DateTime(2027, 7, 14));
    expect(data('prazo de 3 dias', ago6, 'TRF1'), DateTime(2027, 8, 13));
    expect(data('prazo de 3 dias', ago6, 'TJGO'), DateTime(2027, 8, 12));
  });

  test('prazo em horas', () {
    final p = _prazo('Cumpra-se em 48 horas.', mar1, _pub(tribunal: 'TJSP'));
    expect(p.rotulo, 'Prazo: 48 horas');
    expect(p.data, DateTime(2027, 3, 4));
  });

  test('Justiça Militar', () {
    expect(tipoDoProcesso(_pub(tribunal: 'TJMMG')).ramo, 'militar');
    expect(tipoDoProcesso(_pub(tribunal: 'TJMG')).ramo, 'civel');
    expect(tipoDoProcesso(_pub(tribunal: 'TJMS')).uf, 'MS');
  });

  test('prazoDe usa os dados da publicação quando o servidor não manda', () {
    final p = Publicacao(
      id: 1,
      dataDisponibilizacao: dia14,
      tribunal: 'TJSP',
      classe: 'Ação Penal',
      texto: 'Prazo de 10 dias.',
    );
    expect(prazoDe(p)!.data, DateTime(2027, 1, 26));
  });
}
