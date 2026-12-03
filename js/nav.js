/* =====================================================================
   NAVEGAÇÃO GLOBAL — um modelo só, duas apresentações

   Regra de produto:
     • PERMISSÃO decide o que a pessoa PODE abrir (B7.Perm.podeRota —
       papel + funções extras, a mesma guarda que o roteador usa);
     • FUNÇÃO OPERACIONAL decide o que aparece PRIMEIRO
       (B7.Perm.funcoesOperacionais: coordenador, videomaker, designer).
   Administrador é gestão/acesso, não persona operacional: admin puro
   não ganha "Meu trabalho" nem Painel — a casa dele é a Central B7.

   Desktop/tablet: barra lateral em grupos (Principal · Meu trabalho ·
   Operação · Mais ferramentas). Celular (≤760px): topo de vidro + barra
   inferior (até 4 destinos + "Mais") + folha "Mais". Mesma resolução de
   itens nos dois — só a apresentação muda.

   Nada aqui é segurança: esconder um item não bloqueia a rota; a guarda
   de rota (app.js) e o banco continuam valendo.
   ===================================================================== */

window.B7 = window.B7 || {};

B7.Nav = (function () {
  const esc = s => B7.UI.esc(s);
  /* 5.23.0: os ícones Phosphor do visual antigo saíram; o menu usa só a "Linha Espectro" abaixo (IC_ESP). */


  /* 5.18.0 identidade nova — ícones "Linha Espectro" (direção A, escolhida pelo Yury): traço de 1,8 fino e
     arredondado, cantos macios e um corte de 60° discreto onde a forma deixa (o B7). Desenho próprio, 24×24.
     No visual antigo continuam os Phosphor acima. .c = um detalhe cheio na cor do traço. */
  const E = (d, c) => '<svg class="esp-ic" viewBox="0 0 24 24" aria-hidden="true">' + d + (c ? '<circle class="c" cx="' + c[0] + '" cy="' + c[1] + '" r="' + (c[2] || 1.2) + '"/>' : '') + '</svg>';
  const IC_ESP = {
    painel: E('<path d="M3.5 17.5a8.5 8.5 0 0117 0"/><path d="M3.5 17.5h17"/><path d="M12 17.5l3.6-4.6"/>'),
    gestao: E('<path d="M3 20.5h18"/><path d="M5 20.5v-6h3.5v6"/><path d="M10.25 20.5V9h3.5v11.5"/><path d="M15.5 20.5v-8.2l3.5-2v10.2"/>'),
    central: E('<path d="M4 4h6v6H4z"/><path d="M4 14h6v6H4z"/><path d="M14 14h6v6h-6z"/><path d="M14 10l3.4-6H20v6z"/>'),
    clientes: E('<circle cx="9" cy="8" r="3.5"/><path d="M2.5 20c.8-3.5 3.4-5.5 6.5-5.5s5.7 2 6.5 5.5"/><path d="M15.6 4.9a3.4 3.4 0 010 6.3"/><path d="M17.6 14.6c2 .8 3.2 2.6 3.6 5.4"/>'),
    publicacoes: E('<path d="M20.5 3.5L3.5 10.3l6.8 3.4 3.4 6.8z"/><path d="M10.3 13.7l10.2-10.2"/>'),
    aprovacoes: E('<path d="M20.4 9.2A9 9 0 1116.2 4"/><path d="M8.2 12.4l2.8 2.8 5.4-5.8"/>'),
    kanban: E('<rect x="3" y="4" width="5" height="16" rx="1.5"/><rect x="10" y="4" width="5" height="10" rx="1.5"/><path d="M17 4h4v9l-4 2.4z"/>'),
    design: E('<path d="M14.5 4.5l5 5L8 21H3v-5z"/><path d="M12.5 6.5l5 5"/>'),
    video: E('<rect x="2.5" y="6" width="13" height="12" rx="3"/><path d="M15.5 10.5l6-3.5v10l-6-3.5"/>'),
    gravacoes: E('<path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13.2" r="3.4"/>', [17.6, 10.4, 1.3]),
    calendario: E('<path d="M3 7.5A2.5 2.5 0 015.5 5h13A2.5 2.5 0 0121 7.5V18a3 3 0 01-3 3H5.5A2.5 2.5 0 013 18.5z"/><path d="M3 10h18M8 3v4M16 3v4"/>'),
    oportunidades: E('<path d="M11 3l1.8 5.2L18 10l-5.2 1.8L11 17l-1.8-5.2L4 10l5.2-1.8z"/>'),
    trends: E('<path d="M3 17l6-6 4 4 7-7"/><path d="M15 8h5v5"/>'),
    roteiros: E('<path d="M5 3h9.5L19 7.5V21H5z"/><path d="M14 3v5h5"/><path d="M8.5 13h7M8.5 16.5h5"/>'),
    linhas: E('<path d="M9.5 6h11M9.5 12h11M9.5 18h11"/><circle class="c" cx="4.5" cy="12" r="1.2"/><circle class="c" cx="4.5" cy="18" r="1.2"/>', [4.5, 6, 1.6]),
    semanas: E('<path d="M3 7.5A2.5 2.5 0 015.5 5h13A2.5 2.5 0 0121 7.5V18a3 3 0 01-3 3H5.5A2.5 2.5 0 013 18.5z"/><path d="M3 10h18M8 3v4M16 3v4"/><path d="M7 15h10"/>'),
    legendas: E('<path d="M3 7.6L5.6 5H21v14H3z"/><path d="M10.6 10.3a2.1 2.1 0 100 3.4M16.6 10.3a2.1 2.1 0 100 3.4"/>'),
    projetos: E('<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M4 7.5l8 4.5 8-4.5M12 12v9"/>'),
    arquivados: E('<path d="M3 4h18v4H3z"/><path d="M5 8v12h14V8"/><path d="M10 12.5h4"/>'),
    operacoes: E('<path d="M3 5.6L5.6 3H21v18H3z"/><path d="M3 9h18M9 9v12"/>'),
    site: E('<circle cx="12" cy="12" r="9"/><path d="M3 12h18"/><path d="M12 3c2.5 2.5 3.8 5.6 3.8 9s-1.3 6.5-3.8 9c-2.5-2.5-3.8-5.6-3.8-9S9.5 5.5 12 3z"/>'),
    jogos: E('<path d="M7 8h10a4 4 0 014 4.5l-.6 4a2.5 2.5 0 01-4.3 1.3L14 16h-4l-2.1 1.8a2.5 2.5 0 01-4.3-1.3l-.6-4A4 4 0 017 8z"/><path d="M8 11v3M6.5 12.5h3"/>'),
    lixeira: E('<path d="M4 7h16M9 7V4.5h6V7"/><path d="M6 7l1 13h10l1-13"/>'),
    usuarios: E('<circle cx="10" cy="8" r="3.5"/><path d="M3.5 20c.8-3.5 3.4-5.5 6.5-5.5 1.6 0 3 .5 4.2 1.4"/><path d="M18.5 14v6M15.5 17h6"/>'),
    config: E('<circle cx="12" cy="12" r="3.2"/><path d="M12 2.5v3M12 18.5v3M2.5 12h3M18.5 12h3M5.3 5.3l2.1 2.1M16.6 16.6l2.1 2.1M5.3 18.7l2.1-2.1M16.6 7.4l2.1-2.1"/>'),
    atalhos: E('<path d="M3 8.6L5.6 6H21v12H3z"/><path d="M7 10.2h.01M10.5 10.2h.01M7 14h10"/>'),
    aovivo: E('<path d="M8 8a5.6 5.6 0 000 8M16 8a5.6 5.6 0 010 8M5 5a10 10 0 000 14M19 5a10 10 0 010 14"/>', [12, 12, 2.1]),
    mais: E('<circle cx="12" cy="12" r="9"/><circle class="c" cx="8" cy="12" r="1.1"/><circle class="c" cx="12" cy="12" r="1.1"/>', [16, 12, 1.3]),
    vercomo: E('<path d="M2.5 12S6 5.5 12 5.5 21.5 12 21.5 12 18 18.5 12 18.5 2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/>'),
    whatsapp: E('<path d="M12 3.5a8.5 8.5 0 00-7.4 12.7L3.5 20.5l4.4-1.1A8.5 8.5 0 1012 3.5z"/><circle class="c" cx="8.6" cy="12" r="1.05"/><circle class="c" cx="12" cy="12" r="1.05"/>', [15.4, 12, 1.2])
  };
  const IC = IC_ESP;

  /* ------------------------------------------------------------ itens
     Um registro por destino: rota, rótulo completo, rótulo curto (só a
     barra inferior usa — compressão de rótulo, não renomeação), ícone,
     prefixos de rota que o mantêm ativo em telas internas e a regra de
     acesso. */
  const perm = () => B7.Perm;
  const pode = r => !!(perm() && perm().podeRota(r));
  const papel = () => (B7.Auth && B7.Auth.papel && B7.Auth.papel()) || null;
  const ehAdmin = () => papel() === 'admin';
  /* 5.24.0: administrador de agência parceira não ganha os itens que o administrador da B7 tem sem módulo */
  const adminB7 = () => ehAdmin() && !(B7.Auth && B7.Auth.ehParceira && B7.Auth.ehParceira());

  const ITENS = {
    /* zzz266: Gestão — painel do dono, saúde dos clientes e pedidos (só admin) */
    gestao:      { rota: '#/gestao', rotulo: 'Gestão', curto: 'Gestão', id: 'nav-gestao', base: ['gestao'], pode: () => adminB7() },
    painel:      { rota: '#/painel', rotulo: 'Painel', curto: 'Painel', id: 'nav-painel', base: ['painel'],
                   pode: () => !!(perm() && perm().painelElegivel()) },
    /* Central: para o Designer (papel) a rota "#/" é a Central de Design;
       para o videomaker puro "#/" redireciona ao Painel, então some. */
    /* zzz269: o Panorama é a visão de gestão do mês, cliente a cliente —
       para a produção (fora o designer, cujo "#/" é a Central de Design)
       só aparece para quem tem o módulo Clientes */
    central:     { rota: '#/', rotulo: 'Panorama', curto: 'Panorama', base: [''],
                   pode: () => pode('') && !(papel() === 'videomaker' && perm().painelElegivel()) &&
                     (ehAdmin() || papel() === 'designer' || !perm().temModulo || perm().temModulo('clientes')) },
    clientes:    { rota: '#/clientes', rotulo: 'Clientes', curto: 'Clientes', base: ['clientes', 'cliente'], pode: () => pode('clientes') },
    /* zzz274: projetos avulsos (js/projetos.js) — só aparece quando existe algum */
    projetos:    { rota: '#/projetos', rotulo: 'Projetos avulsos', curto: 'Projetos', id: 'nav-projetos', base: ['projetos'],
                   pode: () => pode('projetos') && !!(B7.Projetos && B7.Projetos.temAlgum()) },
    publicacoes: { rota: '#/publicacoes', rotulo: 'Publicações do Dia', curto: 'Publicações', id: 'nav-publicacoes', base: ['publicacoes'], pode: () => pode('publicacoes') },
    aprovacoes:  { rota: '#/aprovacoes', rotulo: 'Aprovações', curto: 'Aprovações', id: 'nav-aprovacoes', base: ['aprovacoes'], pode: () => pode('aprovacoes') },
    kanban:      { rota: '#/kanban', rotulo: 'Produção', curto: 'Produção', id: 'nav-kanban', base: ['kanban'], pode: () => pode('kanban') },
    design:      { rota: '#/design', rotulo: 'Design', curto: 'Design', id: 'nav-design', base: ['design'], pode: () => pode('design') },
    legendas:    { rota: '#/legendas', rotulo: 'Legendas', curto: 'Legendas', id: 'nav-legendas', base: ['legendas'], pode: () => pode('legendas') },
    video:       { rota: '#/video', rotulo: 'Edição de vídeo', curto: 'Vídeo', id: 'nav-video', base: ['video'], pode: () => pode('video') },
    gravacoes:   { rota: '#/gravacoes', rotulo: 'Gravações', curto: 'Gravações', base: ['gravacoes', 'gravacao', 'diaria'], pode: () => pode('gravacoes') },
    calendario:  { rota: '#/calendario', rotulo: 'Calendário', curto: 'Calendário', id: 'nav-calendario', base: ['calendario'], pode: () => pode('calendario') },
    oportunidades: { rota: '#/oportunidades', rotulo: 'Oportunidades', curto: 'Oportunidades', id: 'nav-oportunidades', base: ['oportunidades'], pode: () => pode('oportunidades') },
    /* zzz170: WhatsApp dentro do sistema (js/whatsapp.js) — só equipe */
    whatsapp:    { rota: '#/whatsapp', rotulo: 'WhatsApp', curto: 'WhatsApp', id: 'nav-whatsapp', base: ['whatsapp'],
                   pode: () => !!(B7.Auth && B7.Auth.usuario() && !B7.Auth.ehCliente()) && pode('whatsapp') },
    trends:      { rota: '#/trends', rotulo: 'Trends', curto: 'Trends', id: 'nav-trends', base: ['trends'], pode: () => pode('trends') },
    roteiros:    { rota: '#/roteiros', rotulo: 'Roteiros', curto: 'Roteiros', base: ['roteiros'], pode: () => pode('roteiros') },
    linhas:      { rota: '#/linhas', rotulo: 'Linhas editoriais', curto: 'Linhas', base: ['linhas', 'linha'], pode: () => pode('linhas') },
    semanas:     { rota: '#/semanas', rotulo: 'Status semanal', curto: 'Status', base: ['semanas', 'semana'], pode: () => pode('semanas') },
    arquivados:  { rota: '#/arquivados', rotulo: 'Arquivados', curto: 'Arquivados', base: ['arquivados'], pode: () => pode('arquivados') },
    /* zzz297: só aparece com o modo entretenimento ligado (js/console.js) */
    jogos:       { rota: '#/jogos', rotulo: 'Jogos', curto: 'Jogos', base: ['jogos'], pode: () => !!(B7.Console && B7.Console.ligado()) },
    /* 4.38.0: dash de operações (js/operacoes.js) — equipe interna */
    operacoes:   { rota: '#/operacoes', rotulo: 'Operações', curto: 'Operações', base: ['operacoes'], pode: () => !!(B7.Auth && B7.Auth.usuario() && !B7.Auth.ehCliente()) && pode('operacoes') },
    /* 4.36.0: painel do site da agência (js/site-painel.js) — só admin */
    site:        { rota: '#/site', rotulo: 'Site', curto: 'Site', base: ['site'], pode: () => adminB7() || pode('site') },
    lixeira:     { rota: '#/lixeira', rotulo: 'Lixeira', curto: 'Lixeira', base: ['lixeira'], pode: () => pode('lixeira') },
    usuarios:    { rota: '#/usuarios', rotulo: 'Usuários e acessos', curto: 'Usuários', base: ['usuarios'], pode: () => pode('usuarios') },
    /* Configurações na lateral só para o admin (as preferências de todo
       mundo estão no menu da conta); Atalhos só faz sentido com teclado */
    config:      { rota: '#/config', rotulo: 'Configurações', curto: 'Configurações', id: 'nav-config', base: ['config'], pode: () => ehAdmin() && pode('config') },
    atalhos:     { acao: 'atalhos', rotulo: 'Atalhos', curto: 'Atalhos', id: 'nav-atalhos', base: [], pode: () => ehAdmin() },
    /* zzz284: só super admin / admin supremo — o botão nem aparece para os outros */
    aovivo:      { acao: 'aovivo', rotulo: 'Equipe ao vivo', curto: 'Ao vivo', id: 'nav-aovivo', base: [], pode: () => !!(B7.Auth && B7.Auth.superadmin && B7.Auth.superadmin()) }
  };

  /* --------------------------------------------------- prioridades
     O que cada função operacional faz no dia a dia. Só PRIORIZA: um item
     só aparece se ITENS[x].pode() deixar. */
  const MEU_TRABALHO = {
    coordenador: ['linhas', 'publicacoes', 'roteiros', 'gravacoes', 'aprovacoes'],
    videomaker:  ['video', 'legendas', 'gravacoes', 'roteiros', 'calendario'],
    designer:    ['design', 'linhas']
  };
  /* barra inferior: frequência > completude (máx. 3 além da casa) */
  const INFERIOR = {
    coordenador: ['publicacoes', 'linhas', 'aprovacoes', 'gravacoes'],
    videomaker:  ['video', 'gravacoes', 'calendario', 'roteiros'],
    designer:    ['design', 'linhas', 'calendario'],
    gestao:      ['kanban', 'clientes', 'gravacoes', 'publicacoes']   /* sem função operacional (ex.: admin puro) */
  };
  const OPERACAO = ['operacoes', 'clientes', 'projetos', 'publicacoes', 'aprovacoes', 'kanban', 'design', 'video', 'legendas', 'gravacoes', 'calendario', 'oportunidades',
                    'roteiros', 'trends', 'linhas', 'semanas'];
  /* Atalhos saiu da barra permanente: continua no menu da conta e na tecla "?" */
  /* zzz200: Usuários e acessos saiu da lateral e do "Mais": fica em
     Configurações → Admin → Pessoas e no menu da conta */
  /* zzz289: "Equipe ao vivo" saiu da barra — virou parte do "Visualizar como" */
  const FERRAMENTAS = ['site', 'jogos', 'arquivados', 'lixeira', 'config'];

  function rotuloDe(id) {
    if (id === 'central' && papel() === 'designer') return 'Central de Design';
    /* zzz269: para a produção, os nomes falam do trabalho, não da gestão */
    if (!ehAdmin() && PRODUCAO[id]) return PRODUCAO[id];
    return ITENS[id].rotulo;
  }
  const PRODUCAO = { central: 'Visão do mês' };
  function curtoDe(id) {
    if (id === 'central' && papel() === 'designer') return 'Central';
    return ITENS[id].curto;
  }
  const permitido = id => { try { return !!ITENS[id] && ITENS[id].pode(); } catch (e) { return false; } };

  /* round-robin entre as funções, na ordem fixa delas: quem tem duas
     funções recebe o 1º de cada antes do 2º de qualquer uma — nenhuma
     função "engole" a outra e o resultado é sempre o mesmo */
  function intercalar(listas) {
    const out = [];
    const max = Math.max(0, ...listas.map(l => l.length));
    for (let i = 0; i < max; i++) listas.forEach(l => { if (l[i] && !out.includes(l[i])) out.push(l[i]); });
    return out;
  }

  /* ================================================ RESOLVEDOR ÚNICO */
  function resolver() {
    if (!B7.Auth || !B7.Auth.usuario() || !perm()) return null;
    const funcoes = perm().funcoesOperacionais ? perm().funcoesOperacionais() : [];
    /* zzz119 — "Principal é só o meu Painel" (Kevin). O Panorama saiu do
       grupo Principal e abre a Operação. Exceções, para ninguém ficar sem
       casa: o designer (para ele "#/" é a Central de Design, a tela de
       trabalho dele) e quem não tem Painel (aí o Panorama é a casa). */
    const temPainel = permitido('painel');
    const centralEhCasa = papel() === 'designer' || !temPainel;
    const principal = (centralEhCasa ? ['painel', 'central', 'gestao', 'whatsapp'] : ['painel', 'gestao', 'whatsapp']).filter(permitido);
    const usados = new Set(principal);
    const trabalho = intercalar(funcoes.map(f => MEU_TRABALHO[f] || [])).filter(id => permitido(id) && !usados.has(id));
    trabalho.forEach(id => usados.add(id));
    const operacao = (centralEhCasa ? [] : ['central']).concat(OPERACAO).filter(id => permitido(id) && !usados.has(id));
    operacao.forEach(id => usados.add(id));
    const ferramentas = FERRAMENTAS.filter(permitido);

    /* barra inferior: a casa (Painel se houver; senão a Central) + até 3 */
    const casa = principal[0] || null;
    const prioridade = funcoes.length ? intercalar(funcoes.map(f => INFERIOR[f] || [])) : INFERIOR.gestao;
    const inferior = (casa ? [casa] : []);
    prioridade.concat(trabalho, operacao).forEach(id => {
      if (inferior.length < 4 && !inferior.includes(id) && permitido(id)) inferior.push(id);
    });
    return { funcoes, principal, trabalho, operacao, ferramentas, inferior, casa };
  }

  /* -------------------------------------------------- rota → item */
  function baseAtual() {
    return String(location.hash || '#/').replace(/^#\//, '').split(/[/?]/)[0];
  }
  function itemDaRota(base) {
    const b = base === undefined ? baseAtual() : base;
    /* 4.17.1: banco de roteiros (#/gravacao/banco-…) é da área Roteiros */
    if (base === undefined && /^#\/gravacao\/banco-/.test(location.hash || '')) return 'roteiros';
    /* #/ do designer (Central de Design) e do resto (Central B7) */
    for (const id of Object.keys(ITENS)) if ((ITENS[id].base || []).includes(b)) return id;
    return null;
  }

  /* ============================================== BARRA LATERAL */
  function linkLateral(id) {
    const it = ITENS[id], rot = rotuloDe(id);
    const attrs = (it.rota ? ' data-ir="' + it.rota + '"' : '') + (it.id ? ' id="' + it.id + '"' : '') +
      ' data-nav="' + id + '" aria-label="' + esc(rot) + '"';
    return '<a' + attrs + (it.rota ? ' href="' + it.rota + '"' : ' href="#" role="button"') + '>' + IC[id] + '<span>' + esc(rot) + '</span></a>';
  }
  /* ============================================ SANFONA (desktop)
     Os mesmos quatro grupos de sempre (Principal · Meu trabalho ·
     Operação · Mais ferramentas), agora em sanfona: UM grupo aberto por
     vez. Quem abre: 1) o grupo da rota atual; 2) o último aberto à mão
     (localStorage, só quando a rota não resolve); 3) Meu trabalho para
     quem tem função operacional, Principal para os demais.
     Fechar à mão o grupo da rota atual deixa um ponto discreto nele.
     Recolhida (ou tablet em trilho): em vez de uma coluna com todos os
     ícones, um ícone por GRUPO, que abre um painel flutuante ao lado. */
  const SVGN = p => '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true">' + p + '</svg>';
  const IC_GRUPO = {
    principal: "<svg class=\"phi phi-r\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M219.31,108.68l-80-80a16,16,0,0,0-22.62,0l-80,80A15.87,15.87,0,0,0,32,120v96a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8V160h32v56a8,8,0,0,0,8,8h64a8,8,0,0,0,8-8V120A15.87,15.87,0,0,0,219.31,108.68ZM208,208H160V152a8,8,0,0,0-8-8H104a8,8,0,0,0-8,8v56H48V120l80-80,80,80Z\"/></svg><svg class=\"phi phi-f\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M224,120v96a8,8,0,0,1-8,8H160a8,8,0,0,1-8-8V164a4,4,0,0,0-4-4H108a4,4,0,0,0-4,4v52a8,8,0,0,1-8,8H40a8,8,0,0,1-8-8V120a16,16,0,0,1,4.69-11.31l80-80a16,16,0,0,1,22.62,0l80,80A16,16,0,0,1,224,120Z\"/></svg>",
    trabalho: "<svg class=\"phi phi-r\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M216,56H176V48a24,24,0,0,0-24-24H104A24,24,0,0,0,80,48v8H40A16,16,0,0,0,24,72V200a16,16,0,0,0,16,16H216a16,16,0,0,0,16-16V72A16,16,0,0,0,216,56ZM96,48a8,8,0,0,1,8-8h48a8,8,0,0,1,8,8v8H96ZM216,72v41.61A184,184,0,0,1,128,136a184.07,184.07,0,0,1-88-22.38V72Zm0,128H40V131.64A200.19,200.19,0,0,0,128,152a200.25,200.25,0,0,0,88-20.37V200ZM104,112a8,8,0,0,1,8-8h32a8,8,0,0,1,0,16H112A8,8,0,0,1,104,112Z\"/></svg><svg class=\"phi phi-f\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M152,112a8,8,0,0,1-8,8H112a8,8,0,0,1,0-16h32A8,8,0,0,1,152,112Zm80-40V200a16,16,0,0,1-16,16H40a16,16,0,0,1-16-16V72A16,16,0,0,1,40,56H80V48a24,24,0,0,1,24-24h48a24,24,0,0,1,24,24v8h40A16,16,0,0,1,232,72ZM96,56h64V48a8,8,0,0,0-8-8H104a8,8,0,0,0-8,8Zm120,57.61V72H40v41.61A184,184,0,0,0,128,136,184,184,0,0,0,216,113.61Z\"/></svg>",
    operacao: "<svg class=\"phi phi-r\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M230.91,172A8,8,0,0,1,228,182.91l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,36,169.09l92,53.65,92-53.65A8,8,0,0,1,230.91,172ZM220,121.09l-92,53.65L36,121.09A8,8,0,0,0,28,134.91l96,56a8,8,0,0,0,8.06,0l96-56A8,8,0,1,0,220,121.09ZM24,80a8,8,0,0,1,4-6.91l96-56a8,8,0,0,1,8.06,0l96,56a8,8,0,0,1,0,13.82l-96,56a8,8,0,0,1-8.06,0l-96-56A8,8,0,0,1,24,80Zm23.88,0L128,126.74,208.12,80,128,33.26Z\"/></svg><svg class=\"phi phi-f\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M220,169.09l-92,53.65L36,169.09A8,8,0,0,0,28,182.91l96,56a8,8,0,0,0,8.06,0l96-56A8,8,0,1,0,220,169.09Z\"/><path d=\"M220,121.09l-92,53.65L36,121.09A8,8,0,0,0,28,134.91l96,56a8,8,0,0,0,8.06,0l96-56A8,8,0,1,0,220,121.09Z\"/><path d=\"M28,86.91l96,56a8,8,0,0,0,8.06,0l96-56a8,8,0,0,0,0-13.82l-96-56a8,8,0,0,0-8.06,0l-96,56a8,8,0,0,0,0,13.82Z\"/></svg>",
    ferramentas: "<svg class=\"phi phi-r\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M40,88H73a32,32,0,0,0,62,0h81a8,8,0,0,0,0-16H135a32,32,0,0,0-62,0H40a8,8,0,0,0,0,16Zm64-24A16,16,0,1,1,88,80,16,16,0,0,1,104,64ZM216,168H199a32,32,0,0,0-62,0H40a8,8,0,0,0,0,16h97a32,32,0,0,0,62,0h17a8,8,0,0,0,0-16Zm-48,24a16,16,0,1,1,16-16A16,16,0,0,1,168,192Z\"/></svg><svg class=\"phi phi-f\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M32,80a8,8,0,0,1,8-8H77.17a28,28,0,0,1,53.66,0H216a8,8,0,0,1,0,16H130.83a28,28,0,0,1-53.66,0H40A8,8,0,0,1,32,80Zm184,88H194.83a28,28,0,0,0-53.66,0H40a8,8,0,0,0,0,16H141.17a28,28,0,0,0,53.66,0H216a8,8,0,0,0,0-16Z\"/></svg>"
  };
  const CHEVRON = '<svg class="ng-seta" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>';
  const CHAVE_GRUPO = 'b7-nav-grupo';
  let G = { grupos: [], aberto: null, rota: null, funcoes: [] };

  function gruposDe(r) {
    /* zzz269: o administrador vê a casa como gestão; a equipe, como produção */
    const adm = ehAdmin();
    return [
      { id: 'principal', rotulo: adm ? 'Principal' : 'Meu dia', ids: r.principal },
      { id: 'trabalho', rotulo: 'Meu trabalho', ids: r.trabalho },
      { id: 'operacao', rotulo: adm ? (r.trabalho.length ? 'Operação' : 'Produção') : (r.trabalho.length ? 'Produção da equipe' : 'Produção'), ids: r.operacao },
      { id: 'ferramentas', rotulo: adm ? 'Mais ferramentas' : 'Mais', ids: r.ferramentas }
    ].filter(g => g.ids.length);            /* grupo sem item autorizado não existe */
  }
  function grupoHTML(g) {
    return '<section class="ng" data-grupo="' + g.id + '">' +
      '<button type="button" class="ng-cab" id="ng-cab-' + g.id + '" aria-expanded="false" aria-controls="ng-painel-' + g.id + '">' +
        '<span class="ng-tit">' + esc(g.rotulo) + '</span>' +
        '<i class="ng-ponto" aria-hidden="true"></i><span class="ng-leitor"></span>' + CHEVRON + '</button>' +
      '<div class="ng-painel" id="ng-painel-' + g.id + '" role="region" aria-labelledby="ng-cab-' + g.id + '">' +
        '<div class="ng-in"><div class="ng-lista">' + g.ids.map(linkLateral).join('') + '</div></div></div>' +
    '</section>';
  }
  function trilhoHTML() {
    return '<div class="nav-trilho" role="toolbar" aria-orientation="vertical" aria-label="Grupos de navegação">' +
      G.grupos.map(g => '<button type="button" class="ntr-bt" data-grupo-bt="' + g.id + '" aria-label="' + esc(g.rotulo) + '" aria-haspopup="true" aria-expanded="false">' +
        IC_GRUPO[g.id] + '<i class="ntr-ponto" aria-hidden="true"></i></button>').join('') + '</div>';
  }

  function montarLateral() {
    const nav = document.querySelector('.nav');
    const r = resolver();
    if (!nav || !r) return false;
    fecharFlyout(true);
    G = { grupos: gruposDe(r), aberto: null, rota: null, funcoes: r.funcoes };
    nav.innerHTML = '<div class="nav-acordeao">' + G.grupos.map(grupoHTML).join('') + '</div>' + trilhoHTML();
    nav.dataset.shell = 'interno';
    /* zzz115 — todos os grupos ficam abertos ao mesmo tempo (antes só um
       abria por vez e a barra ficava quase vazia). Cada grupo pode ser
       recolhido sozinho pelo título; a escolha fica guardada. */
    nav.classList.add('multi');
    const fechados = lerFechados();
    nav.querySelectorAll('.ng').forEach(sec => sec.classList.toggle('fechado', fechados.includes(sec.dataset.grupo)));
    nav.querySelectorAll('.ng-cab').forEach(b => b.onclick = () => {
      const sec = b.closest('.ng');
      sec.classList.toggle('fechado');
      try { localStorage.setItem(CHAVE_FECHADOS, JSON.stringify([...nav.querySelectorAll('.ng.fechado')].map(s => s.dataset.grupo))); } catch (e) {}
      ariaMulti(); marcarGrupoAtivo();
    });
    /* zzz116: recolhida, a barra mostra os ícones de cada destino (não
       mais um botão por grupo); o nome aparece numa dica ao passar */
    /* zzz118: ordem de cada peça de cima para baixo, para a cascata */
    nav.querySelectorAll('.ng-cab, .ng a').forEach((el, i) => el.style.setProperty('--n', i));
    nav.querySelectorAll('.ng a').forEach(a => {
      const dica = () => { if (document.body.classList.contains('recolhida')) B7.UI.dica(a, a.getAttribute('aria-label') || a.textContent.trim()); };
      a.addEventListener('mouseenter', dica);
      a.addEventListener('focus', dica);
      a.addEventListener('mouseleave', () => B7.UI.esconderDica());
      a.addEventListener('blur', () => B7.UI.esconderDica());
    });
    nav.querySelectorAll('.ntr-bt').forEach(b => {
      b.onclick = ev => alternarFlyout(b.dataset.grupoBt, b, ev.detail === 0);
      const dica = () => { if (!flyout || flyout.dataset.grupo !== b.dataset.grupoBt) B7.UI.dica(b, b.getAttribute('aria-label')); };
      b.addEventListener('mouseenter', dica);
      b.addEventListener('focus', dica);
      b.addEventListener('mouseleave', () => B7.UI.esconderDica());
      b.addEventListener('blur', () => B7.UI.esconderDica());
      b.addEventListener('keydown', e => {
        if (e.key !== 'ArrowDown' && e.key !== 'ArrowUp') return;
        e.preventDefault();
        const bts = [...nav.querySelectorAll('.ntr-bt')], i = bts.indexOf(b);
        (bts[(i + (e.key === 'ArrowDown' ? 1 : bts.length - 1)) % bts.length]).focus();
      });
    });
    /* zzz286: "Equipe ao vivo" é item de ação (href="#"), não navega — abre o painel.
       (antes o onclick estava em ligarDicas(), que não é chamada, e o link caía no Panorama) */
    nav.querySelectorAll('a[data-nav]').forEach(a => {
      if (ITENS[a.dataset.nav] && ITENS[a.dataset.nav].acao === 'aovivo')
        a.onclick = e => { e.preventDefault(); B7.AoVivo && B7.AoVivo.abrir(); };
    });
    sincronizar(true);
    marcarAtivo();
    return true;
  }

  /* qual grupo contém o destino atual? (o módulo marca .on; antes disso,
     a rota decide) */
  function grupoAtivo() {
    const on = document.querySelector('.nav .ng a.on');
    const id = (on && on.dataset.nav) || itemDaRota();
    const g = G.grupos.find(x => x.ids.includes(id));
    return g ? g.id : null;
  }
  function grupoPadrao() {
    let lembrado = null;
    try { lembrado = localStorage.getItem(CHAVE_GRUPO); } catch (e) {}
    const existe = id => G.grupos.some(g => g.id === id);
    if (lembrado && existe(lembrado)) return lembrado;
    if (G.funcoes.length && existe('trabalho')) return 'trabalho';
    return existe('principal') ? 'principal' : (G.grupos[0] && G.grupos[0].id) || null;
  }
  const CHAVE_FECHADOS = 'b7-nav-fechados';
  function lerFechados() {
    try { const v = JSON.parse(localStorage.getItem(CHAVE_FECHADOS) || '[]'); return Array.isArray(v) ? v : []; } catch (e) { return []; }
  }
  /* com todos abertos, "expandido" é simplesmente "não recolhido" */
  function ariaMulti() {
    const nav = document.querySelector('.nav.multi'); if (!nav) return;
    nav.querySelectorAll('.ng').forEach(sec => {
      const cab = sec.querySelector('.ng-cab'); if (cab) cab.setAttribute('aria-expanded', String(!sec.classList.contains('fechado')));
    });
  }
  function abrirGrupo(id, manual) {
    G.aberto = id;
    /* a rota entrou num grupo que a pessoa tinha recolhido: ele abre,
       para a tela atual nunca ficar escondida */
    if (id && !manual) {
      const alvo = document.querySelector('.nav.multi .ng[data-grupo="' + id + '"]');
      if (alvo) alvo.classList.remove('fechado');
    }
    document.querySelectorAll('.nav .ng').forEach(sec => {
      const ab = sec.dataset.grupo === id;
      sec.classList.toggle('aberto', ab);
      const cab = sec.querySelector('.ng-cab');
      cab.setAttribute('aria-expanded', String(ab));
    });
    if (manual) { try { if (id) localStorage.setItem(CHAVE_GRUPO, id); } catch (e) {} }
    ariaMulti();
    marcarGrupoAtivo();
  }
  /* ponto discreto no grupo (fechado) que contém a tela atual, e o
     mesmo sinal no ícone do grupo quando a barra está recolhida */
  function marcarGrupoAtivo() {
    const ativo = grupoAtivo();
    document.querySelectorAll('.nav .ng').forEach(sec => {
      const tem = sec.dataset.grupo === ativo;
      sec.classList.toggle('tem-ativo', tem);
      const leitor = sec.querySelector('.ng-leitor');
      const escondido = sec.closest('.nav.multi') ? sec.classList.contains('fechado') : !sec.classList.contains('aberto');
      if (leitor) leitor.textContent = tem && escondido ? ' (tela atual está aqui)' : '';
    });
    document.querySelectorAll('.nav .ntr-bt').forEach(b => b.classList.toggle('tem-ativo', b.dataset.grupoBt === ativo));
    document.querySelectorAll('.nav .ng a').forEach(a => { if (a.classList.contains('on')) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current'); });
  }
  /* chamado pelo marcarNav dos módulos e na troca de rota: a rota tem
     prioridade — se ela mudou e mora em outro grupo, esse grupo abre */
  /* B7.Perm.aplicarNavegacao ainda pode retirar itens do DOM depois da
     montagem: o modelo acompanha, e grupo que ficar vazio some inteiro */
  function podarVazios() {
    const nav = document.querySelector('.nav'); if (!nav) return;
    G.grupos = G.grupos.filter(g => {
      g.ids = g.ids.filter(id => nav.querySelector('.ng a[data-nav="' + id + '"]'));
      if (g.ids.length) return true;
      const sec = nav.querySelector('.ng[data-grupo="' + g.id + '"]'); if (sec) sec.remove();
      const bt = nav.querySelector('[data-grupo-bt="' + g.id + '"]'); if (bt) bt.remove();
      return false;
    });
  }
  function sincronizar(inicial) {
    podarVazios();
    if (!G.grupos.length) return;
    const rota = String(location.hash || '#/').split('?')[0];
    const mudou = rota !== G.rota;
    G.rota = rota;
    const ativo = grupoAtivo();
    if (inicial) abrirGrupo(ativo || grupoPadrao(), false);
    else if (mudou && ativo && ativo !== G.aberto) abrirGrupo(ativo, false);
    else marcarGrupoAtivo();
    if (mudou && !inicial) {
      /* item ativo fora da área visível da barra: traz para perto, sem
         rolar a página e só quando precisa */
      setTimeout(() => requestAnimationFrame(() => {   /* v3.1.1: mede junto com o quadro */
        const nav = document.querySelector('.nav'), a = nav && nav.querySelector('.ng.aberto a.on');
        if (!a || document.body.classList.contains('recolhida')) return;
        const rn = nav.getBoundingClientRect(), ra = a.getBoundingClientRect();
        if (ra.top < rn.top || ra.bottom > rn.bottom) nav.scrollTop += ra.top < rn.top ? ra.top - rn.top - 8 : ra.bottom - rn.bottom + 8;
      }), 200);
    }
  }

  /* ---------------------------------------- painel flutuante (recolhida)
     Vive no <body> (position:fixed): não entra na caixa de rolagem da
     barra, então não cria rolagem lateral. Abre por clique/Enter/Espaço;
     fecha ao navegar, clicar fora, Esc ou abrir outro grupo. */
  let flyout = null, flyoutBt = null;
  function alternarFlyout(id, bt, peloTeclado) {
    if (flyout && flyout.dataset.grupo === id) return fecharFlyout();
    abrirFlyout(id, bt, peloTeclado);
  }
  function abrirFlyout(id, bt, peloTeclado) {
    fecharFlyout(true);
    const g = G.grupos.find(x => x.id === id); if (!g) return;
    B7.UI.esconderDica();
    const el = document.createElement('div');
    el.className = 'nav-flyout';
    el.id = 'nav-flyout';
    el.dataset.grupo = id;
    el.setAttribute('role', 'group');
    el.setAttribute('aria-label', g.rotulo);
    const ativoId = (document.querySelector('.nav .ng a.on') || {}).dataset;
    el.innerHTML = '<div class="nf-tit">' + esc(g.rotulo) + '</div>' + g.ids.map(i => {
      const it = ITENS[i], on = ativoId && ativoId.nav === i;
      return '<a class="nf-item' + (on ? ' on' : '') + '"' + (on ? ' aria-current="page"' : '') + (it.rota ? ' href="' + it.rota + '" data-ir="' + it.rota + '"' : ' href="#" role="button"') + ' data-nf="' + i + '">' +
        IC[i] + '<span>' + esc(rotuloDe(i)) + '</span></a>';
    }).join('');
    document.body.appendChild(el);
    const rl = document.querySelector('.lateral').getBoundingClientRect(), rb = bt.getBoundingClientRect();
    const alt = el.offsetHeight;
    el.style.left = Math.round(rl.right + 8) + 'px';
    el.style.top = Math.round(Math.max(8, Math.min(rb.top - 6, window.innerHeight - alt - 8))) + 'px';
    requestAnimationFrame(() => el.classList.add('aberto'));
    flyout = el; flyoutBt = bt;
    bt.setAttribute('aria-expanded', 'true');
    bt.setAttribute('aria-controls', 'nav-flyout');
    bt.classList.add('aberto');
    el.querySelectorAll('[data-nf]').forEach(a => {
      if (ITENS[a.dataset.nf].acao === 'atalhos') a.onclick = e => { e.preventDefault(); fecharFlyout(); B7.UI.atalhos(); };
      if (ITENS[a.dataset.nf].acao === 'aovivo') a.onclick = e => { e.preventDefault(); fecharFlyout(); B7.AoVivo && B7.AoVivo.abrir(); };
    });
    el.addEventListener('keydown', e => {
      const links = [...el.querySelectorAll('a')], i = links.indexOf(document.activeElement);
      if (e.key === 'Escape') { e.preventDefault(); const b = flyoutBt; fecharFlyout(); if (b) b.focus(); }
      else if (e.key === 'ArrowDown') { e.preventDefault(); links[(i + 1) % links.length].focus(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); links[(i - 1 + links.length) % links.length].focus(); }
    });
    if (peloTeclado) { const a = el.querySelector('a.on') || el.querySelector('a'); if (a) a.focus(); }
  }
  function fecharFlyout(imediato) {
    if (!flyout) return;
    const el = flyout, bt = flyoutBt;
    flyout = null; flyoutBt = null;
    if (bt) { bt.setAttribute('aria-expanded', 'false'); bt.classList.remove('aberto'); }
    if (imediato) { el.remove(); return; }
    el.classList.remove('aberto');
    el.classList.add('saindo');
    setTimeout(() => el.remove(), 170);
  }
  document.addEventListener('mousedown', e => {
    if (flyout && !e.target.closest('.nav-flyout') && !e.target.closest('.ntr-bt')) fecharFlyout();
  });
  document.addEventListener('keydown', e => { if (e.key === 'Escape' && flyout && !flyout.contains(document.activeElement)) fecharFlyout(); });
  window.addEventListener('resize', () => fecharFlyout(true));
  window.addEventListener('hashchange', () => { fecharFlyout(); setTimeout(() => sincronizar(false), 0); });

  /* Recolhida: o nome do item vira dica flutuante (B7.UI.dica, fixa no
     documento — não alarga o contêiner de rolagem da barra).

     zzz48: esta função não é chamada, e é de propósito. Quando a barra
     recolhe, styles/nav.css esconde o acordeão inteiro
     (`body.recolhida .nav[data-shell="interno"] .nav-acordeao{display:none}`)
     e quem aparece é o trilho, cujos botões já ganham dica em
     montarLateral. Fica aqui porque volta a servir no dia em que a barra
     recolhida mostrar os itens em vez dos grupos. */
  function ligarDicas(nav) {
    nav.querySelectorAll('a').forEach(a => {
      const tx = () => (a.querySelector('span') || {}).textContent || '';
      const mostrar = () => { if (document.body.classList.contains('recolhida')) B7.UI.dica(a, tx()); };
      a.addEventListener('mouseenter', mostrar);
      a.addEventListener('focus', mostrar);
      a.addEventListener('mouseleave', () => B7.UI.esconderDica());
      a.addEventListener('blur', () => B7.UI.esconderDica());
    });
  }

  /* =========================================== CELULAR: BARRA INFERIOR */
  function montarInferior() {
    let barra = document.getElementById('nav-inferior');
    const r = resolver();
    if (!r || document.body.dataset.shell !== 'interno') { if (barra) barra.remove(); return; }
    if (!barra) {
      barra = document.createElement('nav');
      barra.id = 'nav-inferior';
      barra.className = 'nav-inferior';
      barra.setAttribute('aria-label', 'Navegação principal');
      document.body.appendChild(barra);
    }
    const itensInf = r.inferior.map(id =>
      '<li><a href="' + ITENS[id].rota + '" data-inf="' + id + '" aria-label="' + esc(rotuloDe(id)) + '">' +
        '<span class="ni-ic" aria-hidden="true">' + IC[id] + '</span><span class="ni-tx">' + esc(curtoDe(id)) + '</span></a></li>');
    barra.innerHTML = '<span class="ni-luz" aria-hidden="true"></span><ul>' + itensInf.join('') +
      '<li><button type="button" data-inf="mais" aria-haspopup="dialog" aria-label="Mais destinos">' +
        '<span class="ni-ic" aria-hidden="true">' + IC.mais + '</span><span class="ni-tx">Mais</span></button></li></ul>';
    barra.querySelector('[data-inf="mais"]').onclick = abrirMais;
    marcarAtivo();
    ligarDeslizeAbas();
    if (B7.Vidro) B7.Vidro.aplicar(barra);
  }

  /* zzz303: arrastar a tela para o lado vai para a aba vizinha da barra de
     baixo (Painel ↔ Vídeo ↔ Design…), como num app. Não briga com o que já
     arrasta de lado: carrosséis e faixas que rolam, o Calendário, as
     Publicações e o Kanban (que têm o próprio gesto), campos de texto,
     folhas abertas e o "voltar" da borda da tela. */
  const celular = () => window.matchMedia('(max-width: 760px)').matches;
  function ligarDeslizeAbas() {
    const p = document.getElementById('painel-dashboard');
    if (!p || p._deslize || !B7.Movimento || !B7.Movimento.deslizar) return;
    const abas = () => { const r = resolver(); return r ? r.inferior : []; };
    B7.Movimento.deslizar(p, () => p.querySelector(':scope > .conteudo') || p.firstElementChild, dir => {
      const l = abas(), i = l.indexOf(itemDaRota()), j = i + dir;
      if (i < 0 || j < 0 || j >= l.length || !ITENS[l[j]] || !ITENS[l[j]].rota) return false;
      /* data-vindo: a aba nova entra do lado certo, sem o morph com desfoque
         da troca de módulo (js/app.js) e sem as contagens de "estreia" */
      document.documentElement.dataset.vindo = dir > 0 ? 'dir' : 'esq';
      clearTimeout(ligarDeslizeAbas._t);
      ligarDeslizeAbas._t = setTimeout(() => { delete document.documentElement.dataset.vindo; }, 1200);
      location.hash = ITENS[l[j]].rota;
      return true;
    }, {
      semBorda: true, livre: true,
      ignorar: t => {
        if (!celular() || document.body.dataset.shell !== 'interno') return true;
        if (document.querySelector('.fundo-modal, .ni-folha.aberta')) return true;
        if (abas().indexOf(itemDaRota()) < 0) return true;
        const sel = window.getSelection && window.getSelection();
        if (sel && !sel.isCollapsed) return true;
        /* um módulo com o próprio arrastar de lado entre o dedo e a tela */
        for (let n = t; n && n !== p; n = n.parentElement) if (n._deslize || (n.dataset && 'semDeslize' in n.dataset)) return true;
        return !!(t.closest && t.closest('.kb-quadro, .kanban, [draggable="true"], .ed-linha-tempo, canvas, video'));
      }
    });
  }

  /* ------------------------------------------------ folha "Mais"
     zzz243 — quarta versão (Kevin: "faltou a identidade da B7"; a lista
     do iOS com ícones de arco-íris saiu). Topo no degradê da marca com o
     símbolo, saudação e o "Meu dia"; busca; "Usados por você" (os que a
     pessoa mais abre por aqui); grupos com título visível e ícones que
     percorrem o degradê da B7 de cima para baixo. */
  let folhaMais = null;
  const USO_MAIS = 'b7-mais-uso';
  const IC_EXTRA = {
    ajuda: "<svg class=\"phi phi-r\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M140,180a12,12,0,1,1-12-12A12,12,0,0,1,140,180ZM128,72c-22.06,0-40,16.15-40,36v4a8,8,0,0,0,16,0v-4c0-11,10.77-20,24-20s24,9,24,20-10.77,20-24,20a8,8,0,0,0-8,8v8a8,8,0,0,0,16,0v-.72c18.24-3.35,32-17.9,32-35.28C168,88.15,150.06,72,128,72Zm104,56A104,104,0,1,1,128,24,104.11,104.11,0,0,1,232,128Zm-16,0a88,88,0,1,0-88,88A88.1,88.1,0,0,0,216,128Z\"/></svg><svg class=\"phi phi-f\" viewBox=\"0 0 256 256\" aria-hidden=\"true\"><path d=\"M128,24A104,104,0,1,0,232,128,104.11,104.11,0,0,0,128,24Zm0,168a12,12,0,1,1,12-12A12,12,0,0,1,128,192Zm8-48.72V144a8,8,0,0,1-16,0v-8a8,8,0,0,1,8-8c13.23,0,24-9,24-20s-10.77-20-24-20-24,9-24,20v4a8,8,0,0,1-16,0v-4c0-19.85,17.94-36,40-36s40,16.15,40,36C168,125.38,154.24,139.93,136,143.28Z\"/></svg>"
  };
  function lerUso() { try { return JSON.parse(localStorage.getItem(USO_MAIS) || '{}') || {}; } catch (e) { return {}; } }
  function contarUso(id) {
    try { const u = lerUso(); u[id] = (u[id] || 0) + 1; localStorage.setItem(USO_MAIS, JSON.stringify(u)); } catch (e) {}
  }
  const semAcento = t => String(t || '').normalize('NFD').replace(/[̀-ͯ]/g, '').toLowerCase();
  function abrirMais() {
    const r = resolver(); if (!r) return;
    const ativo = itemDaRota();
    const fora = id => !r.inferior.includes(id);
    const ehCli = !!(B7.Auth && B7.Auth.ehCliente && B7.Auth.ehCliente());
    /* destinos extras que não moram na lateral */
    const EXTRA = {
      ajuda: { rota: '#/ajuda', rotulo: 'Ajuda', ic: IC_EXTRA.ajuda },
      prefs: { rota: '#/config', rotulo: 'Configurações', ic: IC.config }
    };
    const dados = id => ITENS[id] ? { rota: ITENS[id].rota, rotulo: rotuloDe(id), ic: IC[id], acao: ITENS[id].acao } : EXTRA[id];
    const naRota = id => { const d = dados(id); return d && d.rota && (location.hash || '#/').split('?')[0] === d.rota; };
    const item = (id, extra) => {
      const d = dados(id), on = ativo === id || (EXTRA[id] && naRota(id));
      return '<a class="nm-item' + (on ? ' on' : '') + '"' + (on ? ' aria-current="page"' : '') +
        (d.rota ? ' href="' + d.rota + '"' : ' href="#" role="button"') + ' data-mais="' + id + '"' + (extra || '') +
        ' data-busca="' + esc(semAcento(d.rotulo)) + '" title="' + esc(d.rotulo) + '">' +
        '<span class="nm-ic" aria-hidden="true">' + d.ic + '</span><span class="nm-tx">' + esc(ITENS[id] ? curtoDe(id) : d.rotulo) + '</span>' +
        (on ? '<span class="nm-aqui">Você está aqui</span>' : '') + '</a>';
    };
    const secao = (titulo, ids, extraHtml) => (ids.length || extraHtml) ? '<section class="nm-secao"><h4>' + titulo + '</h4><div class="nm-grade">' +
      ids.map(id => item(id)).join('') + (extraHtml || '') + '</div></section>' : '';
    const gestao = r.ferramentas.filter(id => ['usuarios', 'config'].includes(id));
    const ferr = r.ferramentas.filter(id => !gestao.includes(id) && id !== 'atalhos');
    const podeVerComo = ehAdmin() && B7.PreviaUsuario && B7.PreviaUsuario.abrirSeletor &&
      !(B7.Auth && B7.Auth.naContaDeOutro && B7.Auth.naContaDeOutro());
    /* quem não é administrador também chega às Configurações por aqui */
    const extrasFerr = (!gestao.includes('config') && !ehCli ? ['prefs'] : []).concat(B7.Ajuda ? ['ajuda'] : []);
    const html =
      /* Principal e Meu trabalho num grupo só: quase tudo deles já está na barra */
      secao('Para você', r.principal.concat(r.trabalho.filter(id => !r.principal.includes(id))).filter(fora)) +
      secao(r.trabalho.length ? 'Operação' : 'Produção', r.operacao.filter(fora)) +
      secao('Gestão', gestao) +
      secao('Ferramentas', ferr.concat(extrasFerr),
        podeVerComo ? '<a class="nm-item" href="#" role="button" data-vercomo data-busca="visualizar como outra pessoa"><span class="nm-ic" aria-hidden="true">' + IC.vercomo + '</span><span class="nm-tx">Visualizar como…</span></a>' : '');
    /* usados por você: até 4, só quem não está na barra de baixo */
    const todos = [].concat(r.principal, r.trabalho, r.operacao, r.ferramentas).filter(fora);
    const uso = lerUso();
    const usados = Object.keys(uso).filter(id => todos.includes(id) && uso[id] >= 2 && id !== 'atalhos')
      .sort((a, b) => uso[b] - uso[a]).slice(0, 4);
    const u = B7.Auth && B7.Auth.usuario && B7.Auth.usuario();
    const primeiro = String((u && (u.nome || u.username)) || '').trim().split(/\s+/)[0];
    const h = new Date().getHours();
    const sauda = (h < 5 ? 'Boa noite' : h < 12 ? 'Bom dia' : h < 18 ? 'Boa tarde' : 'Boa noite') + (primeiro ? ', ' + esc(primeiro) : '');
    const temHoje = B7.Hoje && !ehCli;
    const bt = document.querySelector('#nav-inferior [data-inf="mais"]');
    if (bt) bt.setAttribute('aria-expanded', 'true');
    folhaMais = B7.UI.modal(
      '<header class="nm-topo">' +
        '<div class="nm-topo-tx"><small>' + sauda + '</small><h3>O que você procura?</h3></div>' +
        '<button type="button" class="nm-fechar" data-fecha aria-label="Fechar"><svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg></button>' +
      '</header>' +
      '<label class="nm-busca"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/></svg>' +
        '<input type="search" placeholder="Buscar telas" autocomplete="off" enterkeyhint="go" aria-label="Buscar telas"></label>' +
      (temHoje ? '<button type="button" class="nm-hoje" data-hoje><span class="nm-hoje-ic" aria-hidden="true"><svg viewBox="0 0 24 24"><path d="M8 5v14l11-7z"/></svg></span>' +
        '<span class="nm-hoje-tx"><b>Meu dia em 30 segundos</b><small>O que entra no ar, gravações e atrasos</small></span>' +
        '<svg class="nm-hoje-seta" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg></button>' : '') +
      '<nav class="nm-corpo" aria-label="Mais destinos">' +
        (usados.length ? '<section class="nm-usados"><h4>Usados por você</h4><div class="nm-usados-fila">' +
          usados.map(id => '<a class="nm-chip" href="' + ITENS[id].rota + '" data-mais="' + id + '" title="' + esc(rotuloDe(id)) + '"><span class="nm-ic" aria-hidden="true">' + IC[id] + '</span><span class="nm-tx">' + esc(curtoDe(id)) + '</span></a>').join('') +
          '</div></section>' : '') +
        (html || '<p class="nm-vazio">Nada além da barra.</p>') +
        '<p class="nm-vazio nm-sem" hidden>Nenhuma tela com esse nome.</p>' +
      '</nav>',
      { classe: 'tp-folha nm-folha', aoFechar: () => { folhaMais = null; if (bt) bt.setAttribute('aria-expanded', 'false'); } });
    /* posição no degradê da marca (0 = violeta, 1 = magenta) e a cascata */
    const linhas = [...folhaMais.querySelectorAll('.nm-secao .nm-item')];
    linhas.forEach((a, i) => {
      a.style.setProperty('--i', Math.min(i, 16));
      a.style.setProperty('--k', linhas.length > 1 ? (i / (linhas.length - 1)).toFixed(3) : '0');
    });
    folhaMais.querySelectorAll('[data-mais]').forEach(a => a.onclick = e => {
      const id = a.dataset.mais, d = dados(id);
      e.preventDefault();
      if (ITENS[id]) contarUso(id);
      const m = folhaMais; if (m) m.fechar();
      if (d.acao === 'atalhos') return B7.UI.atalhos();
      if (d.acao === 'aovivo') return B7.AoVivo && B7.AoVivo.abrir();
      location.hash = d.rota;
    });
    const hj = folhaMais.querySelector('[data-hoje]');
    if (hj) hj.onclick = () => { const m = folhaMais; if (m) m.fechar(); setTimeout(() => B7.Hoje.abrir(), 120); };
    const vc = folhaMais.querySelector('[data-vercomo]');
    if (vc) vc.onclick = e => { e.preventDefault(); const m = folhaMais; if (m) m.fechar(); B7.PreviaUsuario.abrirSeletor(); };
    /* busca: filtra as linhas, some com grupos vazios; Enter abre a primeira */
    const caixa = folhaMais.querySelector('.modal');
    const q = folhaMais.querySelector('.nm-busca input'), corpo = folhaMais.querySelector('.nm-corpo');
    if (q) {
      q.oninput = () => {
        const t = semAcento(q.value).trim();
        /* a folha não encolhe enquanto filtra (nada pula embaixo do dedo) */
        if (caixa && !caixa.style.height) caixa.style.height = caixa.offsetHeight + 'px';
        corpo.classList.toggle('nm-procurando', !!t);
        let algum = false;
        corpo.querySelectorAll('.nm-secao').forEach(sec => {
          let n = 0;
          sec.querySelectorAll('.nm-item').forEach(a => { const ok = !t || a.dataset.busca.includes(t); a.hidden = !ok; if (ok) n++; });
          sec.hidden = !n; if (n) algum = true;
        });
        const sem = corpo.querySelector('.nm-sem'); if (sem) sem.hidden = algum || !t;
      };
      q.onkeydown = e => {
        if (e.key !== 'Enter') return;
        const prim = corpo.querySelector('.nm-secao:not([hidden]) .nm-item:not([hidden])');
        if (prim) { e.preventDefault(); prim.click(); }
      };
    }
    /* foco no próprio diálogo (leitor de tela anuncia; Tab entra na
       grade) — sem anel de foco pintado num item ao tocar e sem abrir o
       teclado sozinho */
    if (caixa) { caixa.tabIndex = -1; caixa.setAttribute('aria-label', 'Mais destinos'); caixa.focus({ preventScroll: true }); }
  }

  /* ------------------------------------------------ estado ativo
     Lateral: o módulo marca pelo próprio marcarNav (rota exata); aqui só
     cobrimos o que ninguém marcou. Barra inferior: pelo prefixo da rota —
     detalhe de demanda de vídeo deixa "Vídeo" aceso; rota que só existe
     no "Mais" acende o "Mais". */
  function marcarAtivo() {
    const barra = document.getElementById('nav-inferior');
    if (!barra) return;
    const id = itemDaRota();
    const naBarra = !!barra.querySelector('[data-inf="' + id + '"]');
    barra.querySelectorAll('[data-inf]').forEach(el => {
      const on = naBarra ? el.dataset.inf === id : (el.dataset.inf === 'mais' && !!id);
      el.classList.toggle('on', on);
      if (on && el.tagName === 'A') el.setAttribute('aria-current', 'page'); else el.removeAttribute('aria-current');
    });
    /* v3.1.1: mede no próximo quadro (sem forçar o recálculo da página) */
    cancelAnimationFrame(luzPedido);
    /* no computador a barra de baixo nem aparece: não mede nada */
    if (!window.matchMedia('(max-width: 760px)').matches) return;
    luzPedido = requestAnimationFrame(() => moverLuz(barra));
  }
  let luzPedido = 0;
  /* A luz do item ativo é UMA pílula que desliza de um item para o outro
     (só transform). Primeira vez, sem transição: nasce no lugar. */
  let luzPosta = false;
  let luzX = null;      /* última posição da luz (para saber o sentido da viagem) */
  function moverLuz(barra) {
    const luz = barra.querySelector('.ni-luz'), on = barra.querySelector('[data-inf].on .ni-ic');
    if (!luz) return;
    if (!on) { barra.classList.remove('com-luz'); return; }
    /* mede pelo item (sem transform) e pela posição de layout do ícone:
       o ícone ativo sobe 1px e cresce, e isso não pode mexer na luz */
    const li = on.closest('li');
    const rb = barra.getBoundingClientRect(), rl = li ? li.getBoundingClientRect() : on.getBoundingClientRect();
    if (!rb.width || !rl.width) return;
    if (!luzPosta) barra.classList.add('sem-trans');
    /* zzz102: a luz cobre o item inteiro (ícone + nome), como a cápsula
       da barra de abas do iOS — largura do item, centrada na altura dele */
    const w = Math.round(rl.width);
    luz.style.width = w + 'px';
    const h = luz.offsetHeight || 54;
    const x = rl.left - rb.left - barra.clientLeft;
    const y = rl.top - rb.top - barra.clientTop + (rl.height - h) / 2;
    /* zzj: viajando entre itens, a luz estica no sentido do movimento e
       deixa um rastro; o ícone que recebe dá um pulinho */
    const xAnt = luzX;
    luzX = Math.round(x);
    if (luzPosta && xAnt != null && Math.abs(luzX - xAnt) > 4 && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      luz.dataset.dir = luzX > xAnt ? '1' : '-1';
      luz.classList.remove('viaja'); void luz.offsetWidth; luz.classList.add('viaja');
      clearTimeout(luz._viaja); luz._viaja = setTimeout(() => luz.classList.remove('viaja'), 600);
      const svg = on.querySelector('svg');
      if (svg) { svg.classList.remove('pula'); void svg.offsetWidth; svg.classList.add('pula'); setTimeout(() => svg.classList.remove('pula'), 650); }
    }
    luz.style.transform = 'translate3d(' + Math.round(x) + 'px,' + Math.round(y) + 'px,0)';
    barra.classList.add('com-luz');
    if (!luzPosta) { luz.offsetWidth; requestAnimationFrame(() => barra.classList.remove('sem-trans')); luzPosta = true; }
  }
  window.addEventListener('resize', () => { const b = document.getElementById('nav-inferior'); if (b) { luzPosta = false; moverLuz(b); } }, { passive: true });
  window.addEventListener('hashchange', () => { marcarAtivo(); if (folhaMais) folhaMais.fechar(); });

  /* Topo do celular: com conteúdo passando por baixo, o vidro fica mais
     denso e ganha um filete. Um ouvinte passivo, uma classe, um rAF. */
  (function () {
    let pedido = 0;
    document.addEventListener('scroll', e => {
      const p = e.target;
      if (!p || p.id !== 'painel-dashboard' || pedido) return;
      pedido = requestAnimationFrame(() => {
        pedido = 0;
        document.body.classList.toggle('painel-rolou', p.scrollTop > 6);
      });
    }, { capture: true, passive: true });
    window.addEventListener('hashchange', () => document.body.classList.remove('painel-rolou'));
  })();

  /* -------------------------------------------- teclado virtual
     Com o teclado aberto a barra inferior sai de cena: não cobre o
     campo ativo nem briga com a folha/diálogo. */
  (function () {
    const vv = window.visualViewport;
    const checar = () => {
      const aberto = !!vv && (window.innerHeight - vv.height) > 150;
      document.body.classList.toggle('teclado-aberto', aberto);
    };
    if (vv) vv.addEventListener('resize', checar);
    document.addEventListener('focusin', checar);
    document.addEventListener('focusout', () => setTimeout(checar, 60));
  })();

  /* --------------------------------------- tablet: barra em trilho
     Entre 761 e 1080px a barra lateral fica fixa só com ícones (em vez
     de gaveta): a preferência de recolher do desktop não é alterada. */
  function aplicarLargura() {
    if (document.body.dataset.shell !== 'interno') return;
    let tablet = false;
    try { tablet = window.matchMedia('(min-width:761px) and (max-width:1080px)').matches; } catch (e) {}
    const pref = !!(B7.pref && B7.pref.ler('sidebar_recolhida', false));
    document.body.classList.toggle('trilho-tablet', tablet);
    fecharFlyout(true);
    document.body.classList.toggle('recolhida', tablet || pref);
    if (B7.moverTrilha) setTimeout(() => B7.moverTrilha(), 0);
  }
  try { window.matchMedia('(min-width:761px) and (max-width:1080px)').addEventListener('change', aplicarLargura); } catch (e) {}

  /* 4.49.0: o gradiente da marca usado no fundo dos ícones ativos (fill:url(#b7-duo)) */
  function gradienteIcones() {
    if (document.getElementById('b7-duo-defs')) return;
    const d = document.createElement('div');
    d.id = 'b7-duo-defs'; d.setAttribute('aria-hidden', 'true');
    d.style.cssText = 'position:absolute;width:0;height:0;overflow:hidden';
    d.innerHTML = '<svg width="0" height="0"><defs>' +
      '<linearGradient id="b7-duo" x1="0" y1="0" x2="1" y2="1"><stop class="b7-duo-a" offset="0" stop-color="#8B5CF6"/><stop class="b7-duo-b" offset="1" stop-color="#F0469C"/></linearGradient>' +
      '</defs></svg>';
    document.body.appendChild(d);
  }
  function montar() {
    gradienteIcones();
    const ok = montarLateral();
    montarInferior();
    aplicarLargura();
    return ok;
  }

  return { sincronizar, fecharFlyout, montar, montarLateral, montarInferior, aplicarLargura, marcarAtivo, resolver, itemDaRota, abrirMais, rotuloDe, ITENS };
})();
