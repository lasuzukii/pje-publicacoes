import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/data/models/filtros.dart';

void main() {
  test('reconhece processo, OAB e nome', () {
    expect(
      TermoBusca.interpretar('0001234-56.2026.8.26.0100').processo,
      '0001234-56.2026.8.26.0100',
    );
    final a = TermoBusca.interpretar('123456/sp');
    expect((a.oab, a.uf), ('123456', 'SP'));
    final b = TermoBusca.interpretar('OAB SP 98765');
    expect((b.oab, b.uf), ('98765', 'SP'));
    final c = TermoBusca.interpretar('123456');
    expect((c.oab, c.uf), ('123456', ''));
    expect(TermoBusca.interpretar('Maria Souza').nome, 'Maria Souza');
    expect(TermoBusca.interpretar('  ').nome, '');
  });
}
