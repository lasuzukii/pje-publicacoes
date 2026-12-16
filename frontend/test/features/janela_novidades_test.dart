import 'package:flutter_test/flutter_test.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:pje_publicacoes/data/models/respostas.dart';
import 'package:pje_publicacoes/features/resumo/resumo_page.dart';

void main() {
  setUpAll(() => initializeDateFormatting('pt_BR'));

  test('mesmo mês: "14 - 15 de dezembro"', () {
    expect(
      textoJanela(DateTime(2026, 12, 14), DateTime(2026, 12, 15)),
      '14 - 15 de dezembro',
    );
    expect(
      textoJanela(DateTime(2026, 12, 14), DateTime(2026, 12, 15), curto: true),
      '14 - 15 de dez.',
    );
  });

  test('meses diferentes: "30 de nov. - 1 de dez."', () {
    expect(
      textoJanela(DateTime(2026, 11, 30), DateTime(2026, 12, 1)),
      '30 de nov. - 1 de dez.',
    );
  });

  test('começa ontem, ou no dia do último aviso se foi antes', () {
    Resumo r(DateTime? aviso) => Resumo(
      perfilId: 1,
      data: DateTime(2026, 12, 15),
      total: 0,
      novas: 0,
      publicacoes: const [],
      ultimoAviso: aviso,
    );
    expect(inicioDaJanela(r(null)), DateTime(2026, 12, 14));
    expect(
      inicioDaJanela(r(DateTime(2026, 12, 15, 7))),
      DateTime(2026, 12, 14),
    );
    expect(
      inicioDaJanela(r(DateTime(2026, 12, 11, 7))),
      DateTime(2026, 12, 11),
    );
  });
}
