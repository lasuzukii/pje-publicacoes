import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/formatos.dart';
import 'package:pje_publicacoes/core/texto.dart';

void main() {
  setUpAll(iniciarFormatos);

  test('normalizar remove acentos e caixa', () {
    expect(normalizar('Tutela de URGÊNCIA, ação'), 'tutela de urgencia, acao');
  });

  test('máscara de processo CNJ', () {
    expect(
      mascaraProcesso('00012345620268260100'),
      '0001234-56.2026.8.26.0100',
    );
    expect(mascaraProcesso('123'), '123');
  });

  test('datas em português', () {
    final d = DateTime(2026, 12, 10);
    expect(dataCurta(d), '10/12/2026');
    expect(dataLonga(d), 'quinta-feira, 10 de dezembro de 2026');
    expect(dataApi(d), '2026-12-10');
    expect(lerDataApi('2026-12-10'), d);
    expect(dataAmigavel(d, agora: DateTime(2026, 12, 10, 15)), 'Hoje');
    expect(dataAmigavel(d, agora: DateTime(2026, 12, 11)), 'Ontem');
    expect(periodo(d, DateTime(2026, 12, 20)), '10/12/2026 a 20/12/2026');
    expect(periodo(null, null), 'Qualquer data');
  });
}
