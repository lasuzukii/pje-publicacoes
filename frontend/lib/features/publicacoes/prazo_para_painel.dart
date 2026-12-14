// "Para quem é": as partes intimadas, o papel de cada uma, o provável
// cliente e os advogados intimados (só com os dados do Diário).
import 'package:material_ui/material_ui.dart';

import '../../core/prazo_para.dart';
import '../../core/tema.dart';
import 'detalhe_widgets.dart';

class PrazoParaPainel extends StatelessWidget {
  const PrazoParaPainel(this.info, {super.key});
  final PrazoPara info;

  @override
  Widget build(BuildContext context) {
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final monitorados = [
      for (final a in info.advogados)
        if (a.monitorado) a.advogado,
    ];
    final outros = info.advogados.length - monitorados.length;
    final aviso = info.ladosMisturados
        ? 'A intimação é para os dois lados. Confira qual é o seu cliente.'
        : info.provaveisClientes.isNotEmpty
        ? 'O Diário não diz quem cada advogado representa: '
              'confira no processo.'
        : '';
    return Container(
      key: const Key('detalhe-prazo-para'),
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 10),
      decoration: BoxDecoration(
        color: fixas.cartao,
        border: Border.all(color: fixas.borda),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Para quem é',
            style: tema.textTheme.labelMedium?.copyWith(
              color: cores.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          for (final parte in info.partes)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Wrap(
                spacing: 8,
                runSpacing: 2,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    parte.nome,
                    style: tema.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (parte.papel.isNotEmpty) EtiquetaDetalhe(parte.papel),
                  if (parte.provavelCliente)
                    EtiquetaDetalhe(
                      'Provável cliente',
                      key: Key('provavel-cliente-${parte.nome}'),
                      fundo: cores.tertiaryContainer,
                      frente: cores.onTertiaryContainer,
                    ),
                ],
              ),
            ),
          if (info.advogados.isNotEmpty)
            Text(
              [
                'Advogados intimados: ',
                if (monitorados.isEmpty)
                  info.advogados.first.advogado.nome
                else
                  monitorados.map((a) => a.nome).join(', '),
                if (monitorados.isEmpty && info.advogados.length > 1)
                  ' e +${info.advogados.length - 1}'
                else if (monitorados.isNotEmpty && outros > 0)
                  ' e +$outros',
              ].join(),
              key: const Key('detalhe-advogados-intimados'),
              style: tema.textTheme.bodyMedium,
            ),
          if (aviso.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              aviso,
              key: const Key('detalhe-prazo-para-aviso'),
              style: tema.textTheme.bodySmall?.copyWith(
                color: cores.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
