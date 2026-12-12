import 'dart:typed_data';

import 'package:printing/printing.dart';

/// Transforma o PDF em imagens PNG (uma por página). Trocado nos testes,
/// porque o `printing` depende da plataforma.
typedef RasterizadorPdf = Stream<Uint8List> Function(Uint8List pdf);

RasterizadorPdf rasterizarPdf = (pdf) =>
    Printing.raster(pdf, dpi: 120).asyncMap((pagina) => pagina.toPng());
