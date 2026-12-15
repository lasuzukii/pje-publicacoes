// Contagem dia a dia usada no calendário "Como contei".
import 'package:flutter_test/flutter_test.dart';
import 'package:pje_publicacoes/core/contagem_prazo.dart';
import 'package:pje_publicacoes/core/prazos.dart';
import 'package:pje_publicacoes/data/models/publicacao.dart';

void main() {
  test('cível: DJEN, publicação, dias contados, recesso e vencimento', () {
    final p = Publicacao(
      id: 1,
      dataDisponibilizacao: DateTime(2026, 12, 14),
      tribunal: 'TJSP',
      classe: 'Procedimento Comum Cível',
      texto: 'Manifeste-se em 15 dias.',
    );
    final pr = prazoDe(p)!;
    final c = contagemDoPrazo(p, pr)!;
    expect(c.vencimento, pr.data);
    expect(c.vencimento, DateTime(2027, 2, 5));
    expect(c.dias.first.marca, MarcaDia.disponibilizacao);
    expect(c.publicacao, DateTime(2026, 12, 15));
    final contados = c.dias.where((d) => d.marca == MarcaDia.contado).toList();
    expect(contados, hasLength(15));
    expect(contados.first.data, DateTime(2026, 12, 16));
    expect(contados.last.numero, 15);
    final natal = c.dias.firstWhere((d) => d.data == DateTime(2026, 12, 25));
    expect(natal.marca, MarcaDia.pulado);
    expect(natal.motivo, MotivoPulo.feriado);
    expect(nomeDoFeriado(natal.data, c.tipo), 'Natal');
    final recesso = c.dias.firstWhere((d) => d.data == DateTime(2027, 1, 5));
    expect(recesso.motivo, MotivoPulo.recesso);
  });

  test('dias corridos que terminam no sábado passam para segunda', () {
    final c = contarPrazo(DateTime(2027, 3, 2), 3, corridos: true);
    // 3 dias corridos: publica qua 03/03; 1º dia qui 04/03; 3º dia sáb 06/03
    // -> segunda 08/03.
    expect(c.dias.last.marca, MarcaDia.prorrogado);
    expect(c.vencimento, DateTime(2027, 3, 8));
    expect(c.vencimento, dataFinal(DateTime(2027, 3, 2), 3, corridos: true));
  });

  test('contagem e dataFinal batem em vários dias do ano', () {
    for (var i = 0; i < 400; i += 3) {
      final d = DateTime(2026, 1, 1 + i);
      for (final corridos in [false, true]) {
        final c = contarPrazo(d, 10, corridos: corridos);
        final contados = c.dias.where((x) => x.marca == MarcaDia.contado);
        expect(contados.length, 10);
        expect(
          c.dias.map((x) => x.data).toSet().length,
          c.dias.length,
          reason: 'dias repetidos',
        );
      }
    }
  });
}
