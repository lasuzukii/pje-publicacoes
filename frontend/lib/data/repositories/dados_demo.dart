// Dados fictícios do modo demonstração (FakePjeRepository).
import 'dart:typed_data';

import '../models/publicacao.dart';

const advogadaDemo = AdvogadoPublicacao(
  nome: 'MARIA SOUZA',
  numeroOab: '123456',
  ufOab: 'SP',
);
const outrosAdvogadosDemo = [
  AdvogadoPublicacao(nome: 'CARLOS PEREIRA', numeroOab: '98765', ufOab: 'RJ'),
  AdvogadoPublicacao(nome: 'FERNANDA LIMA', numeroOab: '55443', ufOab: 'MG'),
  AdvogadoPublicacao(nome: 'ROBERTO NUNES', numeroOab: '20202', ufOab: 'SP'),
];
const tribunaisDemo = {
  'TJSP': (
    '8.26',
    [
      '1ª Vara Cível do Foro Central',
      '3ª Vara da Família e Sucessões',
      '2ª Vara Empresarial',
    ],
  ),
  'TJRJ': ('8.19', ['5ª Vara Cível da Capital', '1º Juizado Especial Cível']),
  'TRF3': ('4.03', ['1ª Vara Federal de São Paulo', '6ª Turma']),
  'TRT2': ('5.02', ['10ª Vara do Trabalho de São Paulo', '4ª Turma']),
  'TJMG': ('8.13', ['2ª Vara Cível de Belo Horizonte']),
  'TJPR': ('8.16', ['Vara da Fazenda Pública de Curitiba']),
};
const classesDemo = [
  'PROCEDIMENTO COMUM CÍVEL', 'EXECUÇÃO DE TÍTULO EXTRAJUDICIAL', //
  'CUMPRIMENTO DE SENTENÇA', 'AÇÃO TRABALHISTA - RITO ORDINÁRIO',
  'MANDADO DE SEGURANÇA', 'DIVÓRCIO LITIGIOSO', 'APELAÇÃO CÍVEL',
];
const partesDemo = [
  'JOÃO DA SILVA', 'ANA PAULA OLIVEIRA', 'BANCO EXEMPLO S.A.', //
  'CONSTRUTORA HORIZONTE LTDA', 'JOSÉ CARLOS DE SOUZA',
  'MUNICÍPIO DE SÃO PAULO', 'EMPRESA DE ENERGIA ALFA S.A.',
  'PEDRO HENRIQUE ALMEIDA', 'LÚCIA FERREIRA', 'SEGURADORA BETA S.A.',
];
const modelosDemo = [
  (
    'Intimação',
    'Despacho',
    'Fica a parte autora intimada, por seu advogado, para se manifestar sobre a contestação no prazo de 15 (quinze) dias.',
  ),
  (
    'Intimação',
    'Decisão',
    'Vistos. Presentes os requisitos legais, defiro a tutela de urgência requerida para determinar que a parte ré se abstenha de incluir o nome de {A} nos cadastros de inadimplentes, sob pena de multa diária de R\$ 500,00. Intimem-se.',
  ),
  (
    'Intimação',
    'Ato ordinatório',
    'Designo audiência de conciliação para o dia {D}, às 14h00, a ser realizada por videoconferência. Ficam as partes intimadas na pessoa de seus advogados.',
  ),
  (
    'Intimação',
    'Despacho',
    'Intime-se a parte executada, {B}, para pagamento do débito no prazo de 15 (quinze) dias, sob pena de multa de 10% e honorários de 10%.',
  ),
  (
    'Intimação',
    'Sentença',
    'Ante o exposto, JULGO PROCEDENTE o pedido formulado por {A} em face de {B}, para condenar a ré ao pagamento de indenização por danos morais. Custas pela ré. P.R.I.',
  ),
  (
    'Intimação',
    'Acórdão',
    'Acordam os desembargadores, por unanimidade, em negar provimento ao recurso, mantida a sentença por seus próprios fundamentos.',
  ),
  (
    'Intimação',
    'Despacho',
    'Manifeste-se a parte autora sobre o laudo pericial juntado aos autos, no prazo de 15 (quinze) dias.',
  ),
  (
    'Citação',
    'Despacho',
    'Cite-se a parte ré, {B}, para, querendo, apresentar contestação no prazo legal.',
  ),
  (
    'Edital',
    'Edital',
    'EDITAL DE INTIMAÇÃO com prazo de 20 dias. Faz saber a {B}, em lugar incerto, que fica intimada do bloqueio de valores realizado nos autos.',
  ),
  (
    'Notificação',
    'Ato ordinatório',
    'Ficam as partes intimadas do retorno dos autos do Tribunal. Requeiram o que de direito no prazo de 5 (cinco) dias.',
  ),
];

/// PDF mínimo e válido de uma página com uma linha de texto (só ASCII).
Uint8List pdfDeExemplo(String linha) {
  final texto = linha.replaceAll(RegExp(r'[()\\]'), '');
  final conteudo = 'BT /F1 14 Tf 60 780 Td ($texto) Tj ET';
  final objetos = [
    '<< /Type /Catalog /Pages 2 0 R >>',
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>',
    '<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 842] '
        '/Resources << /Font << /F1 4 0 R >> >> /Contents 5 0 R >>',
    '<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica >>',
    '<< /Length ${conteudo.length} >>\nstream\n$conteudo\nendstream',
  ];
  final b = StringBuffer('%PDF-1.4\n');
  final posicoes = <int>[];
  for (var i = 0; i < objetos.length; i++) {
    posicoes.add(b.length);
    b.write('${i + 1} 0 obj\n${objetos[i]}\nendobj\n');
  }
  final xref = b.length;
  b.write('xref\n0 ${objetos.length + 1}\n0000000000 65535 f \n');
  for (final p in posicoes) {
    b.write('${p.toString().padLeft(10, '0')} 00000 n \n');
  }
  b.write(
    'trailer\n<< /Size ${objetos.length + 1} /Root 1 0 R >>\n'
    'startxref\n$xref\n%%EOF\n',
  );
  return Uint8List.fromList(b.toString().codeUnits);
}
