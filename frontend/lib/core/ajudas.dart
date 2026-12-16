/// Explicações de cada página, ditas pelo estagiário no botão "?" do topo.
/// Um só vocativo por "?" (chefe, chefe ou chefe, variando entre as
/// páginas), sempre na primeira fala.
abstract final class Ajudas {
  static const hoje = [
    'Aqui ficam as novidades, chefe: o que saiu no Diário com o seu nome ou '
        'a sua OAB desde ontem (ou desde o último aviso, se foi antes). As '
        'datas aparecem no botão do topo.',
    'Eu leio o Diário sozinho quando você abre o app ou volta para ele. Se '
        'quiser, toque em Atualizar: leio tudo o que saiu desde o último '
        'aviso até agora e mostro a hora da leitura.',
    'Toque numa publicação para ler tudo. Para marcar várias e fazer ZIP, PDF, '
        'pôr em pasta ou compartilhar, toque no botão Selecionar no topo (ou '
        'segure o dedo numa publicação, no celular).',
    'Para ver outro dia, toque na data.',
  ];

  static const buscar = [
    'Aqui eu procuro no que já separei para você, chefe. Funciona até sem '
        'internet.',
    'Digite um texto, o número do processo ou algo da sua anotação. Em Filtrar '
        'dá para escolher a categoria (intimação, citação...), o período, o '
        'tribunal ou só as não lidas.',
    'Em Ordenar dá para ver o prazo mais próximo primeiro. Conto dias úteis, '
        'pulo os feriados nacionais e o recesso de 20/12 a 20/01, mas feriados '
        'locais ficam de fora: confira sempre no texto.',
    'Para marcar várias publicações, toque em Selecionar no topo.',
    'No escritório, toque em Filtrar e escolha o advogado pelo nome (ou '
        'Todos) para ver as publicações e anotações de quem você quiser. Numa anotação, '
        'escreva @ e o nome do colega para ele receber uma notificação.',
    'Para procurar em todo o Diário oficial, de qualquer advogado, use a aba '
        'Geral. Eu leio o Diário sozinho; arrastar a lista para '
        'baixo também me faz ler de novo.',
  ];

  static const geral = [
    'Aqui eu procuro em todo o Diário oficial, de qualquer advogado ou parte, '
        'chefe. Precisa de internet.',
    'Não precisa preencher tudo: um campo já basta. O botão Pesquisar acende '
        'quando já tenho o suficiente.',
    'A palavra no texto funciona melhor junto com um nome, uma OAB ou um '
        'tribunal.',
    'Daqui só fica guardado o que você salvar.',
  ];

  static const salvas = [
    'Aqui ficam as publicações que você salvou, chefe.',
    'Crie pastas para organizar: "Prazos urgentes" ou o nome de um cliente, '
        'por exemplo. A pasta aparece como etiqueta na publicação.',
    'Nos três pontinhos da pasta dá para baixar um ZIP com os documentos '
        'originais, cada um com o título e o número do processo.',
    'Em Processos ficam os processos que você acompanha: tudo o que sai no '
        'Diário daquele processo, junto. Na publicação, toque em "Acompanhar".',
    'Em Clientes você acompanha uma parte: eu junto todos os processos em '
        'que ela aparece. Na publicação, abra "Cliente".',
  ];

  static const perfil = [
    'Aqui ficam as configurações, chefe. Em Conta: o advogado aberto, a sua '
        'conta e "Adicionar conta", para trocar de e-mail com um toque.',
    'Em Monitorar advogados você acompanha vários advogados com o mesmo '
        'e-mail. Em Personalização você escolhe o meu desenho e a minha cor.',
    'Eu leio o Diário sozinho. Na aba Conta dá para eu reler um período '
        'maior.',
    'Todo dia, no horário escolhido, mando por e-mail tudo o que saiu desde o '
        'último e-mail.',
  ];

  static const detalhe = [
    'Na aba Publicação ficam os dados, os itens que abrem e o texto, '
        'chefe. O botão ao lado do número do processo copia ele.',
    'Na aba Documento original você lê a publicação no documento oficial, do '
        'jeitinho que saiu.',
    'Em Exportar você compartilha ou baixa o PDF completo, com anotação e '
        'anexos, ou manda só o link.',
    'Na anotação dá para escrever e anexar fotos ou documentos. Fica salvo '
        'sozinho.',
  ];

  static const todas = [hoje, buscar, geral, salvas, perfil, detalhe];
}
