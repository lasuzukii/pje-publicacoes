// "Para quem é": de quem é o prazo (pelo texto do ato ou, sem pista, pelo
// Diário), o papel de cada parte, o provável cliente e de onde saiu isso. Os advogados intimados ficam só na
// seção "Advogados" do detalhe, para não repetir.
import 'package:material_ui/material_ui.dart';

import '../../core/prazo_para.dart';
import '../../core/tema.dart';
import 'detalhe_widgets.dart';
import '../../core/raios.dart';

class PrazoParaPainel extends StatefulWidget {
  const PrazoParaPainel(this.info, {super.key});
  final PrazoPara info;

  @override
  State<PrazoParaPainel> createState() => _PrazoParaPainelState();
}

class _PrazoParaPainelState extends State<PrazoParaPainel> {
  /// Mais de [PrazoPara.limite] partes: mostra as primeiras e um botão
  /// para ver todas.
  bool _todas = false;

  @override
  Widget build(BuildContext context) {
    final info = widget.info;
    final partes = _todas ? info.ordenadas : info.primeiras;
    final tema = Theme.of(context);
    final cores = tema.colorScheme;
    final fixas = CoresFixas.de(context);
    final aviso = info.ladosMisturados && !info.indefinido
        ? 'O Diário intimou os dois lados e não diz quem cada advogado '
              'representa: confira se é o seu cliente.'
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
        borderRadius: Raios.bGrande,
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
          if (info.indefinido)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Não dá para saber pelo texto',
                key: const Key('detalhe-prazo-para-indefinido'),
                style: tema.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          Text(
            info.explicacao,
            key: const Key('detalhe-prazo-para-origem'),
            style: tema.textTheme.bodySmall?.copyWith(
              color: cores.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 6),
          for (final parte in partes)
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
          if (info.escondidas > 0)
            TextButton(
              key: const Key('detalhe-prazo-para-mais'),
              style: TextButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                minimumSize: const Size(0, 36),
                visualDensity: VisualDensity.compact,
              ),
              onPressed: () => setState(() => _todas = !_todas),
              child: Text(
                _todas ? 'Ver menos' : 'Ver todas (+${info.escondidas})',
              ),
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
