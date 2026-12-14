/* =====================================================================
   TOPO GLOBAL — uma barra só, para todo mundo

   Hierarquia (desktop):  [Buscar no B7…  Ctrl K]  ·····  [estado de
   salvamento, só quando importa] [sino] [conta] [+ Criar]
   Celular: mesma lógica, outra composição — busca vira ícone, o meio
   mostra onde a pessoa está, e Criar/Conta abrem em folha (bottom sheet,
   o próprio B7.UI.modal, que no celular já sobe de baixo).

   Não existe "topo do admin", "topo do videomaker"… O papel só muda:
     • as ações de Criar (resolvidas por PERMISSÃO — B7.Perm.podeRota +
       a mesma checagem que a tela dona do fluxo faz antes de mostrar o
       botão dela), sem duplicar quando duas funções dão a mesma ação;
     • os destinos e o rótulo das funções no menu da conta.
   Nada disso é segurança: o banco e a guarda de rota continuam valendo.
   ===================================================================== */

window.B7 = window.B7 || {};

B7.Topo = (function () {
  const esc = s => B7.UI.esc(s);
  const ehCelular = () => { try { return window.matchMedia('(max-width: 760px)').matches; } catch (e) { return false; } };
  const ehMac = /Mac|iPhone|iPad/.test(navigator.platform || navigator.userAgent || '');

  const IC = {
    ia: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M10 4.6l1.6 4.3a1.5 1.5 0 0 0 .9.9l4.3 1.6-4.3 1.6a1.5 1.5 0 0 0-.9.9L10 18.2l-1.6-4.3a1.5 1.5 0 0 0-.9-.9L3.2 11.4l4.3-1.6a1.5 1.5 0 0 0 .9-.9z"/><path d="M18 3.5v4M16 5.5h4M18.5 15.5v3M17 17h3"/></svg>',
    mais: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round"><path d="M12 5v14M5 12h14"/></svg>',
    seta: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round"><path d="M6 9l6 6 6-6"/></svg>',
    grav: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3.5" y="4.5" width="17" height="15.5" rx="3.2"/><path d="M3.5 9.6h17M8.4 4.8L6.8 9.4M13.2 4.8l-1.6 4.6M18 4.8l-1.6 4.6"/></svg>',
    video: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="6.5" width="12.5" height="11" rx="3.1"/><path d="M15 10.7l4.8-3a.8.8 0 0 1 1.2.7v7.2a.8.8 0 0 1-1.2.7l-4.8-3z"/></svg>',
    linha: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3.5" y="4.5" width="17" height="16" rx="3.6"/><path d="M3.5 9.5h17M8 2.8v3M16 2.8v3M7.5 13.5h4M7.5 17h7"/></svg>',
    design: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><rect x="3.5" y="4.5" width="17" height="15" rx="3.6"/><path d="M4.6 16.4l4-4a1.5 1.5 0 0 1 2.1 0l2.3 2.3 1.6-1.6a1.5 1.5 0 0 1 2.1 0l2.7 2.7M15.4 9.2h.01"/></svg>',
    kanban: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3.5" y="4" width="4.7" height="16" rx="1.9"/><rect x="9.65" y="4" width="4.7" height="11" rx="1.9"/><rect x="15.8" y="4" width="4.7" height="7" rx="1.9"/></svg>',
    semana: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3.5" y="4.5" width="17" height="16" rx="3.6"/><path d="M3.5 9.5h17M8 2.8v3M16 2.8v3M7.5 13h3M13.5 13h3M7.5 16.5h3"/></svg>',
    cliente: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="9.3" cy="8" r="3.4"/><path d="M3.1 19.2a6.2 6.2 0 0 1 12.4 0 .8.8 0 0 1-.8.8H3.9a.8.8 0 0 1-.8-.8z"/><path d="M19 8.2v5.2M21.6 10.8h-5.2"/></svg>',
    olho: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M2.5 12s3.4-6.5 9.5-6.5 9.5 6.5 9.5 6.5-3.4 6.5-9.5 6.5S2.5 12 2.5 12z"/><circle cx="12" cy="12" r="3"/></svg>',
    ajuda: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.6"/><path d="M9.6 9.4a2.5 2.5 0 1 1 3.6 2.2c-.8.4-1.2 1-1.2 1.8"/><path d="M12 16.6h.01"/></svg>',
    suporte: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4.5 6.5A2.5 2.5 0 0 1 7 4h10a2.5 2.5 0 0 1 2.5 2.5v7A2.5 2.5 0 0 1 17 16h-5.2L8 19.4V16H7a2.5 2.5 0 0 1-2.5-2.5z"/><path d="M9 9.2h6M9 12h3.5"/></svg>',
    perfil: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="8" r="3.6"/><path d="M5 19.6a7 7 0 0 1 14 0 .9.9 0 0 1-.9.9H5.9a.9.9 0 0 1-.9-.9z"/></svg>',
    config: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 6h10M18 6h2M4 12h4M12 12h8M4 18h12M20 18h0"/><circle cx="16" cy="6" r="2"/><circle cx="10" cy="12" r="2"/><circle cx="18" cy="18" r="2"/></svg>',
    coroa: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M3.5 8l4.2 3.6L12 5l4.3 6.6L20.5 8l-1.6 10H5.1z"/><path d="M5.5 21h13"/></svg>',
    usuarios: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="9" cy="8" r="3.4"/><path d="M2.8 19.2a6.2 6.2 0 0 1 12.4 0 .8.8 0 0 1-.8.8H3.6a.8.8 0 0 1-.8-.8z"/><path d="M15.8 4.9a3.4 3.4 0 0 1 0 6.2M17.9 13.7a6 6 0 0 1 3.4 5.5.8.8 0 0 1-.8.8h-1.3"/></svg>',
    teclado: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="2.5" y="5.5" width="19" height="13" rx="3.2"/><path d="M7 10h.01M10.3 10h.01M13.7 10h.01M17 10h.01M8 14.2h8"/></svg>',
    abertura: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><circle cx="12" cy="12" r="8.6"/><path d="M10.3 8.8a.6.6 0 0 1 .9-.5l4.7 3.2a.6.6 0 0 1 0 1l-4.7 3.2a.6.6 0 0 1-.9-.5z"/></svg>',
    sair: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M14 4.5h3A2.5 2.5 0 0 1 19.5 7v10a2.5 2.5 0 0 1-2.5 2.5h-3"/><path d="M10 15.5L6.5 12 10 8.5M6.5 12H15"/></svg>',
    sistema: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><rect x="3" y="4.5" width="18" height="12.5" rx="3"/><path d="M9 20.2h6M12 17v3.2"/></svg>',
    sol: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><circle cx="12" cy="12" r="4.2"/><path d="M12 2.5v2M12 19.5v2M4.2 4.2l1.4 1.4M18.4 18.4l1.4 1.4M2.5 12h2M19.5 12h2M4.2 19.8l1.4-1.4M18.4 5.6l1.4-1.4"/></svg>',
    lua: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M20 14.5A8.2 8.2 0 0 1 9.5 4 8.5 8.5 0 1 0 20 14.5z"/></svg>'
  };

  /* =================================================================
     CRIAR — resolvedor central de ações
     Cada ação existe UMA vez aqui, com:
       • pode(): a permissão real — a rota do módulo dono do fluxo
         (B7.Perm.podeRota já faz a união papel + função extra) e, quando
         a própria tela restringe o botão dela, a mesma regra;
       • fazer(): o fluxo canônico que já existe (nenhum fluxo novo).
     Como a lista é de AÇÕES e não de papéis, a união de funções nunca
     duplica: "Nova gravação" vale uma vez, venha do admin ou do
     coordenador. Sem sessão ou sem B7.Perm → lista vazia (falha segura).
     ================================================================= */
  /* Criar exige poder editar no módulo (zzz215: nível Ver não cria) */
  const podeRota = r => !!(B7.Perm && B7.Perm.podeRota(r)) &&
    !(B7.Perm.moduloDaRota && B7.Perm.moduloDaRota(r) && !B7.Perm.podeNivel(B7.Perm.moduloDaRota(r), 'editar'));
  /* zzz269: criar é uma AÇÃO com permissão própria (B7.Perm.pode); abrir a tela continua sendo a rota */
  const podeAcao = (r, acao) => !!(B7.Perm && B7.Perm.podeRota(r)) && (B7.Perm.pode ? B7.Perm.pode(acao) : podeRota(r));
  const ehEquipe = () => !!(B7.Auth && B7.Auth.ehEquipe && B7.Auth.ehEquipe());

  /* Abre a tela dona do fluxo e aciona o MESMO botão que a pessoa
     clicaria nela — assim o modal nasce com os dados que a tela carrega
     (clientes, pacotes, competência…), sem uma segunda versão dele. */
  function naTelaClicar(hash, seletor) {
    const clicar = () => {
      const inicio = Date.now();
      (function tentar() {
        /* zzz48: só clica se a pessoa ainda estiver na tela que pediu.
           Antes a busca continuava por 8s mesmo depois de ela navegar
           para outro lugar — e se voltasse nesse intervalo, o modal
           abria sozinho, sem ninguém ter pedido. */
        if ((location.hash || '#/').split('?')[0] !== hash) return;
        const b = document.querySelector(seletor);
        if (b) return b.click();
        if (Date.now() - inicio < 8000) setTimeout(tentar, 120);
      })();
    };
    const atual = (location.hash || '#/').split('?')[0];
    if (atual === hash) clicar();
    else { location.hash = hash; clicar(); }
  }

  const ACOES = [
    { id: 'gravacao', rotulo: 'Nova gravação', dica: 'agenda e roteiros de um cliente', ic: IC.grav,
      contexto: ['gravacoes', 'gravacao', 'roteiros'],
      /* zzz64: ver a área de Gravações não é poder criar — criar é da equipe */
      pode: () => podeAcao('gravacoes', 'gravacao.criar'),
      fazer: () => B7.Dashboard.modalNovaGravacao() },
    { id: 'video', rotulo: 'Nova demanda de vídeo', dica: 'edição a partir de uma gravação', ic: IC.video,
      contexto: ['video'],
      pode: () => podeAcao('video', 'video.criar'),
      fazer: () => naTelaClicar('#/video', '#vd-nova') },
    { id: 'linha', rotulo: 'Nova linha editorial', dica: 'planejamento de um mês', ic: IC.linha,
      contexto: ['linhas', 'linha'],
      pode: () => podeAcao('linhas', 'linha.editar') && !!(B7.Conteudo && B7.Conteudo.novaLinha) &&
        !(B7.Conteudo.souDesignerSomenteLeitura && B7.Conteudo.souDesignerSomenteLeitura()),
      fazer: () => B7.Conteudo.novaLinha() },
    /* a tela de Design só mostra "+ Nova demanda de Design" para a equipe */
    { id: 'design', rotulo: 'Nova demanda de Design', dica: 'peça avulsa fora da linha', ic: IC.design,
      contexto: ['design'],
      pode: () => podeAcao('design', 'design.criar'),
      fazer: () => naTelaClicar('#/design', '#ds-nova') },
    { id: 'kanban', rotulo: 'Nova demanda de produção', dica: 'no quadro de Produção', ic: IC.kanban,
      contexto: ['kanban'],
      pode: () => podeAcao('kanban', 'kanban.criar'),
      fazer: () => naTelaClicar('#/kanban', '#kb-nova') },
    { id: 'semana', rotulo: 'Novo status semanal', dica: 'acompanhamento de sete dias', ic: IC.semana,
      contexto: ['semanas', 'semana'],
      pode: () => podeRota('semanas') && !!(B7.Semana && B7.Semana.modalNovo),
      fazer: () => B7.Semana.modalNovo(null) },
    /* zzz274: projeto avulso — o cliente que compra um vídeo ou uma edição (js/projetos.js) */
    { id: 'projeto', rotulo: 'Novo projeto avulso', dica: 'um vídeo ou uma edição, fora do mês', ic: IC.video,
      contexto: ['projetos'],
      pode: () => !!(B7.Projetos && B7.Perm.podeRota('projetos') && B7.Projetos.podeGerir()),
      fazer: () => B7.Projetos.novo(null) },
    { id: 'cliente', rotulo: 'Novo cliente', dica: 'cadastrar um cliente', ic: IC.cliente, separar: true,
      contexto: ['clientes', 'cliente'],
      pode: () => podeAcao('clientes', 'cliente.criar'),
      fazer: () => B7.Dashboard.modalNovoCliente() },
    /* zzz267: ferramentas de IA (js/ia-ferramentas.js) */
    { id: 'ia-reuniao', rotulo: 'Ata de reunião com IA', dica: 'grave ou envie o áudio', ic: IC.ia, separar: true, contexto: [],
      pode: () => ehEquipe() && !!(B7.IAFerramentas && B7.IAFerramentas.ligada()),
      fazer: () => B7.IAFerramentas.reuniao() },
    { id: 'ia-legenda', rotulo: 'Legenda a partir da arte', dica: 'a IA olha a arte e escreve', ic: IC.ia, contexto: [],
      pode: () => ehEquipe() && !!(B7.IAFerramentas && B7.IAFerramentas.ligada()),
      fazer: () => B7.IAFerramentas.legenda() },
    { id: 'ia-marca', rotulo: 'Revisar na voz da marca', dica: 'o texto está no tom do cliente?', ic: IC.ia, contexto: [],
      pode: () => ehEquipe() && !!(B7.IAFerramentas && B7.IAFerramentas.ligada()),
      fazer: () => B7.IAFerramentas.marca() }
  ];

  /* Telas que JÁ têm o próprio botão primário de criar no cabeçalho da
     página: ali o "Criar" do topo vira secundário (contorno), para a tela
     não ter dois botões magenta disputando o mesmo clique. */
  const TELAS_COM_PRIMARIO = ['projetos', 'gravacoes', 'video', 'linhas', 'design', 'clientes', 'semanas', 'kanban', 'calendario'];

  function rotaBase() {
    return String(location.hash || '#/').replace(/^#\//, '').split(/[/?]/)[0];
  }

  function acoesCriar() {
    if (!B7.Auth || !B7.Auth.usuario() || !B7.Perm) return [];
    if (B7.Auth.ehCliente && B7.Auth.ehCliente()) return [];
    let lista;
    try { lista = ACOES.filter(a => a.pode()); } catch (e) { return []; }
    /* contexto: a ação do módulo aberto sobe para o topo da lista */
    const base = rotaBase();
    const ctx = lista.find(a => a.contexto.includes(base));
    if (ctx) lista = [ctx].concat(lista.filter(a => a !== ctx));
    return lista.map(a => Object.assign({}, a, { daTela: a === ctx }));
  }
  function executar(id) {
    const a = acoesCriar().find(x => x.id === id);
    if (a) a.fazer();          /* só executa o que a pessoa pode */
  }

  /* =================================================================
     MENU SUSPENSO acessível (desktop) / FOLHA (celular)
     role=menu, setas ↑↓, Home/End, Esc fecha e devolve o foco ao botão.
     ================================================================= */
  let aberto = null;   /* { gatilho, caixa } */
  /* zzz69: no celular o menu da conta e o Criar são uma FOLHA (modal),
     não o menu suspenso. O sino ficava clicável acima dela e os dois
     abriam juntos. A folha aberta fica anotada aqui para fecharMenu (que
     o sino chama ao abrir) conseguir fechá-la também. */
  let folhaAberta = null;
  function fecharMenu(devolverFoco) {
    if (folhaAberta) { const f = folhaAberta; folhaAberta = null; try { f.fechar(); } catch (e) {} }
    if (!aberto) return;
    const { gatilho, caixa } = aberto;
    aberto = null;
    caixa.remove();
    gatilho.setAttribute('aria-expanded', 'false');
    if (devolverFoco) gatilho.focus();
  }
  function abrirMenu(gatilho, html, ligar, opts) {
    const reabrir = aberto && aberto.gatilho === gatilho;
    fecharMenu(false);
    if (reabrir) return;
    if (B7.UI.fecharMenus) B7.UI.fecharMenus();
    /* zzz58: o clique no gatilho não borbulha, então o sino não se fechava sozinho */
    if (B7.Notif && B7.Notif.fechar) B7.Notif.fechar();
    const caixa = document.createElement('div');
    caixa.className = 'tp-menu ' + (opts.classe || '');
    caixa.setAttribute('role', 'menu');
    caixa.setAttribute('aria-label', opts.rotulo || '');
    caixa.innerHTML = html;
    document.body.appendChild(caixa);
    const r = gatilho.getBoundingClientRect();
    const larg = caixa.offsetWidth;
    caixa.style.top = Math.round(r.bottom + 8) + 'px';
    caixa.style.left = Math.round(Math.max(10, Math.min(window.innerWidth - larg - 10, r.right - larg))) + 'px';
    caixa.style.maxHeight = Math.max(200, window.innerHeight - r.bottom - 24) + 'px';
    gatilho.setAttribute('aria-expanded', 'true');
    aberto = { gatilho, caixa };
    const itens = () => [...caixa.querySelectorAll('[role="menuitem"],[role="menuitemradio"]')];
    caixa.addEventListener('keydown', e => {
      const l = itens(), i = l.indexOf(document.activeElement);
      if (e.key === 'ArrowDown') { e.preventDefault(); (i < 0 ? l[0] : (l[i + 1] || l[0])).focus(); }
      else if (e.key === 'ArrowUp') { e.preventDefault(); (l[i - 1] || l[l.length - 1]).focus(); }
      else if (e.key === 'Home') { e.preventDefault(); l[0] && l[0].focus(); }
      else if (e.key === 'End') { e.preventDefault(); l[l.length - 1] && l[l.length - 1].focus(); }
      else if (e.key === 'Escape') { e.preventDefault(); fecharMenu(true); }
      else if (e.key === 'Tab') fecharMenu(false);
    });
    ligar(caixa, () => fecharMenu(false));
    /* aberto pelo teclado: foco no 1º item; pelo mouse/toque: foco na
       caixa (as setas continuam funcionando, sem anel de foco à toa) */
    caixa.tabIndex = -1;
    requestAnimationFrame(() => {
      caixa.classList.add('mostrando');
      const p = itens()[0];
      if (opts.teclado && p) p.focus(); else caixa.focus({ preventScroll: true });
    });
  }
  document.addEventListener('click', e => {
    if (aberto && !aberto.caixa.contains(e.target) && !aberto.gatilho.contains(e.target)) fecharMenu(false);
  });
  window.addEventListener('resize', () => fecharMenu(false));
  window.addEventListener('hashchange', () => fecharMenu(false));
  /* o título de contexto (celular) e o Criar acompanham a rota mesmo em
     telas que não chamam marcarNav */
  window.addEventListener('hashchange', () => setTimeout(() => { if (document.getElementById('topo-ctx')) contexto(); }, 0));

  /* zzz13: título grande × título do topo (celular). Enquanto o título
     grande da página está à vista, o nome no topo some — antes aparecia
     "Configurações" duas vezes. Ao rolar e o título grande passar por
     baixo do topo, o nome sobe no topo (como os apps do iPhone). */
  (function tituloGrande() {
    let io = null, atual = null;
    const marcar = v => document.body.classList.toggle('titulo-na-pagina', v);
    function procurar() {
      const pn = document.getElementById('painel-dashboard');
      const h = pn && pn.querySelector('.conteudo h1');
      if (h === atual) return;
      atual = h;
      if (io) { io.disconnect(); io = null; }
      if (!h || !('IntersectionObserver' in window)) return marcar(false);
      const topo = document.querySelector('.tela.ativa .topo');
      const alto = topo ? Math.round(topo.getBoundingClientRect().bottom) : 64;
      io = new IntersectionObserver(es => marcar(es[es.length - 1].isIntersecting),
        { rootMargin: '-' + alto + 'px 0px 0px 0px', threshold: 0 });
      io.observe(h);
    }
    let agendado = 0;
    const agendar = () => { if (!agendado) agendado = requestAnimationFrame(() => { agendado = 0; procurar(); }); };
    const ligarObs = () => {
      const pn = document.getElementById('painel-dashboard');
      if (!pn) return setTimeout(ligarObs, 400);
      new MutationObserver(agendar).observe(pn, { childList: true, subtree: true });
      agendar();
    };
    ligarObs();
    window.addEventListener('hashchange', agendar);
  })();

  /* Folha no celular: o B7.UI.modal já vira bottom sheet ≤520px, prende o
     foco, fecha no Esc/fora e devolve o foco ao gatilho. */
  function abrirFolha(titulo, html, ligar, aoFechar) {
    fecharMenu(false);
    if (B7.Notif && B7.Notif.fechar) B7.Notif.fechar();
    const aoFecharOriginal = aoFechar;
    aoFechar = function () { if (folhaAberta === m) folhaAberta = null; if (aoFecharOriginal) return aoFecharOriginal.apply(this, arguments); };
    const m = B7.UI.modal('<div class="tp-folha-cab"><h3>' + esc(titulo) + '</h3>' +
      '<button type="button" class="ico" data-fecha aria-label="Fechar">' +
      '<svg viewBox="0 0 24 24"><path d="M6 6l12 12M18 6L6 18"/></svg></button></div>' +
      '<div class="tp-folha-corpo" role="menu" aria-label="' + esc(titulo) + '">' + html + '</div>', { classe: 'tp-folha', aoFechar });
    folhaAberta = m;
    ligar(m, () => m.fechar());
    const caixa = m.querySelector('.modal');
    if (caixa) { caixa.tabIndex = -1; caixa.setAttribute('aria-label', titulo); caixa.focus({ preventScroll: true }); }
    return m;
  }

  /* ------------------------------------------------------------ Criar */
  /* atalhos de teclado que já existem (js/app.js: N e C) */
  const ATALHO_CRIAR = { gravacao: 'N', cliente: 'C' };
  function itemAcao(a) {
    return (a.separar ? '<hr>' : '') +
      '<button type="button" class="tp-item" role="menuitem" data-criar="' + a.id + '" title="' + esc(a.daTela ? 'nesta tela · ' + a.dica : a.dica) + '"' +
        (ATALHO_CRIAR[a.id] ? ' data-atalho="' + ATALHO_CRIAR[a.id] + '"' : '') + '>' +
        '<span class="tp-item-ic">' + a.ic + '</span>' +
        '<span class="tp-item-tx"><b>' + esc(a.rotulo) + '</b><small>' + esc(a.daTela ? 'nesta tela · ' + a.dica : a.dica) + '</small></span>' +
      '</button>';
  }
  function ligarAcoes(raiz, fechar) {
    raiz.querySelectorAll('[data-criar]').forEach(b => b.onclick = () => { const id = b.dataset.criar; fechar(); executar(id); });
  }
  function abrirCriar(gatilho, teclado) {
    const lista = acoesCriar();
    if (!lista.length) return;
    const html = lista.map(itemAcao).join('');
    /* zzj: o "+" gira até virar "×" enquanto as opções estão abertas, e
       elas entram em leque (uma depois da outra, --i lido pelo CSS) */
    const leque = raiz => raiz && raiz.querySelectorAll('.tp-item').forEach((b, i) => b.style.setProperty('--i', i));
    if (ehCelular()) {
      gatilho.classList.add('girou');
      const m = abrirFolha('Criar', html, ligarAcoes, () => gatilho.classList.remove('girou'));
      leque(m);
      return m;
    }
    abrirMenu(gatilho, html, ligarAcoes, { classe: 'tp-menu-criar', rotulo: 'Criar', teclado });
    leque(aberto && aberto.caixa);
  }

  function renderCriar() {
    const slot = document.getElementById('topo-criar');
    if (!slot) return;
    const lista = acoesCriar();
    /* zero ações: nada de botão vazio */
    if (!lista.length) { slot.innerHTML = ''; slot.hidden = true; return; }
    slot.hidden = false;
    const secundario = TELAS_COM_PRIMARIO.includes(rotaBase());
    /* zzz26: no celular, tela que já tem o "+" dela não mostra o do
       topo — eram dois "+" lado a lado fazendo quase a mesma coisa */
    slot.classList.toggle('tp-criar-dup', secundario);
    const cls = 'b ' + (secundario ? 'contorno' : 'pri') + ' tp-criar';
    /* uma ação só: o botão já é ela, sem menu de um item */
    if (lista.length === 1) {
      const a = lista[0];
      slot.innerHTML = '<button type="button" class="' + cls + '" id="tp-criar" data-criar="' + a.id + '" aria-label="' + esc(a.rotulo) + '">' +
        IC.mais + '<span class="txt">' + esc(a.rotulo) + '</span></button>';
      slot.querySelector('#tp-criar').onclick = () => executar(a.id);
      return;
    }
    slot.innerHTML = '<button type="button" class="' + cls + '" id="tp-criar" aria-haspopup="menu" aria-expanded="false" aria-label="Criar">' +
      IC.mais + '<span class="txt">Criar</span><span class="tp-caret">' + IC.seta + '</span></button>';
    slot.querySelector('#tp-criar').onclick = e => { e.stopPropagation(); abrirCriar(e.currentTarget, e.detail === 0); };
  }

  /* ------------------------------------------------------------ Busca
     Uma busca só: o gatilho do topo abre a MESMA paleta do Ctrl K
     (B7.UI.paleta), que busca no banco (RLS) e só oferece destinos que
     a pessoa pode abrir. Digitar com o gatilho focado já começa a busca. */
  function abrirBusca(textoInicial) {
    if (B7.UI.paleta) B7.UI.paleta(textoInicial || '');
  }
  function ligarBusca() {
    const g = document.getElementById('busca-gatilho');
    if (!g || g.dataset.ligado) return;
    g.dataset.ligado = '1';
    const kbd = g.querySelector('kbd');
    if (kbd) kbd.textContent = ehMac ? '⌘ K' : 'Ctrl K';
    g.setAttribute('aria-keyshortcuts', ehMac ? 'Meta+K' : 'Control+K');
    g.onclick = () => abrirBusca('');
    g.addEventListener('keydown', e => {
      if (e.key.length === 1 && !e.ctrlKey && !e.metaKey && !e.altKey && e.key !== ' ') { e.preventDefault(); abrirBusca(e.key); }
    });
  }

  /* --------------------------------------------------------- Contexto
     No celular o meio do topo diz onde a pessoa está (o item ativo da
     barra lateral); no desktop a própria barra lateral já diz. */
  function contexto() {
    /* a marca do topo (celular) leva à casa real da pessoa */
    const marca = document.querySelector('.topo-marca');
    if (marca) marca.dataset.ir = (B7.Perm && B7.Perm.painelElegivel && B7.Perm.painelElegivel()) ? '#/painel' : '#/';
    const el = document.getElementById('topo-ctx');
    if (!el) return;
    const on = document.querySelector('.nav a.on span');
    const id = B7.Nav && B7.Nav.itemDaRota();
    el.textContent = (id && B7.Nav.ITENS[id] ? B7.Nav.rotuloDe(id) : '') || (on && on.textContent.trim()) || 'Branding7';
    renderCriar();   /* o contexto também muda a ordem/estilo do Criar */
  }

  /* ------------------------------------------------------------ Conta */
  const ROTULO_PAPEL = { admin: 'Administrador', coordenador: 'Coordenador de mídias', designer: 'Designer',
                         videomaker: 'Videomaker', cliente: 'Cliente' };
  /* As funções REAIS da conta logada (não as da prévia "Visualizar
     como…", em que o admin continua sendo ele mesmo). */
  function funcoesDoUsuario(u) {
    u = u || (B7.Auth && B7.Auth.usuario());
    if (!u) return '';
    const p = u.papel;
    const extras = (Array.isArray(u.funcoes_extra) ? u.funcoes_extra : []).filter(f => f !== p);
    /* coordenação como função extra só vale para admin (B7.Perm) */
    const validos = extras.filter(f => f !== 'coordenador' || p === 'admin');
    /* 4.87.1: o Financeiro é administrador por dentro, mas aparece como Financeiro */
    const fin = !!u.financeiro || (u === (B7.Auth && B7.Auth.usuario()) && (B7.Auth && B7.Auth.ehFinanceiro && B7.Auth.ehFinanceiro()));
    return [p].concat(validos).map(x => (x === 'admin' && fin ? 'Financeiro' : ROTULO_PAPEL[x] || x)).join(' · ');
  }
  function modoTema() {
    let salvo = null; try { salvo = localStorage.getItem('b7_tema'); } catch (e) {}
    return salvo === 'dark' || salvo === 'light' ? salvo : 'sistema';
  }

  /* zzz6: "Sua conta" redesenhada — cabeçalho com a pessoa em destaque
     (anel de luz no avatar, funções em pílulas), itens com ícone colorido
     e uma linha do que fazem, tema com pílula que desliza, chave de
     animações e entrada em cascata (--i lido por styles/topo.css). */
  const SETA_TC = '<svg class="tc-seta" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>';
  function htmlConta(u) {
    const tom = ' tom-' + B7.UI.tomDoNome(u.nome || u.username);
    const foto = u.avatar_url ? '<img src="' + esc(u.avatar_url) + '" alt="">'
      : '<span>' + esc(B7.UI.iniciais(u.nome || u.username)) + '</span>';
    let i = 0;
    const item = (attr, ic, cor, tx, sub, extra) => '<button type="button" class="tp-item tc-item' + (extra || '') + '" role="menuitem" ' + attr +
      ' style="--i:' + (i++) + '">' +
      '<span class="tc-ic tc-' + cor + '">' + ic + '</span>' +
      '<span class="tc-tx"><b>' + esc(tx) + '</b>' + (sub ? '<small>' + esc(sub) + '</small>' : '') + '</span>' + SETA_TC + '</button>';
    const m = modoTema();
    const tema = (v, ic, tx) => '<button type="button" role="menuitemradio" aria-checked="' + (m === v) + '" class="tp-tema' +
      (m === v ? ' on' : '') + '" data-tema-modo="' + v + '">' + ic + '<span>' + tx + '</span></button>';
    const cliente = B7.Auth.ehCliente && B7.Auth.ehCliente();
    const naContaDeOutro = !!(B7.Auth.naContaDeOutro && B7.Auth.naContaDeOutro());
    /* 5.24.0: Super admin é da B7 — nunca aparece para agência parceira */
    const sup = !(B7.Auth.ehParceira && B7.Auth.ehParceira()) && B7.Auth.superadmin ? B7.Auth.superadmin() : null;
    const papeis = funcoesDoUsuario(u).split(' · ').filter(Boolean);
    const animOn = !(B7.Desempenho && B7.Desempenho.animacoesLigadas) || B7.Desempenho.animacoesLigadas();
    return '<div class="tc">' +
      '<div class="tc-cab">' +
        '<i class="tc-luz" aria-hidden="true"></i>' +
        '<span class="tc-av"><span class="tp-conta-av av-pessoa' + (u.avatar_url ? ' com-foto' : tom) + '">' + foto + '</span></span>' +
        '<span class="tc-id"><b>' + esc(u.nome || u.username) + '</b>' +
          '<small>@' + esc(u.username || '') + '</small>' +
          '<span class="tc-papeis">' + (sup && !naContaDeOutro
            ? '<i class="tc-super' + (sup === 'supremo' ? ' supremo' : '') + '">' + (sup === 'supremo' ? 'Programador' : 'Super admin') + '</i>' : '') +
            papeis.map(x => '<i>' + esc(x) + '</i>').join('') + '</span></span>' +
      '</div>' +
      '<div class="tc-lista">' +
        /* 4.83.2: no celular, Conversas e Novidades saíram do topo e moram aqui (com o número) */
        (!cliente && B7.Conversas && (!B7.Conversas.liberado || B7.Conversas.liberado()) ? item('data-conta="conversas"', '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 5h16v11H9l-5 4z"/></svg>', 'violeta',
          'Conversas' + ((B7.Conversas.naoLidas && B7.Conversas.naoLidas()) ? ' · ' + B7.Conversas.naoLidas() : ''), 'mensagens com a equipe', ' tp-so-celular') : '') +
        (B7.Novidades && B7.Novidades.pendentes && B7.Novidades.pendentes() ? item('data-conta="novidades"', '<svg viewBox="0 0 24 24" fill="currentColor"><path d="M12 3.5l1.9 4.6 4.6 1.9-4.6 1.9L12 16.5l-1.9-4.6-4.6-1.9 4.6-1.9z"/></svg>', 'laranja',
          'Novidades · ' + B7.Novidades.pendentes(), 'o que mudou no B7', ' tp-so-celular') : '') +
        /* 4.91.0: quem tem mais de um sistema da casa volta para a Central do Núcleo 7 */
        (!cliente && B7.CentralN7 && B7.CentralN7.temCentral() ? item('data-conta="central"', B7.CentralN7.ICONE, 'laranja', 'Central dos sistemas', 'ir para os outros sistemas da casa') : '') +
        item('data-conta="perfil"', IC.perfil, 'violeta', 'Meu perfil', 'foto, nome, senha e notificações') +
        (!cliente && B7.Perm && B7.Perm.podeRota('config') ? item('data-conta="config"', IC.config, 'azul', 'Preferências e configurações', 'tema, tela inicial e ajustes do aparelho') : '') +
        (sup ? item('data-conta="super"', IC.coroa, 'roxo', sup === 'supremo' ? 'Super admin · programador' : 'Super admin', 'administradores, aprovações, segurança e o sistema todo') : '') +
        (B7.Perm && B7.Perm.podeConfig('usuarios') && !cliente ? item('data-conta="usuarios"', IC.usuarios, 'verde', 'Usuários e acessos', 'contas da equipe e dos clientes') : '') +
        (!cliente ? item('data-conta="ajuda"', IC.ajuda, 'ciano', 'Ajuda e tutoriais', 'um passo a passo para cada parte do sistema') : '') +
        /* 5.25.0: o portal de cliente da agência parceira não tem Suporte (é da B7) */
        (cliente && B7.Auth.ehParceira && B7.Auth.ehParceira() ? '' : item('data-conta="suporte"', IC.suporte, 'rosa', cliente ? 'Suporte' : 'Suporte e feedback', cliente ? 'tirar uma dúvida ou relatar um problema' : 'relatar um problema, mandar uma ideia ou tirar uma dúvida')) +
        (!cliente ? item('data-conta="atalhos"', IC.teclado, 'cinza', 'Atalhos de teclado', 'a lista completa', ' tp-so-desktop') : '') +
        (B7.Auth.ehAdminReal && B7.Auth.ehAdminReal() && B7.PreviaUsuario && B7.PreviaUsuario.abrirSeletor && !naContaDeOutro
          ? item('data-conta="vercomo"', IC.olho, 'laranja', 'Visualizar como…', 'ver o sistema com o acesso de outra pessoa') : '') +
      '</div>' +
      '<div class="tp-secao tc-secao" role="group" aria-label="Aparência" style="--i:' + (i++) + '"><span class="tp-secao-rot">Aparência</span>' +
        '<div class="tp-temas tc-temas"><i class="tc-pilula" aria-hidden="true"></i>' +
          tema('sistema', IC.sistema, 'Sistema') + tema('light', IC.sol, 'Claro') + tema('dark', IC.lua, 'Escuro') + '</div>' +
      '</div>' +
      /* dentro da conta de outra pessoa, sair é voltar para a própria
         (B7.Auth.sair já faz isso) — o rótulo diz o que vai acontecer */
      '<div class="tc-fim" style="--i:' + (i++) + '">' +
        item('data-conta="sair"', IC.sair, 'vermelho', naContaDeOutro ? 'Voltar para minha conta' : 'Sair da conta',
          naContaDeOutro ? 'sai da conta de ' + (u.nome || u.username) : 'encerra a sessão só neste aparelho', ' perigo') +
      '</div>' +
    '</div>';
  }
  function ligarConta(raiz, fechar) {
    const acao = {
      perfil: () => (B7.Perfil ? B7.Perfil.abrir() : B7.Auth.abrirPerfil()),
      config: () => { location.hash = '#/config'; },
      usuarios: () => { location.hash = '#/config?s=pessoas'; },
      super: () => { location.hash = '#/config?s=super-painel'; },
      suporte: () => { location.hash = '#/suporte'; },
      ajuda: () => { location.hash = '#/ajuda'; },
      atalhos: () => B7.UI.atalhos(),
      vercomo: () => B7.PreviaUsuario.abrirSeletor(),
      abertura: () => B7.reverAbertura(),
      sair: () => B7.Auth.sair(),
      conversas: () => B7.Conversas && B7.Conversas.abrir(),
      novidades: () => B7.Novidades && B7.Novidades.abrir(),
      central: () => { const u = B7.CentralN7 && B7.CentralN7.url(); if (u) location.href = u; }
    };
    raiz.querySelectorAll('[data-conta]').forEach(b => b.onclick = () => { const k = b.dataset.conta; fechar(); acao[k] && acao[k](); });
    /* pílula do tema: desliza até a opção escolhida */
    const caixa = raiz.querySelector('.tc-temas'), pil = caixa && caixa.querySelector('.tc-pilula');
    const moverPilula = anima => {
      const on = caixa && caixa.querySelector('.tp-tema.on');
      if (!on || !pil) return;
      if (!anima) pil.style.transition = 'none';
      pil.style.width = on.offsetWidth + 'px';
      pil.style.transform = 'translate3d(' + on.offsetLeft + 'px,0,0)';
      pil.style.opacity = '1';
      if (!anima) { pil.offsetWidth; pil.style.transition = ''; }
    };
    requestAnimationFrame(() => moverPilula(false));
    raiz.querySelectorAll('[data-tema-modo]').forEach(b => b.onclick = () => {
      if (B7.definirTema) B7.definirTema(b.dataset.temaModo);
      raiz.querySelectorAll('[data-tema-modo]').forEach(x => {
        const on = x === b; x.classList.toggle('on', on); x.setAttribute('aria-checked', String(on));
      });
      moverPilula(true);
    });
    const an = raiz.querySelector('[data-conta-anim]');
    if (an) an.onclick = () => {
      const v = an.getAttribute('aria-checked') !== 'true';
      B7.Desempenho.definirAnimacoes(v);
      an.setAttribute('aria-checked', String(v));
      an.querySelector('.tc-sw').classList.toggle('on', v);
      an.querySelector('small').textContent = v ? 'ligadas' : 'desligadas: tudo aparece na hora';
    };
  }

  function pintarConta() {
    const areas = document.querySelectorAll('.topo .area-sessao');
    if (!B7.Auth) return;
    const u = B7.Auth.usuario();
    areas.forEach(alvo => {
      if (!u) {
        if (B7.acessoIndisponivel) {
          alvo.innerHTML = '<button class="b p" data-entrar>Entrar</button>';
          alvo.querySelector('[data-entrar]').onclick = () => B7.Auth.telaLogin();
        } else alvo.innerHTML = '';
        return;
      }
      const tom = ' tom-' + B7.UI.tomDoNome(u.nome || u.username);
      const foto = u.avatar_url ? '<img src="' + esc(u.avatar_url) + '" alt="">'
        : '<span>' + esc(B7.UI.iniciais(u.nome || u.username)) + '</span>';
      alvo.innerHTML = '<button type="button" class="ico-sessao tp-conta av-pessoa' + (u.avatar_url ? ' com-foto' : tom) + '" ' +
        'aria-haspopup="menu" aria-expanded="false" aria-label="Sua conta: ' + esc(u.nome || u.username) + '" title="' + esc(u.nome || '') + '">' +
        foto + '</button>';
      const bt = alvo.querySelector('.tp-conta');
      bt.onclick = e => {
        e.stopPropagation();
        const html = htmlConta(B7.Auth.usuario() || u);
        if (ehCelular()) return abrirFolha('Sua conta', html, ligarConta);
        abrirMenu(bt, html, ligarConta, { classe: 'tp-menu-conta', rotulo: 'Sua conta', teclado: e.detail === 0 });
      };
    });
  }

  /* ------------------------------------------------------------ montar */
  function render() {
    ligarBusca();
    renderCriar();
    contexto();
  }

  return { fecharMenu, render, renderCriar, contexto, pintarConta, acoesCriar, executar, abrirBusca, funcoesDoUsuario, ACOES };
})();
