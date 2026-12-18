/* =====================================================================
   DASHBOARD — Central de Produção
   Estrutura do sistema: CLIENTE → GRAVAÇÕES → ROTEIROS → CENAS.
   Uma gravação é um grupo de roteiros de um cliente. A data é apenas
   metadado opcional: quando não existe, nada aparece no lugar dela.
   ===================================================================== */

window.B7 = window.B7 || {};

B7.Dashboard = (function () {
  const esc = B7.UI.esc;
  const painel = () => document.getElementById('painel-dashboard');

  /* ícones lineares, todos com a mesma espessura — nada de emoji na interface */
  const traco = 'fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"';
  const IC = {
    clientes:  '<svg viewBox="0 0 24 24" ' + traco + '><circle cx="9" cy="8" r="3.4"/><path d="M2.8 19.2a6.2 6.2 0 0 1 12.4 0 .8.8 0 0 1-.8.8H3.6a.8.8 0 0 1-.8-.8z"/><path d="M15.8 4.9a3.4 3.4 0 0 1 0 6.2M17.9 13.7a6 6 0 0 1 3.4 5.5.8.8 0 0 1-.8.8h-1.3"/></svg>',
    gravacoes: '<svg viewBox="0 0 24 24" ' + traco + '><rect x="2.5" y="6.5" width="12.5" height="11" rx="3.1"/><path d="M15 10.7l4.8-3a.8.8 0 0 1 1.2.7v7.2a.8.8 0 0 1-1.2.7l-4.8-3z"/></svg>',
    roteiros:  '<svg viewBox="0 0 24 24" ' + traco + '><path d="M7 3.5h6.1a2 2 0 0 1 1.4.6l4.4 4.4a2 2 0 0 1 .6 1.4V18a2.5 2.5 0 0 1-2.5 2.5H7A2.5 2.5 0 0 1 4.5 18V6A2.5 2.5 0 0 1 7 3.5z"/><path d="M8.5 13.5h7M8.5 17h4.5"/></svg>',
    andamento: '<svg viewBox="0 0 24 24" ' + traco + '><circle cx="12" cy="12" r="8.6"/><path d="M12 7.6V12l3 1.9"/></svg>',
    mais:      '<svg viewBox="0 0 24 24" ' + traco + '><path d="M12 5v14M5 12h14"/></svg>',
    pessoa:    '<svg viewBox="0 0 24 24" ' + traco + '><circle cx="12" cy="8" r="3.6"/><path d="M5 19.6a7 7 0 0 1 14 0 .9.9 0 0 1-.9.9H5.9a.9.9 0 0 1-.9-.9z"/></svg>',
    play:      '<svg viewBox="0 0 24 24" ' + traco + '><circle cx="12" cy="12" r="8.6"/><path d="M10.3 8.8a.6.6 0 0 1 .9-.5l4.7 3.2a.6.6 0 0 1 0 1l-4.7 3.2a.6.6 0 0 1-.9-.5z"/></svg>',
    imprimir:  '<svg viewBox="0 0 24 24" ' + traco + '><path d="M7.5 9V5.5A1.5 1.5 0 0 1 9 4h6a1.5 1.5 0 0 1 1.5 1.5V9"/><rect x="3.5" y="9" width="17" height="8.5" rx="2.6"/><path d="M7.5 14.5h9V19a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1z"/></svg>'
  };

  let ultimaGravacao = null;    // alimenta as ações rápidas

  /* ---------------------------------------------------- capa da gravação
     Montada em CSS a partir dos dados reais — nenhuma imagem gerada. */
  function capa(g, grande) {
    const selo = g.cliente_logo_url
      ? '<div class="selo"><img src="' + esc(g.cliente_logo_url) + '" alt=""></div>'
      : '<div class="selo">' + esc(B7.UI.iniciais(g.cliente_nome)) + '</div>';
    return '<div class="capa' + (grande ? ' grande' : '') + '">' +
      '<div class="malha"></div><div class="marca"></div>' + selo +
      '<div class="tit"><small>' + esc(g.cliente_nome) + '</small><b>' + esc(g.nome) + '</b></div>' +
    '</div>';
  }

  /* =================================================================
     PRÉVIA DOS ROTEIROS NO HOVER
     Um único cartão para o sistema inteiro, reutilizado a cada card. Os
     eventos são delegados no painel e ligados UMA vez: a versão anterior
     criava um cartão por card e somava um listener de scroll por card a
     cada render — depois de algumas telas o cartão ficava preso aberto.
     Fecha ao sair do card, ao rolar, ao trocar de rota e no ESC. Nunca
     fica sob o cursor: vai para fora do retângulo do card, com folga.
     ================================================================= */
  const cachePrevia = {};
  const Previa = (function () {
    const SELETOR = '.card-gravacao[data-gravacao], .destaque-grav[data-gravacao], .card-roteiro[data-gravacao], .gl-item[data-gravacao]';
    let caixa = null, timer = null, cardAtual = null, ligado = false, pedido = 0;

    function elemento() {
      if (caixa && document.body.contains(caixa)) return caixa;
      caixa = document.createElement('div');
      caixa.className = 'previa-roteiros';
      caixa.setAttribute('aria-hidden', 'true');
      document.body.appendChild(caixa);
      return caixa;
    }

    function fechar() {
      clearTimeout(timer); timer = null;
      pedido++;                     /* invalida qualquer carga em andamento */
      cardAtual = null;
      if (caixa) caixa.classList.remove('aberta');
    }

    function posicionar(card) {
      const r = card.getBoundingClientRect();
      const larg = caixa.offsetWidth, alt = caixa.offsetHeight, M = 12, F = 10;
      let left = r.left + r.width / 2 - larg / 2;
      left = Math.max(M, Math.min(left, window.innerWidth - larg - M));
      /* acima do card por padrão; abaixo quando não couber; se nenhum dos
         dois couber (card mais alto que a janela) vai para o lado, sempre
         fora do retângulo do card — o cursor está dentro dele */
      let top;
      if (r.top - alt - F >= M) { top = r.top - alt - F; caixa.classList.remove('abaixo'); }
      else if (r.bottom + F + alt <= window.innerHeight - M) { top = r.bottom + F; caixa.classList.add('abaixo'); }
      else {
        top = Math.max(M, Math.min(r.top, window.innerHeight - alt - M));
        left = r.right + F + larg <= window.innerWidth - M ? r.right + F : Math.max(M, r.left - larg - F);
        caixa.classList.add('abaixo');
      }
      caixa.style.left = left + 'px';
      caixa.style.top = top + 'px';
    }

    async function abrir(card) {
      const id = card.dataset.gravacao;
      const meu = ++pedido;
      if (!cachePrevia[id]) {
        try { cachePrevia[id] = await B7.DB.previaRoteiros(id, 3); } catch (e) { return; }
      }
      if (meu !== pedido || cardAtual !== card || !document.body.contains(card)) return;
      const roteiros = cachePrevia[id];
      if (!roteiros.length) return;
      const total = +(card.dataset.totalRoteiros || roteiros.length);
      const el = elemento();
      el.innerHTML = '<div class="rot">ROTEIROS</div>' + roteiros.map((r, i) =>
        '<div class="it' + (card.dataset.roteiro === r.id ? ' atual' : '') + '"><b>' +
        String((r.position || i) + 1).padStart(2, '0') + '</b>' +
        '<span>' + esc(r.titulo || 'Sem título') + '</span></div>').join('') +
        (total > roteiros.length ? '<div class="mais">+' + (total - roteiros.length) + ' roteiros</div>' : '');
      posicionar(card);
      requestAnimationFrame(() => { if (cardAtual === card) el.classList.add('aberta'); });
    }

    function aoEntrar(e) {
      const card = e.target.closest(SELETOR);
      if (!card || card === cardAtual) return;
      fechar();
      cardAtual = card;
      timer = setTimeout(() => abrir(card), 380);
    }
    function aoSair(e) {
      if (!cardAtual) return;
      const para = e.relatedTarget;
      if (para && cardAtual.contains(para)) return;    /* ainda dentro do card */
      fechar();
    }

    /* ligado uma vez por sessão: delegação no painel, nada por card */
    function ligar() {
      if (ligado || window.matchMedia('(pointer: coarse)').matches) return;
      ligado = true;
      const p = painel();
      p.addEventListener('mouseover', aoEntrar);
      p.addEventListener('mouseout', aoSair);
      p.addEventListener('scroll', fechar, { passive: true });
      window.addEventListener('scroll', fechar, { passive: true, capture: true });
      window.addEventListener('resize', fechar);
      document.addEventListener('keydown', e => { if (e.key === 'Escape') fechar(); });
      window.addEventListener('hashchange', fechar);
    }
    return { ligar, fechar };
  })();
  function ligarPrevia() {
    Previa.ligar();
    Previa.fechar();
    if (B7.Rota && B7.Rota.aoSair) B7.Rota.aoSair(Previa.fechar);
  }

  /* spotlight: o brilho acompanha o cursor apenas nos cards principais */
  function ligarSpotlight(raiz) {
    if (window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    /* uma medida por entrada do mouse e uma escrita por quadro: o mouse
       dispara mais eventos do que a tela desenha, e medir o card a cada
       um deles (depois de escrever a posição anterior) forçava layout */
    raiz.querySelectorAll('.spot').forEach(el => {
      let r = null, x = 0, y = 0, quadro = 0;
      el.onmouseenter = () => { r = el.getBoundingClientRect(); };
      el.onmousemove = e => {
        if (!r) r = el.getBoundingClientRect();
        x = e.clientX - r.left; y = e.clientY - r.top;
        if (quadro) return;
        quadro = requestAnimationFrame(() => {
          quadro = 0;
          el.style.setProperty('--mx', x + 'px');
          el.style.setProperty('--my', y + 'px');
        });
      };
      el.onmouseleave = () => { r = null; };
    });
  }


  /* ------------------------------------------------------- esqueleto */
  /* Troca de rota: a silhueta da tela seguinte, nunca a abertura nem um
     spinner de tela cheia. `tipo` segue B7.UI.skeleton. */
  function esqueleto(tipo, opcoes) {
    painel().innerHTML = '<div class="conteudo">' +
      B7.UI.skeleton(tipo === 'lista' ? 'cards' : (tipo || 'central'), opcoes) + '</div>';
  }

  function erro(e, acao) {
    console.error(e);
    painel().innerHTML = '<div class="conteudo entra">' + estadoB7(IC.gravacoes,
      'Não foi possível carregar esta área.',
      navigator.onLine ? 'O banco não respondeu. Confira a conexão e tente de novo.'
                       : 'Você está sem conexão no momento.',
      '<button class="b pri" onclick="B7.Dashboard.' + (acao || 'abrir') + '()">Tentar novamente</button>' +
      '<button class="b contorno" onclick="location.hash=\'#/\'">Voltar para o início</button>') + '</div>';
  }

  /* ===================================================== DASHBOARD */
  async function abrir() {
    marcarNav('#/');
    B7.Rota.titulo();
    esqueleto();
    let resumo, recentes, clientes, fixados, atividades;
    try {
      [resumo, recentes, clientes, fixados, atividades] = await Promise.all([
        B7.DB.resumo(), B7.DB.gravacoesRecentes(7), B7.DB.listarClientes(),
        B7.DB.fixados().catch(() => ({ gravacoes: [], clientes: [] })),
        B7.DB.atividades(8).catch(() => [])
      ]);
    } catch (e) { return erro(e); }

    ultimaGravacao = recentes[0] || null;
    const destaque = recentes[0];
    const outras = recentes.slice(1, 7);
    const topClientes = ordenarClientes(clientes).slice(0, 5);

    painel().innerHTML = '<div class="conteudo entra">' + hero() + metricas(resumo) +
      '<div class="colunas"><div>' +

        '<div class="secao"><div class="secao-topo"><h2>Continue de onde parou</h2>' +
          '<div class="espaco"></div>' +
          (recentes.length ? '<button class="b fina contorno" data-ir="#/gravacoes">Ver todas</button>' : '') +
        '</div>' +
        (destaque ? cardDestaque(destaque) : vazioGravacoes()) + '</div>' +

        /* fixados só aparecem quando existe algo fixado */
        ((fixados.gravacoes.length || fixados.clientes.length) ?
          '<div class="secao"><div class="secao-topo"><h2>Fixados</h2>' +
            '<span class="conta">' + (fixados.gravacoes.length + fixados.clientes.length) + '</span></div>' +
            (fixados.gravacoes.length ? '<div class="grade">' + fixados.gravacoes.map(cardGravacao).join('') + '</div>' : '') +
            (fixados.clientes.length ? '<div class="grade-clientes" style="margin-top:12px">' +
              fixados.clientes.map(cardCliente).join('') + '</div>' : '') +
          '</div>' : '') +

        (outras.length ? '<div class="secao"><div class="secao-topo"><h2>Gravações recentes</h2>' +
          '<span class="conta">' + outras.length + '</span></div>' +
          '<div class="grade">' + outras.map(cardGravacao).join('') + '</div></div>' : '') +

        '<div class="secao"><div class="secao-topo"><h2>Clientes recentes</h2>' +
          '<span class="conta">' + clientes.length + '</span><div class="espaco"></div>' +
          (clientes.length ? '<button class="b fina contorno" data-ir="#/clientes">Ver todos os clientes</button>' : '') +
        '</div>' +
        (topClientes.length ? '<div class="grade-clientes">' + topClientes.map(cardCliente).join('') + '</div>'
                            : vazioClientes()) +
        '</div>' +

      '</div><div class="apoio">' + acoesRapidas(destaque) +
        '<div class="bloco"><h3>Atividade recente</h3>' + timeline(atividades) + '</div>' +
        institucional() + '</div></div></div>';

    ligar();
  }

  function hero() {
    return '<div class="hero spot">' +
      '<div class="malha"></div><div class="brilho"></div>' +
      '<img class="simbolo" src="assets/brand/symbol-color.png" alt="">' +
      '<div class="miolo">' +
        '<div class="olho"><i></i>PRODUÇÃO B7</div>' +
        '<h1>Central de Produção</h1>' +
        '<p>Da ideia ao take: clientes, gravações e roteiros em um só lugar.</p>' +
        '<div class="acoes">' +
          '<button class="b pri" data-nova-gravacao>' + IC.mais + 'Nova gravação</button>' +
          '<button class="b clara" data-ir="#/gravacoes">Ver gravações</button>' +
        '</div>' +
      '</div></div>';
  }

  function metricas(r) {
    const cx = (ic, valor, rot, sub, destaque) =>
      '<div class="metrica' + (destaque ? ' destaque' : '') + '"><div class="ic">' + ic + '</div>' +
      '<b>' + valor + '</b><div class="rot">' + rot + '</div>' +
      (sub ? '<div class="sub">' + sub + '</div>' : '') + '</div>';
    return '<div class="metricas">' +
      cx(IC.clientes, r.clientes, 'CLIENTES',
         r.clientes === 1 ? '1 cliente cadastrado' : r.clientes + ' clientes cadastrados') +
      cx(IC.gravacoes, r.gravacoes, 'GRAVAÇÕES',
         r.gravado + ' já gravada' + (r.gravado === 1 ? '' : 's')) +
      cx(IC.roteiros, r.roteiros, 'ROTEIROS',
         r.mes + ' criado' + (r.mes === 1 ? '' : 's') + ' neste mês') +
      cx(IC.andamento, r.andamento, 'EM ANDAMENTO',
         r.pronto + ' pronta' + (r.pronto === 1 ? '' : 's') + ' · ' +
         r.rascunho + ' rascunho' + (r.rascunho === 1 ? '' : 's'), true) +
      '</div>';
  }

  /* Gravações 2.0: o card diz o mês de produção, a data (física) e
     quanto da lista já foi gravado — não mais só "N roteiros" */
  const metaGravacao = g => {
    const mes = B7.Gravacao && g.competencia_ano ? B7.Gravacao.mesRef(g.competencia_ano, g.competencia_mes) : '';
    const itens = g.total_itens != null ? +g.total_itens : +g.total_roteiros;
    return (mes ? '<span class="gv-card-mes">' + esc(mes) + '</span><span class="p"></span>' : '') +
      (g.data_gravacao ? '<span>' + B7.UI.dataBR(g.data_gravacao) + '</span><span class="p"></span>' : '') +
      '<span>' + (g.total_itens != null && itens ? (+g.itens_gravados) + '/' + itens + ' gravados'
                                               : itens + ' ite' + (itens === 1 ? 'm' : 'ns')) + '</span>';
  };
  const chipGravacao = g => (B7.Gravacao ? B7.Gravacao.chipSituacao(g.situacao) : B7.UI.chipStatus(g.status));

  function cardDestaque(g) {
    return '<div class="destaque-grav spot b7-glow" data-gravacao="' + esc(g.id) + '" ' +
      'data-total-roteiros="' + g.total_roteiros + '">' +
      capa(g, true) +
      '<div class="info"><div class="cli">' + esc(g.cliente_nome) + '</div>' +
        '<h3>' + esc(g.nome) + '</h3>' +
        '<div class="meta">' + metaGravacao(g) + '</div></div>' +
      '<div class="lado">' + chipGravacao(g) +
        '<button class="b pri">' + IC.play + 'Abrir gravação</button>' +
        '<div class="menu"><button class="ico" onclick="event.stopPropagation()">⋯</button>' +
          '<div class="lista"><button data-dup="' + esc(g.id) + '">Duplicar gravação</button>' +
          '<button data-imprimir="' + esc(g.id) + '">Imprimir</button>' +
          '<button data-fixar-grav="' + esc(g.id) + '" data-fixado="' + (g.is_pinned ? '1' : '0') + '">' +
            (g.is_pinned ? 'Desafixar' : 'Fixar') + '</button>' +
          '<button data-arquivar="' + esc(g.id) + '" data-arq="' + (g.archived_at ? '1' : '0') + '">' +
            (g.archived_at ? 'Desarquivar' : 'Arquivar') + '</button><hr>' +
          '<button class="perigo" data-excluir="' + esc(g.id) + '" data-nome="' + esc(g.nome) + '">Excluir gravação</button>' +
          '</div></div>' +
      '</div></div>';
  }

  function cardGravacao(g) {
    return '<div class="card-gravacao spot eleva" data-gravacao="' + esc(g.id) + '" ' +
      'data-total-roteiros="' + g.total_roteiros + '">' +
      capa(g) +
      '<div class="meta">' + metaGravacao(g) + '</div>' +
      '<div class="rodape">' + chipGravacao(g) +
        '<div class="menu"><button class="ico" onclick="event.stopPropagation()">⋯</button>' +
          '<div class="lista"><button data-dup="' + esc(g.id) + '">Duplicar</button>' +
          '<button data-imprimir="' + esc(g.id) + '">Imprimir</button>' +
          '<button data-fixar-grav="' + esc(g.id) + '" data-fixado="' + (g.is_pinned ? '1' : '0') + '">' +
            (g.is_pinned ? 'Desafixar' : 'Fixar') + '</button>' +
          '<button data-arquivar="' + esc(g.id) + '" data-arq="' + (g.archived_at ? '1' : '0') + '">' +
            (g.archived_at ? 'Desarquivar' : 'Arquivar') + '</button><hr>' +
          '<button class="perigo" data-excluir="' + esc(g.id) + '" data-nome="' + esc(g.nome) + '">Excluir</button>' +
          '</div></div>' +
        '<span class="abrir">Abrir →</span></div></div>';
  }

  const IC_PIN = '<svg viewBox="0 0 24 24"><path d="M9 4h6l-1 6 3.5 3v1.5h-11V13L10 10z"/><path d="M12 14.5V21"/></svg>';

  function cardCliente(c) {
    /* resumo curto: em card estreito, "última atividade há 3 min" virava
       reticências e não informava nada */
    const resumo = c.total_gravacoes + ' gravaç' + (c.total_gravacoes === 1 ? 'ão' : 'ões') +
      ' · ' + c.total_roteiros + ' roteiro' + (c.total_roteiros === 1 ? '' : 's');
    return '<div class="card-cliente spot eleva" data-cliente="' + esc(c.id) + '" ' +
      'title="' + esc(c.nome) + ' · última atividade ' + esc(B7.UI.quando(c.ultima_atividade)) + '">' +
      B7.UI.avatarCliente(c.nome, c.logo_url) +
      '<div class="nm"><b>' + esc(c.nome) + (c.teste ? ' <i class="tag-teste" title="Cliente fictício: fora dos números do Panorama e da TV">teste</i>' : '') + '</b><small>' + resumo + '</small></div>' +
      '<div class="acoes-card">' +
        '<button class="ico pin' + (c.is_pinned ? ' fixado' : '') + '" data-fixar="' + esc(c.id) + '" ' +
          'data-fixado="' + (c.is_pinned ? '1' : '0') + '" title="' +
          (c.is_pinned ? 'Desafixar cliente' : 'Fixar no topo') + '">' + IC_PIN + '</button>' +
        '<div class="menu"><button class="ico" onclick="event.stopPropagation()">⋯</button><div class="lista">' +
          '<button data-abrir-cli="' + esc(c.id) + '">Abrir workspace</button>' +
          '<button data-nova-gravacao="' + esc(c.id) + '">Nova gravação</button>' +
          '<button data-editar-cli="' + esc(c.id) + '">Editar cliente</button>' +
          '<button data-fixar="' + esc(c.id) + '" data-fixado="' + (c.is_pinned ? '1' : '0') + '">' +
            (c.is_pinned ? 'Desafixar' : 'Fixar no topo') + '</button><hr>' +
          (c.teste ? '' : '<button class="perigo" data-excluir-cli="' + esc(c.id) + '">Excluir cliente</button>') +
        '</div></div>' +
      '</div><div class="seta">›</div></div>';
  }

  /* fixados primeiro, depois os mais recentes */
  function ordenarClientes(lista) {
    return lista.slice().sort((a, b) =>
      (b.is_pinned ? 1 : 0) - (a.is_pinned ? 1 : 0) ||
      String(b.ultima_atividade).localeCompare(String(a.ultima_atividade)));
  }

  function acoesRapidas(destaque) {
    const item = (ic, titulo, sub, attr, off) =>
      '<button class="acao-rapida" ' + attr + (off ? ' disabled' : '') + '>' +
      '<div class="ic">' + ic + '</div><div class="tx"><b>' + titulo + '</b><small>' + esc(sub) + '</small></div></button>';
    return '<div class="bloco"><h3>Ações rápidas</h3>' +
      item(IC.mais, 'Nova gravação', 'começar um grupo de roteiros', 'data-nova-gravacao') +
      item(IC.pessoa, 'Novo cliente', 'cadastrar um cliente', 'data-novo-cliente') +
      item(IC.play, 'Continuar último projeto',
           destaque ? destaque.cliente_nome + ' · ' + destaque.nome : 'nenhuma gravação ainda',
           destaque ? 'data-gravacao="' + esc(destaque.id) + '"' : '', !destaque) +
      item(IC.clientes, 'Abrir clientes', 'ver todos os workspaces', 'data-ir="#/clientes"') +
      item(IC.imprimir, 'Imprimir roteiro recente',
           destaque ? 'abre a impressão de ' + destaque.nome : 'nenhuma gravação ainda',
           destaque ? 'data-imprimir="' + esc(destaque.id) + '"' : '', !destaque) +
      '</div>';
  }

  function institucional() {
    return '<div class="institucional"><div class="brilho"></div>' +
      '<img src="assets/brand/logo-white.png" alt="Branding7">' +
      '<p>Conteúdo que move negócios.</p>' +
      '<small>Toda gravação começa numa ideia bem escrita. Este é o lugar dela.</small></div>';
  }

  function vazioGravacoes() {
    return estadoB7(IC.gravacoes, 'Sua próxima produção começa aqui.',
      'Crie uma gravação para começar a organizar os roteiros.',
      '<button class="b pri" data-nova-gravacao>' + IC.mais + 'Nova gravação</button>');
  }
  function vazioClientes() {
    return estadoB7(IC.clientes, 'Nenhum cliente por aqui ainda.',
      'Cadastre o primeiro cliente para abrir o workspace dele.',
      '<button class="b pri" data-novo-cliente>' + IC.mais + 'Criar cliente</button>');
  }

  /* bloco padrão de estado vazio/erro, com o símbolo B7 ao fundo */
  function estadoB7(icone, titulo, texto, acoes) {
    return '<div class="estado-b7"><div class="b7-marca fraca"></div>' +
      '<div class="ilu">' + icone + '</div><b>' + esc(titulo) + '</b><p>' + esc(texto) + '</p>' +
      (acoes ? '<div class="acoes">' + acoes + '</div>' : '') + '</div>';
  }

  /* ---- agrupamento por mês (gravações e, mais adiante, linhas editoriais)
     "Sem data" primeiro (é o que falta organizar), depois os meses com
     gravação marcada, do mais recente pro mais antigo. */
  function agruparPorMes(lista, campoData) {
    const grupos = new Map();
    lista.forEach(item => {
      const chave = item[campoData] ? String(item[campoData]).slice(0, 7) : '';
      if (!grupos.has(chave)) grupos.set(chave, []);
      grupos.get(chave).push(item);
    });
    return [...grupos.keys()]
      .sort((a, b) => !a ? -1 : !b ? 1 : b.localeCompare(a))
      .map(chave => ({ rotulo: B7.UI.mesRotulo(chave ? chave + '-01' : ''), itens: grupos.get(chave) }));
  }
  function blocoMeses(lista, campoData, renderCard, classeGrade) {
    return agruparPorMes(lista, campoData).map(gr =>
      '<div class="grupo-mes"><h3 class="grupo-mes-tit">' + esc(gr.rotulo) +
        '<span class="conta-mes">' + gr.itens.length + '</span></h3>' +
        '<div class="' + (classeGrade || 'grade') + '">' + gr.itens.map(renderCard).join('') + '</div></div>'
    ).join('');
  }

  /* ================================================ TODAS AS GRAVAÇÕES
     Gravações 2.0: organizadas pelo MÊS DE REFERÊNCIA (o mês de produção
     a que pertencem — independente do dia em que acontecem). Dentro de
     cada mês, pela data ativa; sem data por último. Gravações antigas
     sem mês ficam num grupo próprio, sempre visíveis. Filtros: cliente,
     mês, responsável e status. */
  const FG = { busca: '', cliente: '', mes: '', resp: '', status: '' };
  function chaveMes(g) { return g.competencia_ano ? g.competencia_ano + '-' + String(g.competencia_mes).padStart(2, '0') : ''; }
  function grupoCompetencia(lista) {
    const grupos = new Map();
    lista.forEach(g => { const k = chaveMes(g); if (!grupos.has(k)) grupos.set(k, []); grupos.get(k).push(g); });
    const ord = (a, b) => (!a.data_gravacao ? 1 : 0) - (!b.data_gravacao ? 1 : 0) ||
      String(a.data_gravacao || '').localeCompare(String(b.data_gravacao || '')) || String(b.updated_at).localeCompare(String(a.updated_at));
    return [...grupos.keys()].sort((a, b) => !a ? 1 : !b ? -1 : b.localeCompare(a)).map(k => ({
      rotulo: k ? B7.Gravacao.mesRef(+k.slice(0, 4), +k.slice(5, 7)) : 'Sem mês de referência (gravações antigas)',
      itens: grupos.get(k).sort(ord) }));
  }
  /* ---- cartão da lista de Gravações ----
     Capa com QUANDO e DE QUEM; embaixo o nome da gravação, quem grava,
     quanto já foi gravado e o status. Data que já passou sem a
     gravação ser concluída ganha um aviso. */
  const hojeISO = () => { const d = new Date(); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); };
  const ehAtivaComData = g => (g.situacao === 'Agendada' || g.situacao === 'Remarcada') && !!g.data_gravacao;
  const dataPassou = g => ehAtivaComData(g) && String(g.data_gravacao).slice(0, 10) < hojeISO();
  function quandoRel(g) {
    if (!g.data_gravacao) return '';
    const [y, m, d] = String(g.data_gravacao).slice(0, 10).split('-').map(Number);
    const dias = Math.round((new Date(y, m - 1, d) - new Date(hojeISO() + 'T00:00:00')) / 864e5);
    const hora = g.hora_inicio ? ' · ' + String(g.hora_inicio).slice(0, 5) : '';
    if (g.situacao === 'Gravada' || g.situacao === 'Cancelada') return B7.UI.dataBR(g.data_gravacao) + hora;
    if (dias === 0) return 'Hoje' + hora;
    if (dias === 1) return 'Amanhã' + hora;
    if (dias > 1 && dias <= 6) return 'Em ' + dias + ' dias' + hora;
    return B7.UI.dataBR(g.data_gravacao) + hora;
  }
  const podeEditarGrav = () => !(B7.Auth && B7.Auth.ehEquipe) || B7.Auth.ehEquipe();
  /* Espectro: cada gravação é um cartão com capa no degradê (cor fixa por
     cliente), a data em etiqueta na capa e o nome do cliente grande. */
  const IC_CAM = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M4 8h3l2-3h6l2 3h3v11H4z"/><circle cx="12" cy="13" r="3.5"/></svg>';
  function tomCapa(chave) { let h = 0; String(chave || '').split('').forEach(c => { h = (h * 31 + c.charCodeAt(0)) >>> 0; }); return h % 5; }
  function dataCapa(g) {
    if (!g.data_gravacao) return 'Sem data';
    const [, m, d] = String(g.data_gravacao).slice(0, 10).split('-');
    const hi = g.hora_inicio ? String(g.hora_inicio).slice(0, 5).split(':') : null;
    return d + '/' + m + (hi ? ' · ' + (+hi[0]) + 'h' + (hi[1] !== '00' ? hi[1] : '') : '');
  }
  function linhaGravacao(g) {
    const legado = !g.competencia_ano;
    const aviso = dataPassou(g) ? '<span class="gl-alerta">Data passou · concluir ou remarcar</span>' : '';
    const quando = quandoRel(g);
    const total = g.total_itens != null ? +g.total_itens : +(g.total_roteiros || 0);
    const feitos = g.total_itens != null ? +(g.itens_gravados || 0) : 0;
    const extras = (g.videomakers_extra_nomes || []).length;
    const info = [g.videomaker_nome ? String(g.videomaker_nome).split(' ')[0] + (extras ? ' +' + extras : '') : 'Sem responsável',
      total ? (feitos ? feitos + ' de ' + total + ' gravados' : total + (total === 1 ? ' item' : ' itens')) : 'Nada na lista ainda'];
    /* gl-s-<situação>: a cor da situação (zze) */
    return '<div class="gl-item gl-card gl-s-' + esc(String(g.situacao || 'Pendente').toLowerCase()) + (g.situacao === 'Cancelada' ? ' cancelada' : '') + '" data-gravacao="' + esc(g.id) + '" ' +
      'data-total-roteiros="' + (g.total_roteiros || 0) + '" tabindex="0" role="link" aria-label="Abrir gravação ' + esc(g.cliente_nome + ' — ' + g.nome) + '">' +
      '<div class="gl-capa" data-tom="' + tomCapa(g.client_id || g.cliente_nome) + '" aria-hidden="true">' +
        '<img class="gl-capa-marca" src="assets/brand/symbol-white.png" alt="">' +
        '<span class="gl-capa-data">' + IC_CAM + esc(dataCapa(g)) + '</span>' +
        '<b class="gl-capa-cli">' + esc(g.cliente_nome || 'Sem cliente') + '</b></div>' +
      '<div class="gl-rodape">' +
        '<div class="gl-tx"><b class="gl-nome" title="' + esc(g.nome) + '">' + esc(g.nome) + '</b>' +
        '<span class="gl-info" title="' + esc(g.videomaker_nome ? [g.videomaker_nome].concat(g.videomakers_extra_nomes || []).join(', ') : '') + '">' + esc(info.join(' · ')) + '</span>' +
        '<span class="gl-sub">' + (/^(Hoje|Amanhã|Em )/.test(quando) ? '<span class="gl-quando">' + esc(quando) + '</span>' : '') + aviso +
          (legado && podeEditarGrav() ? '<button type="button" class="gl-definir" data-definir-mes="' + esc(g.id) + '">Definir mês</button>' : '') +
        '</span></div>' +
      '<div class="gl-st">' + chipGravacao(g) + '</div></div>' +
      '<div class="menu"><button class="ico gl-mais" aria-label="Mais ações" onclick="event.stopPropagation()"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="3" stroke-linecap="round"><path d="M5 12h.01M12 12h.01M19 12h.01"/></svg></button>' +
        '<div class="lista">' +
        (legado && podeEditarGrav() ? '<button data-definir-mes="' + esc(g.id) + '">Definir mês de referência</button><hr>' : '') +
        '<button data-dup="' + esc(g.id) + '">Duplicar</button>' +
        '<button data-imprimir="' + esc(g.id) + '">Imprimir roteiros</button>' +
        '<button data-fixar-grav="' + esc(g.id) + '" data-fixado="' + (g.is_pinned ? '1' : '0') + '">' + (g.is_pinned ? 'Desafixar' : 'Fixar') + '</button>' +
        '<button data-arquivar="' + esc(g.id) + '" data-arq="' + (g.archived_at ? '1' : '0') + '">' + (g.archived_at ? 'Desarquivar' : 'Arquivar') + '</button><hr>' +
        '<button class="perigo" data-excluir="' + esc(g.id) + '" data-nome="' + esc(g.nome) + '">Excluir</button>' +
      '</div></div></div>';
  }
  const ROT_SIT = { Agendada: ['marcada', 'marcadas'], Remarcada: ['remarcada', 'remarcadas'], Pendente: ['sem data', 'sem data'], Gravada: ['concluída', 'concluídas'], Cancelada: ['cancelada', 'canceladas'] };
  function resumoGrupo(itens) {
    const c = {}; let feitos = 0, total = 0, atras = 0;
    itens.forEach(g => { const k = g.situacao || 'Pendente'; c[k] = (c[k] || 0) + 1;
      total += +(g.total_itens || 0); feitos += +(g.itens_gravados || 0); if (dataPassou(g)) atras++; });
    const partes = ['Agendada', 'Remarcada', 'Pendente', 'Gravada', 'Cancelada'].filter(k => c[k])
      .map(k => c[k] + ' ' + ROT_SIT[k][c[k] === 1 ? 0 : 1]);
    return '<span class="gl-resumo">' + esc(partes.join(' · ')) +
      (total ? '<span class="gl-resumo-itens">' + feitos + '/' + total + ' itens gravados</span>' : '') +
      (atras ? '<span class="gl-alerta">' + atras + ' com data passada</span>' : '') + '</span>';
  }
  function blocoCompetencia(lista) {
    const atual = hojeISO().slice(0, 7);
    return grupoCompetencia(lista).map(gr => {
      const k = gr.itens[0] ? chaveMes(gr.itens[0]) : '';
      return '<section class="gl-grupo' + (k ? '' : ' legado') + '">' +
        '<header class="gl-grupo-cab"><h3>' + esc(k ? gr.rotulo : 'Sem mês de referência') +
          (k === atual ? '<span class="gl-tag">mês atual</span>' : '') +
          '<span class="conta-mes">' + gr.itens.length + '</span></h3>' +
          (k ? resumoGrupo(gr.itens) : '<span class="gl-resumo">Gravações antigas, de antes do mês de referência. Defina o mês para organizá-las.</span>') +
        '</header>' +
        '<div class="gl-lista">' + gr.itens.map(linhaGravacao).join('') + '</div></section>';
    }).join('');
  }
  function modalDefinirMes(g, aoSalvar) {
    const sug = g.data_gravacao ? String(g.data_gravacao).slice(0, 10) : '';
    const m = B7.UI.modal('<h3>Mês de referência</h3>' +
      '<div class="sub">' + esc(g.cliente_nome + ' · ' + g.nome) + '</div>' +
      '<p class="fraca">A que mês de produção esta gravação pertence? Não precisa ser o mês da data.</p>' +
      B7.Gravacao.camposMes(sug ? +sug.slice(0, 4) : null, sug ? +sug.slice(5, 7) : null, 'dm') +
      '<div class="acoes"><button class="b" data-fecha>Cancelar</button><button class="b pri" id="dm-ok">Salvar</button></div>');
    m.querySelector('#dm-ok').onclick = async () => {
      const mes = +m.querySelector('#dm-mes').value, ano = +m.querySelector('#dm-ano').value;
      if (!mes || !ano) { m.querySelector('#dm-mes').classList.add('erro'); return; }
      try {
        await B7.Save.acao(() => B7.DB.atualizarGravacao(g.id, { competencia_ano: ano, competencia_mes: mes }), 'Mês de referência definido');
        g.competencia_ano = ano; g.competencia_mes = mes; m.fechar(); aoSalvar && aoSalvar();
      } catch (e) {}
    };
  }
  /* Movimento da lista de Gravações (zze): cada linha aparece quando entra
     na tela (cascata curta entre vizinhas) e a barra de itens gravados
     cresce da esquerda nesse momento. Sem IntersectionObserver ou com
     "reduzir movimento": tudo já visível, nada escondido. */
  let olhoGrav = null;
  function animarListaGravacoes(cx) {
    if (!cx || !('IntersectionObserver' in window) || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    if (olhoGrav) olhoGrav.disconnect();
    cx.classList.add('gl-anima');
    let lote = 0, quadro = 0;
    olhoGrav = new IntersectionObserver(es => {
      es.forEach(e => {
        if (!e.isIntersecting) return;
        olhoGrav.unobserve(e.target);
        /* as que entram juntas fazem fila (60 ms entre uma e outra) */
        e.target.style.setProperty('--gl-atraso', Math.min(lote++, 8) * 60 + 'ms');
        e.target.classList.add('gl-visto');
      });
      cancelAnimationFrame(quadro);
      quadro = requestAnimationFrame(() => { lote = 0; });
    }, { rootMargin: '0px 0px -4% 0px', threshold: .05 });
    cx.querySelectorAll('.gl-item, .gl-grupo-cab').forEach(el => olhoGrav.observe(el));
    /* garantia: o que já está na tela aparece mesmo se o observador
       atrasar (aba em segundo plano, navegador econômico) */
    setTimeout(() => {
      if (!cx.isConnected) return;
      const h = window.innerHeight;
      cx.querySelectorAll('.gl-item:not(.gl-visto), .gl-grupo-cab:not(.gl-visto)').forEach(el => {
        const r = el.getBoundingClientRect();
        if (r.top < h && r.bottom > 0) { el.classList.add('gl-visto'); if (olhoGrav) olhoGrav.unobserve(el); }
      });
    }, 1200);
  }

  async function abrirGravacoes() {
    marcarNav('#/gravacoes');
    B7.Rota.titulo(['Gravações']);
    esqueleto('lista');
    let gravacoes;
    const vale = B7.Rota.marca();
    try { gravacoes = await B7.DB.listarGravacoes(); } catch (e) { if (!vale()) return; return erro(e, 'abrirGravacoes'); }
    if (!vale()) return;   /* zzz4: a pessoa já foi para outra tela */

    const clientes = [...new Map(gravacoes.map(g => [g.client_id, g.cliente_nome])).entries()].sort((a, b) => String(a[1]).localeCompare(String(b[1]), 'pt-BR'));
    const meses = () => [...new Set(gravacoes.map(chaveMes).filter(Boolean))].sort().reverse();
    const resps = [...new Map(gravacoes.filter(g => g.videomaker_id).map(g => [g.videomaker_id, g.videomaker_nome])).entries()];
    const STATUS = [['Agendada', 'Marcadas'], ['Remarcada', 'Remarcadas'], ['Pendente', 'Sem data'], ['Gravada', 'Concluídas'], ['Cancelada', 'Canceladas'], ['', 'Todas']];
    const sel = (id, atual, ops, rot) => '<select class="campo fina gv-filtro' + (atual ? ' ativo' : '') + '" id="' + id + '" aria-label="' + esc(rot) + '">' +
      ops.map(([v, r]) => '<option value="' + esc(v) + '"' + (v === atual ? ' selected' : '') + '>' + esc(r) + '</option>').join('') + '</select>';
    const opcoesMes = () => [['', 'Todos os meses'], ['sem', 'Sem mês (antigas)']].concat(meses().map(k => [k, B7.Gravacao.mesRef(+k.slice(0, 4), +k.slice(5, 7))]));

    /* Espectro: rótulo (diárias dos próximos 10 dias) + título; a busca
       fica na linha do título; as pílulas de status e as ações numa linha
       só; os três seletores ficam atrás do botão "Filtros" */
    const hoje0 = hojeISO(), lim10 = (() => { const d = new Date(); d.setDate(d.getDate() + 10); return d.getFullYear() + '-' + String(d.getMonth() + 1).padStart(2, '0') + '-' + String(d.getDate()).padStart(2, '0'); })();
    const proximas = gravacoes.filter(g => ehAtivaComData(g) && String(g.data_gravacao).slice(0, 10) >= hoje0 && String(g.data_gravacao).slice(0, 10) <= lim10).length;
    painel().innerHTML = '<div class="conteudo gl-pagina">' +
      /* zzz17: título de página (h1) — o nome do topo do celular se
         recolhe enquanto ele está à vista — e a contagem como frase */
      '<div class="secao-topo gl-topo"><div class="gl-tit"><p class="v4-sobre">' + (proximas ? proximas + (proximas === 1 ? ' diária' : ' diárias') + ' nos próximos 10 dias' : 'Agenda de campo') + '</p><h1>Gravações</h1>' +
      '<p class="gl-conta"><b id="gv-conta">' + gravacoes.length + '</b> <span id="gv-conta-tx">gravaç' + (gravacoes.length === 1 ? 'ão' : 'ões') + '</span> · por mês de referência</p></div><div class="espaco"></div>' +
      (gravacoes.length ? '<label class="gl-busca"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><circle cx="11" cy="11" r="6.5"/><path d="M16 16l5 5"/></svg>' +
        '<input class="campo fina" id="fg-busca" type="search" placeholder="Buscar cliente ou gravação" aria-label="Buscar cliente ou gravação" value="' + esc(FG.busca || '') + '"></label>' : '') +
      '</div>' +
      '<div class="gl-filtros">' +
        '<div class="gl-barra-acoes">' +
          (gravacoes.length ? '<div class="filtro gl-status" id="filtro-status" role="group" aria-label="Status"></div>' : '<span></span>') +
          '<div class="gl-acoes">' +
            (gravacoes.length ? '<button class="b fina contorno gl-limpar" id="fg-limpar" hidden>Limpar filtros</button>' +
              '<button type="button" class="gl-bt-filtros" id="fg-abre" aria-expanded="false" aria-controls="fg-sels">' +
              '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"><path d="M4 6h16M7 12h10M10 18h4"/></svg>' +
              '<span>Filtros</span><b id="fg-qtd" hidden></b></button>' : '') +
            (B7.Perm && B7.Perm.podeRota('calendario') ? '<a class="b contorno gl-cal" href="#/calendario?v=mes&amp;tipo=gravacoes" aria-label="Calendário de gravações">' + IC_CAL + '<span class="gl-so-largo">Calendário</span></a>' : '') +
            '<button class="b pri gl-nova" data-nova-gravacao>' + IC.mais + 'Nova<span class="gl-so-largo">&nbsp;gravação</span></button>' +
          '</div></div>' +
        (gravacoes.length ? '<div class="gl-sels" id="fg-sels">' +
          sel('fg-cliente', FG.cliente, [['', 'Todos os clientes']].concat(clientes), 'Cliente') +
          '<span id="fg-mes-cx">' + sel('fg-mes', FG.mes, opcoesMes(), 'Mês de referência') + '</span>' +
          (resps.length ? sel('fg-resp', FG.resp, [['', 'Todos os responsáveis'], ['sem', 'Sem responsável']].concat(resps), 'Responsável') : '') +
        '</div>' : '') +
      '</div>' +
      (gravacoes.length ? '<div id="lista-gravacoes"></div>' : vazioGravacoes()) + '</div>';

    const passa = (g, semStatus) => {
      const t = (FG.busca || '').trim().toLowerCase();
      return (!t || (String(g.cliente_nome || '') + ' ' + String(g.nome || '')).toLowerCase().includes(t)) &&
        (!FG.cliente || g.client_id === FG.cliente) &&
        (!FG.mes || (FG.mes === 'sem' ? !g.competencia_ano : chaveMes(g) === FG.mes)) &&
        (!FG.resp || (FG.resp === 'sem' ? !g.videomaker_id : g.videomaker_id === FG.resp || (g.videomakers_extra || []).includes(FG.resp))) &&
        (semStatus || !FG.status || (g.situacao || 'Pendente') === FG.status);
    };
    const pintarStatus = () => {
      const f = document.getElementById('filtro-status'); if (!f) return;
      const base = gravacoes.filter(g => passa(g, true));
      f.innerHTML = STATUS.map(([v, r]) => {
        const n = v ? base.filter(g => (g.situacao || 'Pendente') === v).length : base.length;
        if (v && !n && FG.status !== v) return '';
        return '<button data-f="' + esc(v) + '"' + (FG.status === v ? ' class="on" aria-pressed="true"' : ' aria-pressed="false"') + '>' +
          esc(r) + '<span class="gl-n">' + n + '</span></button>';
      }).join('');
      f.querySelectorAll('button').forEach(b => b.onclick = () => { FG.status = b.dataset.f; aplicar(); });
    };
    /* zzz206: "Preparação 3/5 · faltam 2 dias" nas gravações que ainda vão acontecer */
    let prepMapa = null;
    const decorarPreparacao = cx => {
      if (!prepMapa) return;
      cx.querySelectorAll('.gl-item[data-gravacao]').forEach(el => {
        const p = prepMapa.get(el.dataset.gravacao), sub = el.querySelector('.gl-sub');
        if (!p || !sub || sub.querySelector('.gl-prep')) return;
        const tudo = p.feitos === p.total, urgente = !tudo && p.dias != null && p.dias <= 3;
        const faltas = (p.itens || []).filter(x => !x.ok).map(x => x.texto + (x.detalhe ? ' — ' + x.detalhe : ''));
        const s = document.createElement('span');
        s.className = 'gl-prep' + (tudo ? ' ok' : urgente ? ' urgente' : '');
        s.title = tudo ? 'Tudo pronto para gravar' : 'Falta: ' + faltas.join('; ');
        s.textContent = tudo ? 'Tudo pronto' : 'Preparação ' + p.feitos + '/' + p.total + (p.dias != null && p.dias >= 0 ? ' · ' + (p.dias === 0 ? 'hoje' : p.dias === 1 ? 'amanhã' : 'em ' + p.dias + ' dias') : '');
        sub.appendChild(s);
      });
    };
    B7.DB.gravacoesPreparacaoResumo().then(l => {
      prepMapa = new Map((l || []).map(p => [p.gravacao_id, p]));
      const cx = document.getElementById('lista-gravacoes'); if (cx) decorarPreparacao(cx);
    }).catch(() => {});
    const aplicar = () => {
      const lista = gravacoes.filter(g => passa(g));
      const cx = document.getElementById('lista-gravacoes'); if (!cx) return;
      cx.innerHTML = lista.length ? blocoCompetencia(lista)
        : '<div class="vazio gl-vazio"><b>Nenhuma gravação com esses filtros</b><p>Tente outro cliente, mês ou status.</p></div>';
      const conta = document.getElementById('gv-conta'); if (conta) conta.textContent = lista.length;
      const contaTx = document.getElementById('gv-conta-tx'); if (contaTx) contaTx.textContent = lista.length === 1 ? 'gravação' : 'gravações';
      const limpar = document.getElementById('fg-limpar');
      if (limpar) limpar.hidden = !(FG.busca || FG.cliente || FG.mes || FG.resp || FG.status);
      /* quantos seletores estão ativos (no botão "Filtros" do celular) */
      const qtd = document.getElementById('fg-qtd'), nSel = [FG.cliente, FG.mes, FG.resp].filter(Boolean).length;
      if (qtd) { qtd.textContent = nSel; qtd.hidden = !nSel; }
      pintarStatus();
      ligar();
      animarListaGravacoes(cx);
      decorarPreparacao(cx);
      cx.querySelectorAll('[data-definir-mes]').forEach(b => b.onclick = ev => {
        ev.stopPropagation(); B7.UI.fecharMenus && B7.UI.fecharMenus();
        const g = gravacoes.find(x => x.id === b.dataset.definirMes); if (!g) return;
        modalDefinirMes(g, () => {
          const c = document.getElementById('fg-mes-cx'); if (c) { c.innerHTML = sel('fg-mes', FG.mes, opcoesMes(), 'Mês de referência'); ligarSel('fg-mes', 'mes'); }
          aplicar();
        });
      });
    };
    const ligarSel = (id, k) => {
      const el = document.getElementById(id);
      if (el) el.onchange = () => { FG[k] = el.value; el.classList.toggle('ativo', !!el.value); aplicar(); };
    };
    [['fg-cliente', 'cliente'], ['fg-mes', 'mes'], ['fg-resp', 'resp']].forEach(([id, k]) => ligarSel(id, k));
    const abre = document.getElementById('fg-abre'), sels = document.getElementById('fg-sels');
    if (abre && sels) {
      /* começa aberto se já há seletor ativo (a pessoa voltou para a tela) */
      const abrir = v => { sels.classList.toggle('aberto', v); abre.setAttribute('aria-expanded', String(v)); abre.classList.toggle('on', v); };
      abrir(!!(FG.cliente || FG.mes || FG.resp));
      abre.onclick = () => abrir(!sels.classList.contains('aberto'));
    }
    const busca = document.getElementById('fg-busca');
    if (busca) busca.oninput = B7.UI.debounce(() => { FG.busca = busca.value; aplicar(); }, 120);
    const limpar = document.getElementById('fg-limpar');
    if (limpar) limpar.onclick = () => {
      Object.assign(FG, { busca: '', cliente: '', mes: '', resp: '', status: '' });
      if (busca) busca.value = '';
      ['fg-cliente', 'fg-mes', 'fg-resp'].forEach(id => { const el = document.getElementById(id); if (el) { el.value = ''; el.classList.remove('ativo'); } });
      aplicar();
    };
    ligar();
    aplicar();
    B7.Rota.aoSair(() => { if (olhoGrav) { olhoGrav.disconnect(); olhoGrav = null; } });
  }

  /* ================================================ ROTEIROS RECENTES
     Duas formas de ver a mesma lista:
       • Lista (padrão): agrupada por GRAVAÇÃO — é onde o roteiro vive e
         onde ele é gravado. Cabeçalho do grupo: cliente, gravação, quando
         grava e o andamento dos roteiros; cada linha: título, objetivo,
         estágio e quando foi mexido.
       • Cards: a grade antiga, mais compacta.
     Busca, estágio, cliente e ordenação trabalham em memória. Títulos
     digitados TODO EM MAIÚSCULAS aparecem em caixa de frase (só na tela). */
  const ROT_ORDEM = ['Em criação', 'Em revisão', 'Aprovado internamente', 'Pronto para gravar', 'Gravado'];
  function tituloTela(t) {
    const s = String(t || '').trim();
    if (!s) return 'Sem título';
    const letras = s.replace(/[^A-Za-zÀ-ÿ]/g, '');
    if (letras.length < 6 || letras !== letras.toUpperCase()) return s;
    const baixo = s.toLocaleLowerCase('pt-BR');
    return baixo.charAt(0).toLocaleUpperCase('pt-BR') + baixo.slice(1);
  }
  const hojeLocal = () => B7.Eventos ? B7.Eventos.DATAS.hoje() : new Date().toISOString().slice(0, 10);
  /* quando a gravação acontece, em uma frase curta */
  function quandoGrava(g) {
    if (!g) return '';
    const dia = g.data_gravacao ? String(g.data_gravacao).slice(0, 10) : null;
    const MES = B7.UI.MESES || [];
    if (g.situacao === 'concluida' || g.concluida_em || g.gravada_em) {
      const d = String(g.gravada_em || g.concluida_em || dia || '').slice(0, 10);
      return d ? 'Gravada em ' + B7.UI.dataBR(d).slice(0, 5) : 'Gravada';
    }
    if (dia) {
      const n = B7.Eventos ? B7.Eventos.DATAS.difDias(hojeLocal(), dia) : 0;
      return (n < 0 ? 'Era para ' : 'Grava ') + B7.UI.dataBR(dia).slice(0, 5) + (n === 0 ? ' · hoje' : n === 1 ? ' · amanhã' : n > 1 && n <= 14 ? ' · em ' + n + ' dias' : '');
    }
    if (g.competencia_mes && g.competencia_ano) return 'Ref. ' + (MES[g.competencia_mes - 1] || g.competencia_mes) + ' ' + g.competencia_ano + ' · sem data';
    return 'Sem data';
  }
  /* MÊS DO ROTEIRO: o mês selecionado na gravação (mês de referência);
     se a gravação ainda não tem mês, o mês em que o roteiro foi criado */
  function mesDoRoteiro(r) {
    const g = r.gravacao || {};
    if (g.competencia_ano && g.competencia_mes) return { ano: +g.competencia_ano, mes: +g.competencia_mes, origem: 'gravacao' };
    const d = r.created_at ? new Date(r.created_at) : new Date(r.updated_at || Date.now());
    return { ano: d.getFullYear(), mes: d.getMonth() + 1, origem: 'criacao' };
  }
  const chaveMesRot = m => m.ano + '-' + String(m.mes).padStart(2, '0');
  const rotuloMes = k => { const [a, m] = k.split('-').map(Number); return (B7.UI.MESES[m - 1] || m) + ' ' + a; };
  const IC_LIXO = '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"><path d="M4 7h16M10 11v6M14 11v6M5.5 7l1 12.5A1.5 1.5 0 0 0 8 21h8a1.5 1.5 0 0 0 1.5-1.5L18.5 7M9 7V4.5A1.5 1.5 0 0 1 10.5 3h3A1.5 1.5 0 0 1 15 4.5V7"/></svg>';
  /* 4.17.3: apagar roteiro direto da lista (vai para a Lixeira, com o nome digitado) */
  async function apagarRoteiroDaLista(id, nome) {
    const ok = await B7.UI.confirmar({ titulo: 'Apagar este roteiro?', texto: 'Ele vai para a Lixeira (dá para restaurar).', rotulo: 'Apagar roteiro', perigo: true,
      digitar: (nome || '').trim() || 'apagar' });
    if (!ok) return;
    try { await B7.Save.acao(() => B7.DB.paraLixeira('roteiros', id), 'Roteiro na lixeira'); B7.Rota.recarregar(); } catch (e) {}
  }
  function cardRoteiro(r) {
    const g = r.gravacao || {};
    const cliente = g.cliente_nome || 'Sem cliente';
    return '<div class="card-roteiro spot eleva" data-gravacao="' + esc(r.recording_session_id || (r.client_id ? 'banco-' + r.client_id : 'banco-geral')) +
      '" data-roteiro="' + esc(r.id) + '" data-total-roteiros="' + (g.total_roteiros || 0) + '" ' +
      'role="link" tabindex="0" aria-label="Abrir roteiro ' + esc(tituloTela(r.titulo)) + '">' +
      '<div class="cr-topo">' + B7.UI.avatarCliente(cliente, g.cliente_logo_url || null) +
        '<div class="cr-quem"><b>' + esc(cliente) + '</b>' +
        '<small>' + IC.gravacoes + esc(g.nome ? tituloTela(g.nome) : 'Gravação removida') + '</small></div>' +
      '</div>' +
      '<h3>' + esc(tituloTela(r.titulo)) + '</h3>' +
      (r.objetivo ? '<p>' + esc(r.objetivo) + '</p>' : '') +
      '<div class="cr-pe">' + B7.UI.chipRevisao(r.status) + '<button type="button" class="rt-apagar" data-apagar-roteiro="' + esc(r.id) + '" data-nome="' + esc(r.titulo || '') + '" title="Apagar roteiro" aria-label="Apagar roteiro">' + IC_LIXO + '</button>' +
        '<span class="cr-quando" title="' + esc(r.updated_at || '') + '">' + esc(B7.UI.quando(r.updated_at)) + '</span>' +
        (g.id ? '<span class="cr-data">' + esc(quandoGrava(g)) + '</span>' : '') +
      '</div></div>';
  }
  /* Espectro: uma linha da tabela (Roteiro · Cliente · Gravação · Atualizado · Situação) */
  function linhaRoteiroLista(r) {
    const g = r.gravacao || {};
    const cliente = g.cliente_nome || 'Sem cliente';
    const dia = g.data_gravacao ? B7.UI.dataBR(String(g.data_gravacao).slice(0, 10)).slice(0, 5) : '—';
    const qg = g.banco ? '' : quandoGrava(g);
    return '<div class="rt-linha" data-gravacao="' + esc(r.recording_session_id || (r.client_id ? 'banco-' + r.client_id : 'banco-geral')) + '" data-roteiro="' + esc(r.id) + '" role="link" tabindex="0" ' +
        'aria-label="Abrir roteiro ' + esc(tituloTela(r.titulo)) + '">' +
      '<span class="rt-l-tx"' + (r.objetivo ? ' title="' + esc(r.objetivo) + '"' : '') + '><b>' + esc(tituloTela(r.titulo)) + '</b></span>' +
      '<span class="rt-l-cli">' + B7.UI.avatarCliente(cliente, g.cliente_logo_url || null) +
        '<span class="rt-l-cli-tx"><b>' + esc(cliente) + '</b><small>' + esc(g.nome ? tituloTela(g.nome) : 'Gravação removida') + '</small></span></span>' +
      '<span class="rt-l-grav"' + (qg ? ' title="' + esc(qg) + '"' : '') + '>' + esc(g.banco ? '—' : dia) + '</span>' +
      '<span class="rt-l-quando" title="' + esc(r.updated_at || '') + '">' + esc(B7.UI.quando(r.updated_at)) + '</span>' +
      '<span class="rt-l-st">' + B7.UI.chipRevisao(r.status) + '</span>' +
      '<button type="button" class="rt-apagar" data-apagar-roteiro="' + esc(r.id) + '" data-nome="' + esc(r.titulo || '') + '" title="Apagar roteiro" aria-label="Apagar roteiro">' + IC_LIXO + '</button></div>';
  }
  const RT_TABELA_CAB = '<div class="rt-tab-cab" aria-hidden="true"><span>Roteiro</span><span>Cliente</span><span>Gravação</span><span>Atualizado</span><span>Situação</span><span></span></div>';

  async function abrirRoteiros() {
    marcarNav('#/roteiros');
    B7.Rota.titulo(['Roteiros']);
    esqueleto('lista', { n: 6 });
    let roteiros;
    const vale = B7.Rota.marca();
    try { roteiros = await B7.DB.roteirosRecentes(1000); } catch (e) { if (!vale()) return; return erro(e, 'abrirRoteiros'); }
    if (!vale()) return;   /* zzz4: a pessoa já foi para outra tela */
    /* 4.17.2: o Banco geral (sem cliente e sem gravação) fica numa seção
       própria no topo, em vez de virar um grupo "Sem cliente" nos meses */
    /* 4.79.1 (QA): roteiro de gravação arquivada sai daqui junto com a gravação (fica em Arquivados) */
    roteiros = roteiros.filter(r => !(r.gravacao && r.gravacao.archived_at));
    const gerais = roteiros.filter(r => !r.recording_session_id && !r.client_id);
    roteiros = roteiros.filter(r => r.recording_session_id || r.client_id);
    roteiros.forEach(r => { r._mes = mesDoRoteiro(r); r._chaveMes = chaveMesRot(r._mes); });
    const agoraMes = chaveMesRot({ ano: new Date().getFullYear(), mes: new Date().getMonth() + 1 });
    const meses = [...new Set(roteiros.map(r => r._chaveMes))].sort().reverse();

    const clientes = [...new Set(roteiros.map(r => r.gravacao && r.gravacao.cliente_nome).filter(Boolean))]
      .sort((a, b) => a.localeCompare(b, 'pt-BR'));
    let vista = 'lista';
    try { vista = localStorage.getItem('b7.roteiros.vista') === 'cards' ? 'cards' : 'lista'; } catch (e) {}
    const F = { status: 'Todos', cliente: '', termo: '', ordem: 'recentes', mes: '' };

    const ICL = '<svg viewBox="0 0 24 24"><path d="M8 6h12M8 12h12M8 18h12"/><circle cx="4" cy="6" r="1"/><circle cx="4" cy="12" r="1"/><circle cx="4" cy="18" r="1"/></svg>';
    const ICC = '<svg viewBox="0 0 24 24"><rect x="3.5" y="3.5" width="7.2" height="7.2" rx="2.3"/><rect x="13.3" y="3.5" width="7.2" height="7.2" rx="2.3"/><rect x="3.5" y="13.3" width="7.2" height="7.2" rx="2.3"/><rect x="13.3" y="13.3" width="7.2" height="7.2" rx="2.3"/></svg>';
    painel().innerHTML = '<div class="conteudo entra rt">' +
      '<div class="rt-cab"><div class="rt-cab-tx"><p class="v4-sobre" id="rt-sub">' + roteiros.length + ' roteiros, separados pelo mês da gravação</p><h1>Roteiros</h1></div>' +
        (roteiros.length ? '<div class="busca-local rt-busca"><svg viewBox="0 0 24 24"><circle cx="10.8" cy="10.8" r="6.8"/><path d="M20 20l-4.3-4.3"/></svg>' +
          '<input class="campo" id="rt-busca" type="search" placeholder="Buscar roteiro, cliente ou gravação…" autocomplete="off" aria-label="Buscar roteiros"></div>' : '') +
      '</div>' +
      (roteiros.length ?
        '<div class="rt-filtros">' +
        '<div class="filtro rolavel rt-status" id="rt-status" role="group" aria-label="Estágio"></div>' +
        '<div class="rt-barra-f">' +
          '<select class="campo rt-sel" id="rt-mes" aria-label="Mês"><option value="">Mês</option>' +
            meses.map(k => '<option value="' + k + '">' + esc(rotuloMes(k)) + (k === agoraMes ? ' (este mês)' : '') + '</option>').join('') + '</select>' +
          (clientes.length > 1 ? '<select class="campo rt-sel" id="rt-cliente" aria-label="Cliente">' +
            '<option value="">Cliente</option>' +
            clientes.map(c => '<option value="' + esc(c) + '">' + esc(c) + '</option>').join('') + '</select>' : '') +
          '<select class="campo rt-sel" id="rt-ordem" aria-label="Ordenar">' +
            '<option value="recentes">Recentes</option><option value="gravacao">Próx. gravação</option><option value="cliente">Cliente A–Z</option></select>' +
          '<button class="b fina contorno" id="rt-limpar-f" style="display:none">Limpar</button>' +
          '<div class="filtro rt-vista" role="group" aria-label="Forma de ver">' +
            '<button data-vista="lista" aria-label="Tabela" title="Tabela">' + ICL + '<span>Lista</span></button>' +
            '<button data-vista="cards" aria-label="Cards" title="Cards">' + ICC + '<span>Cards</span></button></div>' +
          '<button class="b fina contorno rt-novo" data-nova-gravacao aria-label="Nova gravação">' + IC.mais + '<span>Nova gravação</span></button>' +
          '<button class="b fina pri" data-ir="#/gravacao/banco-geral/roteiros?ia=novo" title="Roteiro sem cliente e sem gravação">' + IC.mais + '<span>Novo roteiro</span></button>' +
        '</div></div>' +
        '<div id="lista-roteiros"></div>'
      : estadoB7(IC.roteiros, 'Nenhum roteiro ainda.',
          'Crie uma gravação e escreva o primeiro roteiro: ele aparece aqui assim que for salvo.',
          '<button class="b pri" data-nova-gravacao>' + IC.mais + 'Nova gravação</button>' +
          '<button class="b contorno" data-ir="#/gravacao/banco-geral/roteiros?ia=novo">' + IC.mais + 'Novo roteiro sem cliente</button>')) +
      '<section class="rt-geral"><header class="rt-geral-cab"><span><b>Banco geral</b><small>Ideias e modelos de roteiro, sem cliente. Quando for usar, “Mover para…” ou “Duplicar para…” um cliente.</small></span>' +
        '<button class="b fina contorno" data-ir="#/gravacao/banco-geral/roteiros?ia=novo">' + IC.mais + 'Novo</button></header>' +
        (gerais.length ? '<div class="rt-geral-lista rt-tabela">' + RT_TABELA_CAB + gerais.map(linhaRoteiroLista).join('') + '</div>' : '<p class="rt-geral-vazio">Nenhum roteiro no banco geral.</p>') +
      '</section>' +
      '</div>';
    ligar();
    /* lixeira de cada roteiro (delegado: a lista é redesenhada pelos filtros) */
    if (!painel().__rtApagar) painel().__rtApagar = true, painel().addEventListener('click', e => {
      const b = e.target.closest('[data-apagar-roteiro]'); if (!b) return;
      e.stopPropagation(); e.preventDefault();
      apagarRoteiroDaLista(b.dataset.apagarRoteiro, b.dataset.nome);
    }, true);
    painel().querySelectorAll('.rt-geral [data-roteiro]').forEach(el => {
      const ir = () => { location.hash = '#/gravacao/banco-geral/roteiros?roteiro=' + el.dataset.roteiro; };
      el.onclick = ir; el.onkeydown = e => { if (e.key === 'Enter') ir(); };
    });
    if (!roteiros.length) return;

    const norm = t => String(t || '').toLowerCase().normalize('NFD').replace(/[̀-ͯ]/g, '');
    const passaBase = r => {
      const g = r.gravacao || {};
      if (F.cliente && g.cliente_nome !== F.cliente) return false;
      if (F.mes && r._chaveMes !== F.mes) return false;
      /* zzz48: campo vazio virava a palavra "undefined" dentro do texto
         buscado — digitar "und" trazia justamente os roteiros incompletos. */
      if (F.termo && !norm([r.titulo, g.cliente_nome, g.nome, r.objetivo].filter(Boolean).join(' ')).includes(F.termo)) return false;
      return true;
    };
    const chaveGrav = g => { const d = g && g.data_gravacao ? String(g.data_gravacao).slice(0, 10) : null; const passou = !d || d < hojeLocal() || (g && (g.gravada_em || g.concluida_em)); return (passou ? '1' : '0') + (d || '9999'); };
    function pintarStatus(base) {
      const cx = document.getElementById('rt-status'); if (!cx) return;
      const n = k => k === 'Todos' ? base.length : base.filter(r => (r.status || 'Em criação') === k).length;
      cx.innerHTML = ['Todos'].concat(ROT_ORDEM).map(k =>
        '<button data-f="' + esc(k) + '" class="' + (F.status === k ? 'on' : '') + '" aria-pressed="' + (F.status === k) + '">' +
          (k === 'Todos' ? '' : '<i class="rt-pt ' + (B7.UI.CLASSE_REVISAO[k] || '') + '"></i>') + esc(k) + '<span class="rt-n">' + n(k) + '</span></button>').join('');
      cx.querySelectorAll('button').forEach(b => b.onclick = () => { F.status = b.dataset.f; aplicar(); });
    }
    function aplicar() {
      const base = roteiros.filter(passaBase);
      pintarStatus(base);
      const lista = base.filter(r => F.status === 'Todos' || (r.status || 'Em criação') === F.status);
      const cx = document.getElementById('lista-roteiros'); if (!cx) return;
      const sub = document.getElementById('rt-sub');
      if (sub) sub.textContent = (lista.length === roteiros.length ? roteiros.length + ' roteiros, separados pelo mês da gravação'
        : lista.length + ' de ' + roteiros.length + ' roteiros');
      const filtrando = F.status !== 'Todos' || F.cliente || F.termo || F.mes;
      const lp = document.getElementById('rt-limpar-f'); if (lp) lp.style.display = filtrando ? '' : 'none';
      painel().querySelectorAll('[data-vista]').forEach(b => { b.classList.toggle('on', b.dataset.vista === vista); b.setAttribute('aria-pressed', b.dataset.vista === vista); });
      if (!lista.length) {
        cx.className = '';
        cx.innerHTML = '<div class="estado-b7 leve"><div class="b7-marca fraca"></div>' +
          '<div class="ilu">' + IC.roteiros + '</div><b>Nenhum roteiro com esses filtros.</b>' +
          '<p>Tente outra palavra, outro estágio ou outro cliente.</p>' +
          '<div class="acoes"><button class="b contorno" id="rt-limpar">Limpar filtros</button></div></div>';
        const l = document.getElementById('rt-limpar'); if (l) l.onclick = limpar;
        return;
      }
      /* uma seção por MÊS (mais novo primeiro); dentro dela, a vista escolhida */
      const porMes = new Map();
      lista.forEach(r => { if (!porMes.has(r._chaveMes)) porMes.set(r._chaveMes, []); porMes.get(r._chaveMes).push(r); });
      const corpoMes = itens => {
        if (vista === 'cards') {
          const ord = itens.slice();
          if (F.ordem === 'cliente') ord.sort((a, b) => String((a.gravacao || {}).cliente_nome || '').localeCompare(String((b.gravacao || {}).cliente_nome || ''), 'pt-BR'));
          if (F.ordem === 'gravacao') ord.sort((a, b) => chaveGrav(a.gravacao).localeCompare(chaveGrav(b.gravacao)));
          return '<div class="grade grade-roteiros">' + ord.map(cardRoteiro).join('') + '</div>';
        }
        /* agrupa por gravação, mantendo a ordem de "mexido por último" */
        const grupos = [], idx = new Map();
        itens.forEach(r => {
          const k = r.recording_session_id || (r.gravacao && r.gravacao.id);
          if (!idx.has(k)) { const grp = { id: k, gravacao: r.gravacao, itens: [], recente: r.updated_at }; idx.set(k, grp); grupos.push(grp); }
          idx.get(k).itens.push(r);
        });
        if (F.ordem === 'cliente') grupos.sort((a, b) => String((a.gravacao || {}).cliente_nome || '').localeCompare(String((b.gravacao || {}).cliente_nome || ''), 'pt-BR') || String(b.recente).localeCompare(String(a.recente)));
        if (F.ordem === 'gravacao') grupos.sort((a, b) => chaveGrav(a.gravacao).localeCompare(chaveGrav(b.gravacao)));
        /* Espectro: uma tabela por mês; os roteiros da mesma gravação continuam juntos */
        return '<div class="rt-lista rt-tabela">' + RT_TABELA_CAB + grupos.map(grp => grp.itens.map(linhaRoteiroLista).join('')).join('') + '</div>';
      };
      cx.className = 'rt-meses';
      cx.innerHTML = [...porMes.keys()].sort().reverse().map(k => {
        const itens = porMes.get(k);
        const pelaCriacao = itens.filter(r => r._mes.origem === 'criacao').length;
        const gravs = new Set(itens.map(r => r.recording_session_id)).size;
        return '<section class="rt-mes' + (k === agoraMes ? ' atual' : '') + '" data-mes="' + k + '" aria-label="' + esc(rotuloMes(k)) + '">' +
          '<header class="rt-mes-cab"><h2>' + esc(rotuloMes(k)) + '</h2>' +
            (k === agoraMes ? '<em>Este mês</em>' : '') +
            '<span>' + itens.length + ' roteiro' + (itens.length > 1 ? 's' : '') + ' · ' + gravs + ' gravaç' + (gravs > 1 ? 'ões' : 'ão') + '</span>' +
            (pelaCriacao ? '<small title="A gravação ainda não tem mês de referência: o roteiro entra pelo mês em que foi criado.">' + pelaCriacao + ' pelo mês de criação</small>' : '') +
          '</header>' + corpoMes(itens) + '</section>';
      }).join('');
      ligar();
    }
    function limpar() {
      Object.assign(F, { status: 'Todos', cliente: '', termo: '', mes: '' });
      const sm = document.getElementById('rt-mes'); if (sm) { sm.value = ''; sm.classList.remove('ativo'); }
      const b = document.getElementById('rt-busca'); if (b) b.value = '';
      const s = document.getElementById('rt-cliente'); if (s) { s.value = ''; s.classList.remove('ativo'); }
      aplicar();
    }
    const busca = document.getElementById('rt-busca');
    if (busca) busca.oninput = B7.UI.debounce(() => { F.termo = norm(busca.value.trim()); aplicar(); }, 120);
    const sc = document.getElementById('rt-cliente');
    if (sc) sc.onchange = () => { F.cliente = sc.value; sc.classList.toggle('ativo', !!sc.value); aplicar(); };
    const smes = document.getElementById('rt-mes');
    if (smes) smes.onchange = () => { F.mes = smes.value; smes.classList.toggle('ativo', !!smes.value); aplicar(); };
    const so = document.getElementById('rt-ordem');
    if (so) so.onchange = () => { F.ordem = so.value; aplicar(); };
    const lf = document.getElementById('rt-limpar-f'); if (lf) lf.onclick = limpar;
    painel().querySelectorAll('[data-vista]').forEach(b => b.onclick = () => {
      vista = b.dataset.vista;
      try { localStorage.setItem('b7.roteiros.vista', vista); } catch (e) {}
      aplicar();
    });
    aplicar();
  }

  /* ========================================================= CLIENTES */
  async function abrirClientes() {
    marcarNav('#/clientes');
    B7.Rota.titulo(['Clientes']);
    esqueleto('lista');
    let clientes;
    const vale = B7.Rota.marca();
    try { clientes = ordenarClientes(await B7.DB.listarClientes()); }
    catch (e) { if (!vale()) return; return erro(e, 'abrirClientes'); }
    if (!vale()) return;   /* zzz4: a pessoa já foi para outra tela */

    /* zzz14: tela redesenhada — cabeçalho padrão (o título grande some do
       topo enquanto está à vista), busca + pílulas com contagem, ordem
       Recentes/A–Z, fixados em grupo próprio e cartões com logo grande,
       contadores e última atividade. Mesmas ações (ligar()) de antes. */
    /* 4.43.0: clientes inativos (pausado/cancelado) ficam fora da lista principal */
    const inativo = c => c.servico && c.servico !== 'ativo';
    const inativosN = clientes.filter(inativo).length;
    const todosClientes = clientes;
    clientes = clientes.filter(c => !inativo(c));
    const comGrav = clientes.filter(c => c.total_gravacoes > 0).length;
    const fixadosN = clientes.filter(c => c.is_pinned).length;
    const avulsosN = clientes.filter(c => c.contrato === 'avulso').length;
    /* Espectro (quadro Clientes): rótulo com o tamanho da carteira + título; uma linha só com as pílulas
       de filtro ("Ativos · 32") à esquerda e as ações à direita; grade de cartões de 4 colunas. A busca e a
       ordem (que o quadro não desenha) ficam na linha do título. Mesmos ids, data-atributos e ações. */
    const pil = (id, rot, n) => '<button type="button" class="clx-pil' + (id === 'todos' ? ' on' : '') + '" data-f="' + id + '">' + rot + ' · ' + n + '</button>';
    const icx = d => '<svg class="clx-ic" viewBox="0 0 24 24" aria-hidden="true">' + d + '</svg>';
    const acoesCab = '<div class="clx-acoes">' +
      /* 4.89.0: preencher o cadastro dos clientes com o que já está no Núcleo 7 (administrador) */
      (B7.N7Puxar && B7.Auth && B7.Auth.ehAdmin && B7.Auth.ehAdmin() && !souParceira() ? '<button class="b contorno fina" data-n7-todos>' + icx('<path d="M12 4v11M7 10l5 5 5-5M4 20h16"/>') + '<span>Puxar cadastros do Núcleo 7</span></button>' : '') +
      '<button class="b pri fina clx-novo" data-novo-cliente>' + icx('<path d="M12 5v14M5 12h14"/>') + '<span>Novo cliente</span></button></div>';
    painel().innerHTML = '<div class="conteudo cl2 clx">' +
      '<div class="cab-conteudo clx-cab"><div class="clx-tit"><p class="v4-sobre">' + clientes.length + ' marca' + (clientes.length === 1 ? '' : 's') + ' na carteira</p><h1>Clientes</h1></div>' +
        (todosClientes.length
          ? '<label class="clx-busca">' + icx('<circle cx="11" cy="11" r="6.5"/><path d="M16 16l5 5"/>') +
              '<input id="busca-cli" placeholder="Buscar cliente" autocomplete="off" aria-label="Buscar cliente"></label>' +
            '<div class="clx-ordem" id="ordem-cli" role="group" aria-label="Ordem">' +
              '<button type="button" data-o="recentes">Recentes</button><button type="button" class="on" data-o="az">A–Z</button></div>'
          : acoesCab) + '</div>' +
      (todosClientes.length
        ? '<div class="clx-barra">' +
            '<div class="clx-pils" id="filtro-cli" role="group" aria-label="Filtrar clientes">' +
              pil('todos', 'Ativos', clientes.length) +
              (fixadosN ? pil('fixados', 'Fixados', fixadosN) : '') +
              /* zzz274: com algum cliente avulso, dá para separar quem é mensal de quem comprou um projeto */
              (avulsosN ? pil('mensal', 'Mensais', clientes.length - avulsosN) + pil('avulso', 'Avulsos', avulsosN) : '') +
              pil('com', 'Com gravações', comGrav) + pil('sem', 'Sem gravações', clientes.length - comGrav) +
              (inativosN ? pil('inativos', 'Inativos', inativosN) : '') +
            '</div>' + acoesCab +
          '</div>' +
          '<div id="lista-cli"></div>'
        : vazioClientes()) + '</div>';

    let filtroAtual = 'todos', termo = '', ordem = 'az';   /* 4.43.1: padrão A–Z */
    const aplicar = () => {
      const cx = document.getElementById('lista-cli');
      if (!cx) return;
      let lista = filtroAtual === 'inativos' ? todosClientes.filter(inativo) : clientes.slice();
      if (filtroAtual === 'com') lista = lista.filter(c => c.total_gravacoes > 0);
      if (filtroAtual === 'sem') lista = lista.filter(c => !c.total_gravacoes);
      if (filtroAtual === 'fixados') lista = lista.filter(c => c.is_pinned);
      if (filtroAtual === 'mensal') lista = lista.filter(c => c.contrato !== 'avulso');
      if (filtroAtual === 'avulso') lista = lista.filter(c => c.contrato === 'avulso');
      if (termo) lista = lista.filter(c => c.nome.toLowerCase().includes(termo));
      lista.sort(ordem === 'az'
        ? (a, b) => String(a.nome).localeCompare(String(b.nome), 'pt-BR')
        : (a, b) => String(b.ultima_atividade).localeCompare(String(a.ultima_atividade)));
      const fix = lista.filter(c => c.is_pinned), resto = lista.filter(c => !c.is_pinned);
      /* Espectro: uma grade só, fixados na frente (a estrela acesa marca quem é) */
      cx.innerHTML = lista.length
        ? '<div class="clx-grade">' + (fix.length && !termo ? fix.concat(resto) : lista).map((c, i) => cartaoCliente2(c, i)).join('') + '</div>'
        : '<div class="clx-vazio"><b>Nenhum cliente aqui' + (termo ? ' para “' + esc(termo) + '”' : '') + '.</b><p>Tente outro filtro ou outra busca.</p></div>';
      ligar();
    };
    aplicar();
    ligar();
    const f = document.getElementById('filtro-cli');
    if (f) f.querySelectorAll('button').forEach(b => b.onclick = () => {
      f.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b));
      filtroAtual = b.dataset.f; aplicar();
    });
    const o = document.getElementById('ordem-cli');
    if (o) o.querySelectorAll('button').forEach(b => b.onclick = () => {
      o.querySelectorAll('button').forEach(x => x.classList.toggle('on', x === b));
      ordem = b.dataset.o; aplicar();
    });
    const busca = document.getElementById('busca-cli');
    if (busca) busca.oninput = B7.UI.debounce ? B7.UI.debounce(() => { termo = busca.value.trim().toLowerCase(); aplicar(); }, 100)
      : () => { termo = busca.value.trim().toLowerCase(); aplicar(); };
  }

  /* cartão da tela Clientes (zzz14): logo grande, contadores com ícone,
     última atividade; fixar e ⋯ com as mesmas ações do cartão antigo */
  const IC_CL2 = {
    grav: '<svg viewBox="0 0 24 24" aria-hidden="true"><rect x="2.5" y="6.5" width="12.5" height="11" rx="3.1"/><path d="M15 10.7l4.8-3a.8.8 0 0 1 1.2.7v7.2a.8.8 0 0 1-1.2.7l-4.8-3z"/></svg>',
    rot: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M7 3.5h6.1a2 2 0 0 1 1.4.6l4.4 4.4a2 2 0 0 1 .6 1.4V18a2.5 2.5 0 0 1-2.5 2.5H7A2.5 2.5 0 0 1 4.5 18V6A2.5 2.5 0 0 1 7 3.5z"/></svg>',
    estrela: '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M12 3l2.8 5.8 6.2.9-4.5 4.4 1 6.2L12 17.4 6.5 20.3l1-6.2L3 9.7l6.2-.9z"/></svg>'
  };
  function cartaoCliente2(c, i) {
    const qd = c.ultima_atividade ? B7.UI.quando(c.ultima_atividade) : '';
    const inat = c.servico && c.servico !== 'ativo';
    /* Espectro (quadro Clientes): logo 48 + estrela no alto, nome, linha de apoio e rodapé. O quadro mostra
       segmento e "% do mês entregue", que o cadastro não tem: entram o tipo de contrato, o ano do cadastro
       e os contadores reais. A cor do quadrado sem logo sai do nome (sempre a mesma para o mesmo cliente). */
    let tom = 0; for (const ch of String(c.nome || '')) tom = (tom * 31 + ch.codePointAt(0)) % 997;
    const ano = c.created_at ? String(c.created_at).slice(0, 4) : '';
    const avulso = c.contrato === 'avulso';
    return '<div class="cl2-card clx-card' + (c.is_pinned ? ' fixado' : '') + (c.total_gravacoes ? '' : ' sem-grav') + (inat ? ' inativo' : '') + '" data-cliente="' + esc(c.id) + '"' +
        ' style="--i:' + Math.min(i, 16) + '" tabindex="0" title="Abrir ' + esc(c.nome) + '">' +
      '<div class="clx-topo"><span class="clx-logo" data-tom="' + (tom % 6) + '">' + B7.UI.avatarCliente(c.nome, c.logo_url) + '</span>' +
        '<div class="clx-card-acoes">' +
          '<div class="menu"><button class="ico" onclick="event.stopPropagation()" aria-label="Ações de ' + esc(c.nome) + '">⋯</button><div class="lista">' +
            '<button data-abrir-cli="' + esc(c.id) + '">Abrir workspace</button>' +
            '<button data-nova-gravacao="' + esc(c.id) + '">Nova gravação</button>' +
            '<button data-editar-cli="' + esc(c.id) + '">Editar cliente</button>' +
            '<button data-fixar="' + esc(c.id) + '" data-fixado="' + (c.is_pinned ? '1' : '0') + '">' + (c.is_pinned ? 'Desafixar' : 'Fixar no topo') + '</button>' +
            (ehAdmin() ? (inat ? '<button data-reativar-cli="' + esc(c.id) + '">Reativar cliente</button>' : '<button data-desativar-cli="' + esc(c.id) + '">Desativar cliente</button>') : '') + '<hr>' +
            (c.teste ? '' : '<button class="perigo" data-excluir-cli="' + esc(c.id) + '">Excluir cliente</button>') +
          '</div></div>' +
          '<button class="ico pin clx-pin' + (c.is_pinned ? ' fixado' : '') + '" data-fixar="' + esc(c.id) + '" data-fixado="' + (c.is_pinned ? '1' : '0') + '"' +
            ' title="' + (c.is_pinned ? 'Desafixar cliente' : 'Fixar no topo') + '" aria-label="' + (c.is_pinned ? 'Desafixar ' : 'Fixar ') + esc(c.nome) + '">' + IC_CL2.estrela + '</button>' +
        '</div></div>' +
      '<div class="clx-tx"><b>' + esc(c.nome) + (c.teste ? ' <i class="tag-teste" title="Cliente fictício: fora dos números do Panorama e da TV">teste</i>' : '') +
          (inat ? ' <i class="tag-inativo" title="' + esc((c.servico === 'cancelado' ? 'Contrato cancelado' : 'Inativo') + (c.servico_desde ? ' desde ' + B7.UI.dataBR(c.servico_desde) : '') + (c.servico_nota_interna ? ' — ' + c.servico_nota_interna : '')) + '">' + (c.servico === 'cancelado' ? 'cancelado' : 'inativo') + '</i>' : '') + '</b>' +
        '<span class="clx-sub"' + (avulso ? ' title="Cliente avulso: comprou um projeto pontual, não tem mês contratado"' : '') + '>' +
          (avulso ? 'Avulso' : 'Mensal') + (ano ? ' · desde ' + esc(ano) : '') + '</span></div>' +
      '<p class="clx-pe"><span title="Gravações">' + c.total_gravacoes + ' gravaç' + (c.total_gravacoes === 1 ? 'ão' : 'ões') + '</span> · ' +
        '<span title="Roteiros">' + c.total_roteiros + ' roteiro' + (c.total_roteiros === 1 ? '' : 's') + '</span>' +
        (qd ? ' · <span class="clx-quando">' + esc(qd) + '</span>' : '') + '</p>' +
    '</div>';
  }

  /* ====================================================== UM CLIENTE */
  /* ===================================================================
     WORKSPACE DO CLIENTE
     Não é o dashboard geral filtrado: é a visão daquele cliente —
     capa, resumo próprio, atividade, gravações, roteiros e atalhos.
     A identidade continua sendo a B7; a marca do cliente entra pela
     logo e pelo conteúdo, nunca pelas cores da interface.
     =================================================================== */
  let abaCliente = 'geral';

  /* =================================================================
     HUB DO CLIENTE
     O cliente é o contexto; cada área (Editorial, Gravações, Vídeos…) é
     uma SEÇÃO dele, com endereço próprio — #/cliente/<id>/<secao> —, então
     Voltar, recarregar e link direto funcionam. A seção é uma lente sobre
     os registros canônicos: abrir um item leva à tela canônica dele (a
     mesma do módulo global), que sabe voltar para cá (?de=cliente).
     Uma seção só aparece para quem pode abrir o destino canônico dela:
     o hub nunca dá acesso a nada que o módulo global não daria.
     Nova seção (ex.: Marca, no futuro) = mais uma linha aqui + o desenho.
     ================================================================= */
  const SECOES_CLIENTE = [
    { k: 'geral', r: 'Visão geral' },
    { k: 'cadastro', r: 'Cadastro', cadastro: true },
    { k: 'linhas', r: 'Editorial', rota: 'linha' },
    { k: 'gravacoes', r: 'Gravações', rota: 'gravacao' },
    { k: 'roteiros', r: 'Roteiros', rota: 'gravacao' },
    { k: 'video', r: 'Vídeos', rota: 'video' },
    { k: 'design', r: 'Design', rota: 'design' },
    { k: 'ideias', r: 'Ideias' },
    { k: 'projetos', r: 'Projetos', rota: 'projetos', equipe: true },
    { k: 'inteligencia', r: 'Inteligência' },
    { k: 'arquivados', r: 'Arquivados', equipe: true }
  ];
  const podeIrRota = r => !B7.Perm || B7.Perm.podeRota(r);
  const souEquipeCli = () => !(B7.Auth && B7.Auth.usuario()) || (B7.Auth.ehEquipe && B7.Auth.ehEquipe());
  /* 5.25.0: agência parceira com Clientes — só Visão geral e Cadastro (os outros módulos ainda não foram liberados) */
  const souParceira = () => !!(B7.Auth && B7.Auth.ehParceira && B7.Auth.ehParceira());
  const secaoVisivel = s => (!s.rota || podeIrRota(s.rota)) && (!s.equipe || souEquipeCli()) && (!s.cadastro || !!B7.Cadastro) &&
    (!souParceira() || s.k === 'geral' || s.k === 'cadastro');
  /* zzz164: como a B7 trabalha com o cliente — linha editorial (padrão),
     conteúdo por semana ou só roteiros. Só muda o que a tela mostra. */
  /* zzz166: as formas de trabalho SOMAM — um cliente pode ter linha
     editorial, pauta semanal e roteiros/trends ao mesmo tempo. Guardado
     em clientes.modo como lista ("linha,roteiros"). */
  const MODOS_CLIENTE = [
    ['linha', 'Linha editorial', 'planejamento do mês, conteúdos e calendário'],
    ['semana', 'Pauta semanal', 'conteúdo montado semana a semana (status semanal)'],
    ['roteiros', 'Roteiros e trends', 'a B7 faz roteiros, gravações e trends']
  ];
  const modosDe = c => { const l = String((c && c.modo) || 'linha').split(',').filter(x => MODOS_CLIENTE.some(m => m[0] === x)); return l.length ? l : ['linha']; };
  const campoModo = atual => '<div class="mb" data-campo-modo><label class="rot">COMO TRABALHAMOS COM ESTE CLIENTE <span class="leve">— marque tudo o que vale</span></label><div class="cli-modos">' +
    MODOS_CLIENTE.map(x => '<label class="cli-modo"><input type="checkbox" name="cli-modo" value="' + x[0] + '"' + (modosDe({ modo: atual }).includes(x[0]) ? ' checked' : '') + '>' +
      '<span><b>' + x[1] + '</b><small>' + x[2] + '</small></span></label>').join('') + '</div></div>';
  const rotulosModo = modo => modosDe({ modo }).map(k => (MODOS_CLIENTE.find(x => x[0] === k) || [, k])[1]).join(' · ');
  const lerModo = m => { const l = [...m.querySelectorAll('input[name="cli-modo"]:checked')].map(r => r.value); return (l.length ? l : ['linha']).join(','); };
  const hrefSecao = (id, k) => '#/cliente/' + id + (k === 'geral' ? '' : '/' + k);
  /* zzz274: contrato — mensal (produção todo mês) ou avulso (comprou um
     projeto pontual: um vídeo, uma edição). Avulso não entra nas contas de
     "mês atrasado" do Panorama e da Gestão e não usa o portal. */
  const campoContrato = atual => '<div class="mb"><label class="rot">CONTRATO</label><div class="cli-modos cli-contrato">' +
    [['mensal', 'Mensal', 'produção todo mês'], ['avulso', 'Avulso', 'comprou um projeto pontual (vídeo, edição)']].map(x =>
      '<label class="cli-modo"><input type="radio" name="cli-contrato" value="' + x[0] + '"' + ((atual || 'mensal') === x[0] ? ' checked' : '') + '>' +
      '<span><b>' + x[1] + '</b><small>' + x[2] + '</small></span></label>').join('') + '</div></div>';
  /* no avulso, "como trabalhamos" não se aplica — o que vale é o projeto: o campo some */
  const ligarContrato = m => {
    const pintar = () => { const c = m.querySelector('[data-campo-modo]'); if (c) c.hidden = lerContrato(m) === 'avulso'; };
    m.querySelectorAll('input[name="cli-contrato"]').forEach(r => r.addEventListener('change', pintar));
    pintar();
  };
  const lerContrato = m => { const r = m.querySelector('input[name="cli-contrato"]:checked'); return r ? r.value : 'mensal'; };

  /* cabeçalho compacto + seções: o mesmo em todas as seções do cliente
     (inclusive as que moram em js/conteudo.js: Editorial, Ideias, Inteligência) */
  function shellCliente(c, secao) {
    /* as ações são as mesmas que a capa antiga mostrava a toda a equipe
       interna (o RLS de clientes/gravacoes libera admin, coordenador,
       designer e videomaker). Restringir é decisão de permissão, não de tela. */
    const gestor = souEquipeCli();
    const criaGravacao = gestor;
    const quandoTx = c.ultima_atividade ? 'atualizado ' + B7.UI.quando(c.ultima_atividade) : '';
    const resumoMes = B7.ResumoMes && gestor && c.contrato !== 'avulso' && !souParceira();
    const avulso = c.contrato === 'avulso';
    const criaProjeto = gestor && B7.Projetos && B7.Projetos.podeGerir();
    /* Espectro (quadros "Cliente"): trilha em caixa-alta no lugar do "‹ Clientes"; na visão geral o título é
       "Cliente" e o cabeçalho vira a faixa do Espectro (logo 72, nome 32, "Ver como cliente"); nas outras
       seções o título é o nome e as ações ficam na linha dele. Mesmos data-atributos e ações. */
    const geral = !secao || secao === 'geral', rotSec = (SECOES_CLIENTE.find(s => s.k === secao) || {}).r;
    return '<div class="cli-shell' + (geral ? ' cli-geral' : '') + '">' +
      '<p class="v4-sobre cli-trilha">' + (podeIrRota('clientes') ? '<a class="cli-voltar" href="#/clientes">Clientes</a>' : '<span>Clientes</span>') +
        '<i aria-hidden="true">›</i><span>' + esc(c.nome) + '</span>' + (!geral && rotSec ? '<i aria-hidden="true">›</i><span>' + esc(rotSec) + '</span>' : '') + '</p>' +
      (geral ? '<p class="cli-tit-geral" aria-hidden="true">Cliente</p>' : '') +
      '<header class="cli-cab">' +
        B7.UI.avatarCliente(c.nome, c.logo_url, 'cli-av') +
        '<div class="cli-cab-tx"><h1>' + esc(c.nome) + '</h1>' +
          ((quandoTx || modosDe(c).join() !== 'linha' || c.contrato === 'avulso') ? '<p class="cli-meta">' +
            (c.contrato === 'avulso' ? '<span class="cli-modo-chip avulso">Avulso</span>' : '') +
            (modosDe(c).join() !== 'linha' ? modosDe(c).map(k => '<span class="cli-modo-chip">' + esc(MODOS_CLIENTE.find(x => x[0] === k)[1]) + '</span>').join('') : '') +
            esc(quandoTx) + '</p>' : '') + '</div>' +
        (gestor ? '<div class="cli-acoes">' +
          (ehAdmin() ? '<button class="b cli-ver-como" data-ir="#/previa/' + esc(c.id) + '">' + IC_OLHO + '<span>Ver como cliente</span></button>' : '') +
          /* zzz274: no cliente avulso, o botão principal abre um projeto (o projeto já monta gravação, roteiro e edição) */
          (avulso && criaProjeto ? '<button class="b pri fina cli-so-largo" data-novo-projeto>' + IC.mais + '<span>Novo projeto</span></button>'
            : criaGravacao ? '<button class="b pri fina cli-so-largo" data-nova-gravacao="' + esc(c.id) + '">' + IC.mais + '<span>Nova gravação</span></button>' : '') +
          (resumoMes ? '<button class="b contorno fina cli-so-largo" data-resumo-mes>Resumo do mês</button>' : '') +
          '<div class="menu"><button class="ico" aria-label="Mais ações do cliente">⋯</button><div class="lista">' +
            (criaGravacao ? '<button data-nova-gravacao="' + esc(c.id) + '">Nova gravação</button>' : '') +
            (criaProjeto ? '<button data-novo-projeto>Novo projeto avulso</button>' : '') +
            (resumoMes ? '<button data-resumo-mes>Resumo do mês</button>' : '') +
            '<button data-editar-cli="' + esc(c.id) + '">Editar cliente</button>' +
            (ehAdmin() ? '<button data-ir="#/previa/' + esc(c.id) + '">Visualizar como cliente</button>' : '') +
            (ehAdmin() ? (c.servico && c.servico !== 'ativo' ? '<button data-reativar-cli="' + esc(c.id) + '">Reativar cliente</button>' : '<button data-desativar-cli="' + esc(c.id) + '">Desativar cliente</button>') : '') +
            (c.teste ? '' : '<hr><button class="perigo" data-excluir-cli="' + esc(c.id) + '">Excluir cliente</button>') +
          '</div></div></div>' : '') +
      '</header>' +
    '</div>' +
    /* fora do .cli-shell (irmã do corpo) para poder grudar no topo
       enquanto a página rola */
    '<nav class="cli-secoes" aria-label="Seções do cliente"><div class="cli-secoes-rolo">' +
      SECOES_CLIENTE.filter(s => secaoVisivel(s) && !(s.k === 'linhas' && !modosDe(c).includes('linha') && secao !== 'linhas')).map(s =>
        '<a href="' + hrefSecao(c.id, s.k) + '"' + (s.k === secao ? ' class="on" aria-current="page"' : '') + '>' + esc(s.r) + '</a>').join('') +
      '<i class="cli-ind" aria-hidden="true"></i>' +
    '</div></nav>';
  }
  const IC_VOLTAR = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M15 6l-6 6 6 6"/></svg>';
  const IC_OLHO = '<svg viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d="M2 12s3.6-7 10-7 10 7 10 7-3.6 7-10 7S2 12 2 12z"/><circle cx="12" cy="12" r="3"/></svg>';

  /* liga as ações do cabeçalho onde quer que ele esteja (telas do
     conteudo.js não passam pelo ligar() geral desta tela) */
  function ligarShellCliente(cliente) {
    const raiz = painel().querySelector('.cli-tela') || painel(); if (!raiz.querySelector('.cli-shell')) return;
    raiz.querySelectorAll('[data-nova-gravacao]').forEach(b => b.onclick = ev => { ev.stopPropagation(); modalNovaGravacao(b.dataset.novaGravacao); });
    raiz.querySelectorAll('[data-editar-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); modalEditarCliente(b.dataset.editarCli); });
    raiz.querySelectorAll('[data-novo-projeto]').forEach(b => b.onclick = ev => { ev.stopPropagation(); B7.Projetos.novo(cliente); });
    raiz.querySelectorAll('[data-excluir-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); excluirCliente(b.dataset.excluirCli); });
    raiz.querySelectorAll('[data-desativar-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); if (B7.UI.fecharMenus) B7.UI.fecharMenus(); desativarCliente(b.dataset.desativarCli); });
    raiz.querySelectorAll('[data-reativar-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); if (B7.UI.fecharMenus) B7.UI.fecharMenus(); reativarCliente(b.dataset.reativarCli); });
    raiz.querySelectorAll('[data-ir]').forEach(b => b.onclick = () => { location.hash = b.dataset.ir; });
    raiz.querySelectorAll('[data-resumo-mes]').forEach(b => b.onclick = () => {
      if (B7.UI.fecharMenus) B7.UI.fecharMenus();
      B7.ResumoMes.abrir(cliente);
    });
    B7.UI.ligarMenus(raiz);
    /* no celular as seções rolam de lado: a ativa fica à vista */
    /* rola SÓ a faixa das abas (scrollIntoView também rolava a página por
       causa do scroll-padding do painel e escondia o cabeçalho no celular) */
    const on = raiz.querySelector('.cli-secoes a.on'), rolo = raiz.querySelector('.cli-secoes-rolo');
    if (on && rolo && rolo.scrollWidth > rolo.clientWidth) {
      rolo.scrollLeft = Math.max(0, on.offsetLeft - (rolo.clientWidth - on.offsetWidth) / 2);
    }
    posicionarIndicador(raiz, cliente.id);
  }
  /* O sublinhado da seção ativa desliza da aba anterior para a nova: a tela
     é redesenhada a cada seção, então ele nasce onde estava (mesmo cliente)
     e anda até o lugar novo. Cliente diferente: nasce já no lugar. */
  let indAnterior = null;
  function posicionarIndicador(raiz, clienteId) {
    const nav = raiz.querySelector('.cli-secoes'), ind = raiz.querySelector('.cli-ind'), on = raiz.querySelector('.cli-secoes a.on');
    if (!nav || !ind || !on) return;
    const x = on.offsetLeft + 10, w = Math.max(0, on.offsetWidth - 20);
    nav.classList.add('com-ind');
    const pos = (px, pw) => { ind.style.transform = 'translate3d(' + px + 'px,0,0)'; ind.style.width = pw + 'px'; };
    if (indAnterior && indAnterior.cli === clienteId && !window.matchMedia('(prefers-reduced-motion: reduce)').matches) {
      ind.style.transition = 'none'; pos(indAnterior.x, indAnterior.w);
      ind.offsetWidth;                       /* fixa o ponto de partida */
      ind.style.transition = '';
      requestAnimationFrame(() => pos(x, w));
    } else pos(x, w);
    indAnterior = { cli: clienteId, x, w };
  }

  /* =================================================================
     TROCA DE SEÇÃO SEM RECARREGAR A TELA (03/10, pacote zz)
     Antes, cada aba apagava o painel inteiro (cabeçalho e abas incluídos),
     mostrava um esqueleto de página e redesenhava tudo — no celular
     parecia que o app recarregava a cada toque. Agora:
     • cabeçalho e abas ficam; a aba nova acende e o sublinhado anda já
       no toque, antes da busca terminar;
     • só o corpo troca, deslizando no sentido da aba (direita/esquerda);
     • esqueleto só no corpo e só se a busca passar de ~160ms;
     • seção já visitada (mesmo cliente, últimos 5 min) reaparece na hora
       como estava, e a versão fresca substitui sem piscar quando chega;
     • toque rápido em várias abas: só a última pinta (número de ordem).
     Vale para as seções daqui e para as do js/conteudo.js (Editorial,
     Ideias, Inteligência). Só apresentação — mesmas buscas, mesmos dados.
     ================================================================= */
  let trocaSeq = 0;
  const memoriaSecao = new Map();           /* 'id|secao' → { html, t } */
  const MEMORIA_MS = 5 * 60 * 1000;
  const ordemSecao = k => SECOES_CLIENTE.findIndex(s => s.k === k);
  const reduzMov = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches;
  function telaViva(id) {
    const t = painel().querySelector(':scope > .cli-tela');
    return t && t.dataset.cli === String(id) && t.querySelector(':scope > .cli-corpo') ? t : null;
  }
  function guardarSecao(tela) {
    const corpo = tela && tela.querySelector(':scope > .cli-corpo');
    if (!corpo || corpo.classList.contains('cli-esq') || corpo.classList.contains('cli-previa')) return;
    memoriaSecao.set(tela.dataset.cli + '|' + tela.dataset.sec, { html: corpo.innerHTML, t: Date.now() });
    if (memoriaSecao.size > 24) memoriaSecao.delete(memoriaSecao.keys().next().value);
  }
  function marcarAba(tela, id, secao) {
    tela.querySelectorAll('.cli-secoes a').forEach(a => {
      const on = a.getAttribute('href') === hrefSecao(id, secao);
      a.classList.toggle('on', on);
      if (on) a.setAttribute('aria-current', 'page'); else a.removeAttribute('aria-current');
    });
    const on = tela.querySelector('.cli-secoes a.on'), rolo = tela.querySelector('.cli-secoes-rolo');
    if (on && rolo && rolo.scrollWidth > rolo.clientWidth) {
      const alvo = Math.max(0, on.offsetLeft - (rolo.clientWidth - on.offsetWidth) / 2);
      if (rolo.scrollTo) rolo.scrollTo({ left: alvo, behavior: reduzMov() ? 'auto' : 'smooth' }); else rolo.scrollLeft = alvo;
    }
    posicionarIndicador(tela, id);
  }
  /* se a pessoa tinha rolado para baixo, sobe até as abas (o conteúdo
     novo começa logo abaixo delas, não no meio da página) */
  function subirAteAbas(tela) {
    const nav = tela.querySelector('.cli-secoes'), cab = tela.querySelector('.cli-shell'), p = painel();
    if (!nav || !cab) return;
    /* posição natural das abas = fim do cabeçalho + margem (a posição da
       própria aba mente: ela está grudada) */
    const recuo = parseFloat(getComputedStyle(p).paddingTop) || 0;
    const naturalAbas = cab.getBoundingClientRect().bottom - p.getBoundingClientRect().top + p.scrollTop +
      (parseFloat(getComputedStyle(nav).marginTop) || 0);
    const alvo = Math.round(naturalAbas - recuo);
    if (p.scrollTop > alvo + 4) p.scrollTo({ top: Math.max(0, alvo), behavior: reduzMov() ? 'auto' : 'smooth' });
  }
  function prepararSecaoCliente(id, secao, tipoEsq, opEsq) {
    const seq = ++trocaSeq;
    const tela = telaViva(id);
    if (!tela) { esqueleto(tipoEsq, opEsq); return seq; }
    /* zzz308: atualização do tempo real — a seção atual fica na tela até a
       nova chegar (sem esqueleto e sem a troca animada) */
    if (B7.recargaSilenciosa && tela.dataset.sec === secao) return seq;
    guardarSecao(tela);
    const de = ordemSecao(tela.dataset.sec), para = ordemSecao(secao);
    tela.style.setProperty('--cli-dir', para >= de ? 1 : -1);
    tela.dataset.sec = secao;
    marcarAba(tela, id, secao);
    subirAteAbas(tela);
    const velho = tela.querySelector(':scope > .cli-corpo');
    clearTimeout(velho._esq);
    /* segura a altura durante a troca: a página não "pula" */
    velho.style.minHeight = velho.offsetHeight + 'px';
    const lembrado = memoriaSecao.get(id + '|' + secao);
    const novo = document.createElement('div');
    if (lembrado && Date.now() - lembrado.t < MEMORIA_MS) {
      novo.className = 'cli-corpo cli-previa cli-chega';
      novo.innerHTML = lembrado.html;
    } else {
      novo.className = 'cli-corpo cli-esq';
      novo.innerHTML = B7.UI.skeleton(tipoEsq === 'detalhe' ? 'lista' : tipoEsq, Object.assign({ titulo: false }, opEsq || {}));
    }
    novo.style.minHeight = velho.style.minHeight;
    velho.classList.add('cli-sai');
    const trocar = () => { if (seq === trocaSeq && velho.isConnected) velho.replaceWith(novo); };
    if (novo.classList.contains('cli-previa') || reduzMov()) trocar();
    else velho._esq = setTimeout(trocar, 160);      /* busca rápida: nem chega a mostrar esqueleto */
    return seq;
  }
  /* pinta a seção: corpo novo se o cabeçalho do mesmo cliente está na
     tela; senão a tela inteira (primeira visita ao cliente). Devolve false
     se a pessoa já foi para outra aba (resposta velha não pinta). */
  function pintarSecaoCliente(cliente, secao, corpoHTML, seq, classeTela) {
    if (seq != null && seq !== trocaSeq) return false;
    const cls = 'conteudo cli-tela' + (classeTela ? ' ' + classeTela : '');
    const tela = telaViva(cliente.id);
    if (tela) {
      tela.className = cls;
      tela.dataset.sec = secao;
      /* o cabeçalho fica — mas se o cliente mudou (nome, logo, "atualizado
         há…") ele é trocado no lugar, sem animar */
      const molde = document.createElement('div');
      molde.innerHTML = shellCliente(cliente, secao);
      const cabNovo = molde.querySelector('.cli-shell'), cabVelho = tela.querySelector(':scope > .cli-shell');
      const limpo = el => el.innerHTML.replace(/ data-ligado="1"/g, '');   /* marca do ligarMenus */
      if (cabNovo && cabVelho && limpo(cabNovo) !== limpo(cabVelho)) cabVelho.replaceWith(cabNovo);
      const atual = tela.querySelector(':scope > .cli-corpo');
      clearTimeout(atual._esq);
      const velhoNaTela = atual.classList.contains('cli-sai');   /* esqueleto nem chegou a entrar */
      const vinhaDaMemoria = atual.classList.contains('cli-previa');
      const novo = document.createElement('div');
      novo.className = 'cli-corpo' + (vinhaDaMemoria || reduzMov() ? '' : ' cli-chega');
      novo.innerHTML = corpoHTML;
      atual.replaceWith(novo);
      if (velhoNaTela) novo.classList.add('cli-chega');
      setTimeout(() => { novo.style.minHeight = ''; }, 400);
      return true;
    }
    painel().innerHTML = '<div class="' + cls + ' entra" data-cli="' + esc(cliente.id) + '" data-sec="' + esc(secao) + '">' +
      shellCliente(cliente, secao) + '<div class="cli-corpo">' + corpoHTML + '</div></div>';
    return true;
  }
  /* depois de editar o cliente, o que estava lembrado pode estar velho */
  function esquecerSecoes(id) {
    [...memoriaSecao.keys()].forEach(k => { if (!id || k.startsWith(id + '|')) memoriaSecao.delete(k); });
  }

  async function abrirCliente(id, aba) {
    marcarNav('#/clientes');
    const def = SECOES_CLIENTE.find(s => s.k === aba);
    abaCliente = def && secaoVisivel(def) && !['linhas', 'ideias', 'inteligencia'].includes(aba) ? aba : 'geral';
    const sec = abaCliente;
    /* seção inexistente ou fora do papel da pessoa: mostra a visão geral
       e corrige o endereço, sem gerar outra navegação */
    if (aba && aba !== 'geral' && sec === 'geral') history.replaceState(null, '', hrefSecao(id, 'geral'));
    const seq = prepararSecaoCliente(id, sec, { geral: 'detalhe', gravacoes: 'cards', arquivados: 'cards' }[sec] || 'lista');
    const vale = B7.Rota.marca();   /* zzz234: sair da rota também invalida (trocaSeq só muda entre seções) */

    /* cada seção carrega só o que mostra: abrir "Vídeos" não busca
       gravações, roteiros, linhas e status */
    let cliente, gravacoes = [], roteiros = [], linhas = [], semanas = [], lista = null;
    const parc = souParceira();   /* 5.25.0: a visão geral da parceira não lê gravações, roteiros, linhas nem status */
    try {
      const [c, g, r] = await Promise.all([
        B7.DB.cliente(id),
        (sec === 'geral' && !parc) || sec === 'gravacoes' ? B7.DB.listarGravacoes(id) : Promise.resolve([]),
        (sec === 'geral' && !parc) || sec === 'roteiros' ? B7.DB.roteirosDoCliente(id, sec === 'roteiros' ? 40 : 5) : Promise.resolve([])
      ]);
      cliente = c; gravacoes = g; roteiros = r;
      if (sec === 'geral' && !parc) {
        /* extras: se falharem, o resto da visão geral continua de pé */
        [linhas, semanas] = await Promise.all([
          B7.DB.listarLinhas(id).catch(() => []),
          B7.DB.listarStatus({ clienteId: id, limite: 6 }).catch(() => [])
        ]);
      }
      if (sec === 'video') lista = await B7.DB.videoDoCliente(id).catch(e => { console.error(e); return null; });
      if (sec === 'design') lista = await B7.DB.listarDesign({ clienteId: id }).catch(e => { console.error(e); return null; });
      gravacoes.sort((a, b) => String(b.updated_at).localeCompare(String(a.updated_at)));
      if (seq !== trocaSeq || !vale()) return;            /* a pessoa já foi para outra aba */
      B7.Rota.titulo(sec === 'geral' ? [cliente.nome] : [cliente.nome, def.r]);
    } catch (e) { if (seq !== trocaSeq || !vale()) return; return erroCliente(e, id); }

    /* métricas do cliente, tiradas dos dados reais dele */
    const conta = st => gravacoes.filter(g => g.status === st).length;
    const emAndamento = conta('Rascunho') + conta('Pronto para gravar');
    const ultima = gravacoes[0];

    if (!pintarSecaoCliente(cliente, sec,
      sec === 'geral' ? visaoGeralCliente(cliente, gravacoes, roteiros, emAndamento, conta, ultima, linhas, semanas)
       : sec === 'gravacoes' ? abaGravacoesCliente(cliente, gravacoes)
       : sec === 'arquivados' ? '<div id="aba-arquivados">' + B7.UI.skeleton('cards', { n: 3, titulo: false }) + '</div>'
       : sec === 'video' ? secaoVideoCliente(cliente, lista)
       : sec === 'design' ? secaoDesignCliente(cliente, lista)
       : sec === 'cadastro' ? '<div id="cli-cadastro">' + B7.UI.skeleton('lista', { n: 4 }) + '</div>'
       : sec === 'projetos' ? '<div id="cli-projetos">' + B7.UI.skeleton('lista', { n: 2 }) + '</div>'
       : abaRoteirosCliente(cliente, roteiros), seq)) return;

    ligar();
    ligarShellCliente(cliente);
    painel().querySelectorAll('[data-abrir-linha]').forEach(b => b.onclick = e => {
      e.stopPropagation();
      location.hash = '#/linha/' + b.dataset.abrirLinha;
    });
    painel().querySelectorAll('[data-abrir-semana]').forEach(b => b.onclick = e => {
      e.stopPropagation();
      location.hash = '#/semana/' + b.dataset.abrirSemana;
    });
    painel().querySelectorAll('[data-nova-semana]').forEach(b => b.onclick = e => {
      e.stopPropagation();
      B7.Semana.modalNovo(b.dataset.novaSemana);
    });
    painel().querySelectorAll('[data-criar-linha]').forEach(b => b.onclick = async e => {
      e.stopPropagation();
      location.hash = '#/cliente/' + b.dataset.criarLinha + '/linhas';
    });
    if (sec === 'geral') {
      const corpo = painel().querySelector('.cli-corpo');
      /* conta só quando a seção entra animada (não ao trocar a lembrança
         pela versão fresca, que já estava na tela) */
      if (corpo && (corpo.classList.contains('cli-chega') || corpo.closest('.entra'))) contarVisaoGeral(corpo);
      painel().querySelectorAll('.vg-tile[tabindex]').forEach(t => t.onkeydown = e => {
        if ((e.key === 'Enter' || e.key === ' ') && e.target === t) { e.preventDefault(); t.click(); }
      });
    }
    if (sec === 'gravacoes') ligarFiltrosGravacoes(gravacoes);
    if (sec === 'arquivados') carregarArquivadosCliente(id);
    if (sec === 'cadastro' && B7.Cadastro) { const el = document.getElementById('cli-cadastro'); if (el) montarCadastro(el, cliente); }
    if (sec === 'video' || sec === 'design') ligarFiltroSecao();
    /* zzz274: projetos avulsos — seção própria e, no cliente avulso, logo no topo da visão geral */
    if (B7.Projetos && !parc && (sec === 'projetos' || (sec === 'geral' && cliente.contrato === 'avulso'))) {
      let el = document.getElementById('cli-projetos');
      const cx = painel().querySelector('.cli-corpo');
      if (!el && cx) { el = document.createElement('div'); el.id = 'cli-projetos'; cx.prepend(el); }
      if (el) B7.Projetos.secaoCliente(el, cliente);
    }
    /* Oportunidades do cliente (fase 7): segmentos + próximas datas */
    if (sec === 'geral' && B7.Oportunidades && !parc) {
      const cx = painel().querySelector('.cli-corpo');
      if (cx) { const el = document.createElement('div'); el.id = 'cli-oportunidades'; cx.appendChild(el); B7.Oportunidades.secaoCliente(el, id); }
    }
  }

  /* Arquivados do cliente: gravações e linhas editoriais que saíram de
     circulação sem serem excluídas. Nada some, só sai da frente. */
  async function carregarArquivadosCliente(clienteId) {
    const caixa = document.getElementById('aba-arquivados');
    if (!caixa) return;
    let gravs = [], lins = [];
    try {
      [gravs, lins] = await Promise.all([
        B7.DB.listarGravacoes(clienteId, { somenteArquivadas: true }),
        B7.DB.listarLinhas(clienteId, { somenteArquivadas: true }).catch(() => [])
      ]);
    } catch (e) { console.error(e); }

    if (!gravs.length && !lins.length) {
      caixa.innerHTML = estadoB7(IC.gravacoes, 'Nada arquivado neste cliente.',
        'O que for arquivado aparece aqui e pode voltar a qualquer momento.');
      return;
    }
    caixa.innerHTML =
      (lins.length ? '<div class="secao"><div class="secao-topo"><h2>Linhas editoriais</h2>' +
        '<span class="conta">' + lins.length + '</span></div><div class="grade">' +
        lins.map(l => '<div class="card-gravacao spot" data-ir="#/linha/' + esc(l.id) + '">' +
          '<div class="meta"><span>' + esc(l.nome || 'Linha editorial') + '</span>' +
          '<span class="p"></span><span>' + l.total_conteudos + ' conteúdos</span></div>' +
          '<div class="rodape"><span class="chip-revisao criacao">Arquivada</span>' +
          '<button class="b fina contorno" data-desarquivar-linha="' + esc(l.id) + '">Desarquivar</button>' +
          '</div></div>').join('') + '</div></div>' : '') +
      (gravs.length ? '<div class="secao" style="margin-top:20px"><div class="secao-topo">' +
        '<h2>Gravações</h2><span class="conta">' + gravs.length + '</span></div>' +
        '<div class="grade">' + gravs.map(cardGravacao).join('') + '</div></div>' : '');

    ligar();
    caixa.querySelectorAll('[data-desarquivar-linha]').forEach(b => b.onclick = async e => {
      e.stopPropagation();
      try {
        await B7.Save.acao(() => B7.DB.arquivarLinha(b.dataset.desarquivarLinha, false), 'Linha desarquivada');
        carregarArquivadosCliente(clienteId);
      } catch (err) {}
    });
  }

  /* Cliente que não abre (apagado, sem acesso, link velho): diz o que
     houve e oferece o caminho de volta — nada de tela branca */
  function erroCliente(e, id) {
    console.error(e);
    B7.Rota.titulo(['Cliente']);
    const sumiu = e && (e.code === 'PGRST116' || /0 rows|no rows|multiple \(or no\)/i.test(String(e.message || '')));
    painel().innerHTML = '<div class="conteudo entra">' + estadoB7(IC.clientes,
      sumiu ? 'Cliente não encontrado.' : 'Não foi possível abrir este cliente.',
      sumiu ? 'Ele pode ter sido excluído, ou você não tem acesso a ele.' : 'Verifique a conexão e tente de novo.',
      (sumiu ? '' : '<button class="b pri" onclick="B7.Rota.recarregar()">Tentar novamente</button>') +
      (podeIrRota('clientes') ? '<button class="b contorno" onclick="location.hash=\'#/clientes\'">Ver clientes</button>'
        : '<button class="b contorno" onclick="location.hash=\'#/\'">Ir para o início</button>')) +
      '</div>';
  }

  /* ---------- seções Vídeos e Design: lentes sobre os módulos globais.
     Mesmos registros, mesma tela de detalhe; aqui só o recorte do cliente. */
  const IC_SETA = '<svg class="cs-seta" viewBox="0 0 24 24" width="16" height="16" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>';
  const dataCurta = d => d ? new Date(String(d).slice(0, 10) + 'T12:00:00').toLocaleDateString('pt-BR', { day: '2-digit', month: 'short' }).replace('.', '') : '';
  /* abre no grupo que tem algo: nada em andamento e tudo entregue → Entregues */
  const grupoInicial = (abertos, fechados) => !abertos && fechados ? 'fechados' : 'abertos';
  function filtroSecao(abertos, fechados, rotAbertos, rotFechados) {
    const ini = grupoInicial(abertos, fechados);
    const bt = (k, rot, n) => '<button' + (ini === k ? ' class="on"' : '') + ' data-cs-f="' + k + '" role="tab" aria-selected="' + (ini === k) + '">' + esc(rot) + ' <span>' + n + '</span></button>';
    return '<div class="filtro cs-filtro" role="tablist">' + bt('abertos', rotAbertos, abertos) + bt('fechados', rotFechados, fechados) + '</div>';
  }
  function ligarFiltroSecao() {
    const f = painel().querySelector('.cs-filtro'); if (!f) return;
    f.querySelectorAll('button').forEach(b => b.onclick = () => {
      f.querySelectorAll('button').forEach(x => { x.classList.toggle('on', x === b); x.setAttribute('aria-selected', x === b ? 'true' : 'false'); });
      painel().querySelectorAll('[data-cs-grupo]').forEach(g => { g.hidden = g.dataset.csGrupo !== b.dataset.csF; });
    });
  }
  function listaSecao(itens, linha, vazio) {
    return itens.length ? '<div class="cs-lista">' + itens.map(linha).join('') + '</div>'
      : '<div class="cs-vazio">' + esc(vazio) + '</div>';
  }
  function erroSecao(titulo) {
    return estadoB7(IC.andamento, 'Não foi possível carregar ' + titulo + '.', 'Verifique a conexão e tente de novo.',
      '<button class="b pri" onclick="B7.Rota.recarregar()">Tentar novamente</button>');
  }

  function secaoVideoCliente(c, lista) {
    if (!lista) return erroSecao('os vídeos');
    if (!lista.length) return estadoB7(IC.play, 'Nenhum vídeo deste cliente ainda.',
      'As demandas de edição aparecem aqui assim que forem criadas na Produção de Vídeo.',
      podeIrRota('video') ? '<button class="b contorno" onclick="location.hash=\'#/video\'">Abrir Produção de Vídeo</button>' : '');
    const fechado = d => d.editing_status === 'entregue' || d.editing_status === 'descartado';
    const abertos = lista.filter(d => !fechado(d))
      .sort((a, b) => String(a.prazo || '9999').localeCompare(String(b.prazo || '9999')));
    const fechados = lista.filter(fechado);
    const atrasa = d => B7.Video && B7.Video.ehAtrasada ? B7.Video.ehAtrasada(d) : false;
    const rot = s => B7.Video && B7.Video.rotuloSituacao ? B7.Video.rotuloSituacao(s) : s;
    const linha = d => {
      const atrasada = !fechado(d) && atrasa(d);
      const quando = fechado(d) ? (d.entregue_em ? 'entregue ' + B7.UI.quando(d.entregue_em) : 'atualizado ' + B7.UI.quando(d.updated_at))
        : d.prazo ? 'prazo ' + dataCurta(d.prazo) : 'sem prazo';
      return '<a class="cs-item" href="#/video/' + esc(d.id) + '?de=cliente">' +
        '<div class="cs-tx"><b>' + esc(d.titulo || 'Sem título') + '</b>' +
          '<small>' + (d.codigo ? esc(d.codigo) + ' · ' : '') + (d.videomaker_nome ? esc(d.videomaker_nome) + ' · ' : 'sem videomaker · ') +
          '<span class="' + (atrasada ? 'cs-atraso' : '') + '">' + esc(atrasada ? 'atrasado · ' + quando : quando) + '</span></small></div>' +
        '<span class="vd-status vd-status-' + esc(d.editing_status) + '">' + esc(rot(d.editing_status)) + '</span>' + IC_SETA +
      '</a>';
    };
    return '<div class="cs-topo">' + filtroSecao(abertos.length, fechados.length, 'Em produção', 'Entregues') +
        (podeIrRota('video') ? '<a class="b fina contorno" href="#/video">Produção de Vídeo</a>' : '') + '</div>' +
      '<div data-cs-grupo="abertos"' + (grupoInicial(abertos.length, fechados.length) === 'abertos' ? '' : ' hidden') + '>' + listaSecao(abertos, linha, 'Nada em produção agora para este cliente.') + '</div>' +
      '<div data-cs-grupo="fechados"' + (grupoInicial(abertos.length, fechados.length) === 'fechados' ? '' : ' hidden') + '>' + listaSecao(fechados, linha, 'Nenhum vídeo entregue ainda.') + '</div>';
  }

  function secaoDesignCliente(c, lista) {
    if (!lista) return erroSecao('as peças de design');
    if (!lista.length) return estadoB7(IC.roteiros, 'Nenhuma peça de design deste cliente ainda.',
      'As peças aparecem aqui quando a linha editorial for enviada para o design.',
      '<button class="b contorno" onclick="location.hash=\'#/cliente/' + esc(c.id) + '/linhas\'">Ver Editorial</button>');
    const D = B7.Design || {};
    const fechado = d => d.status === 'finalizado';
    const abertos = lista.filter(d => !fechado(d))
      .sort((a, b) => String(a.prazo || '9999').localeCompare(String(b.prazo || '9999')));
    const fechados = lista.filter(fechado);
    const hoje = B7.UI.hojeISO();
    const linha = d => {
      const atrasada = !fechado(d) && d.prazo && String(d.prazo).slice(0, 10) < hoje;
      const tipo = D.rotuloTipo ? D.rotuloTipo(d.tipo) : 'Peça';
      const quando = fechado(d) ? 'atualizada ' + B7.UI.quando(d.updated_at) : d.prazo ? 'prazo ' + dataCurta(d.prazo) : 'sem prazo';
      return '<a class="cs-item" href="#/design/' + esc(d.id) + '?de=cliente">' +
        '<div class="cs-tx"><b>' + esc(d.titulo || d.conteudo_titulo || 'Sem título') + '</b>' +
          '<small>' + esc(tipo) + (d.linha_nome ? ' · ' + esc(d.linha_nome) : '') + ' · ' +
          '<span class="' + (atrasada ? 'cs-atraso' : '') + '">' + esc(atrasada ? 'atrasada · ' + quando : quando) + '</span></small></div>' +
        '<span class="cs-chip cs-ds-' + esc(d.status) + '">' + esc(D.rotuloStatus ? D.rotuloStatus(d.status) : d.status) + '</span>' + IC_SETA +
      '</a>';
    };
    return '<div class="cs-topo">' + filtroSecao(abertos.length, fechados.length, 'Em andamento', 'Finalizadas') +
        (podeIrRota('design') ? '<a class="b fina contorno" href="#/design">Design</a>' : '') + '</div>' +
      '<div data-cs-grupo="abertos"' + (grupoInicial(abertos.length, fechados.length) === 'abertos' ? '' : ' hidden') + '>' + listaSecao(abertos, linha, 'Nenhuma peça em andamento para este cliente.') + '</div>' +
      '<div data-cs-grupo="fechados"' + (grupoInicial(abertos.length, fechados.length) === 'fechados' ? '' : ' hidden') + '>' + listaSecao(fechados, linha, 'Nenhuma peça finalizada ainda.') + '</div>';
  }

  /* Bloco da linha editorial atual + histórico dos meses anteriores.
     Só aparece quando existe pelo menos uma linha: sem linha, sem ruído. */
  /* =================================================================
     VISÃO GERAL DO CLIENTE — redesenho (pacote zzd, 03/10)
     Pedido do Kevin (vídeo no celular): melhorar a UI/UX e as animações.
     Antes: 4 caixas grandes de número, dois blocos com botão gradiente
     de largura toda (Linha editorial / Status semanal), capa gigante da
     última gravação e "Ações rápidas" repetindo o menu do cabeçalho.
     Agora, de cima para baixo:
     • faixa de números (um cartão, quatro colunas, contando ao entrar);
     • atalhos em pílulas que rolam de lado (o que antes era a lista de
       "Ações rápidas" — mesmas ações, mesmos data-* e handlers);
     • Linha editorial e Status semanal como cartões tocáveis, com anel de
       progresso desenhando-se; meses/semanas anteriores em pílulas;
     • última gravação compacta (selo, nome, meta, situação, ▶) com o
       mesmo menu ⋯ de antes;
     • roteiros numa lista única com divisórias; atividade como linha do
       tempo. Nenhuma ação a menos, nenhum dado a mais.
     ================================================================= */
  const IC_CAL = '<svg viewBox="0 0 24 24" ' + traco + '><rect x="3.5" y="4.5" width="17" height="16" rx="3.6"/><path d="M3.5 9.5h17M8 2.8v3M16 2.8v3"/></svg>';
  const IC_SEMANA = '<svg viewBox="0 0 24 24" ' + traco + '><path d="M4 19V9M9.3 19V5M14.6 19v-7M20 19v-4"/></svg>';
  const IC_DUP = '<svg viewBox="0 0 24 24" ' + traco + '><rect x="8" y="8" width="12.5" height="12.5" rx="2.5"/><path d="M16 8V5.5A1.5 1.5 0 0 0 14.5 4h-9A1.5 1.5 0 0 0 4 5.5v9A1.5 1.5 0 0 0 5.5 16H8"/></svg>';
  const IC_SETA_VG = '<svg class="vg-seta" viewBox="0 0 24 24" ' + traco + '><path d="M9 6l6 6-6 6"/></svg>';
  const nomeLinha = l => l.nome || (B7.UI.MESES[l.mes - 1] + ' ' + l.ano);
  /* anel de progresso (0–100), desenha-se ao entrar (CSS) */
  const anel = (p, rot) => '<span class="vg-anel" style="--p:' + Math.max(0, Math.min(100, p)) + '" role="img" aria-label="' + esc(rot) + '">' +
    '<svg viewBox="0 0 36 36" aria-hidden="true"><circle class="vg-anel-f" cx="18" cy="18" r="15.5"/>' +
    '<circle class="vg-anel-v" cx="18" cy="18" r="15.5" pathLength="100"/></svg><b>' + Math.round(p) + '%</b></span>';

  function blocoLinhaEditorial(c, linhas) {
    /* Sem linha nenhuma, o cartão não some: vira o convite para criar. É o
       caminho direto para o planejamento, sem passar por gravações. */
    if (!linhas.length) {
      return '<div class="vg-tile vg-tile-vazio" data-criar-linha="' + esc(c.id) + '" role="button" tabindex="0">' +
        '<span class="vg-tile-ic vg-tom-rosa">' + IC_CAL + '</span>' +
        '<span class="vg-tile-tx"><small>Linha editorial</small><b>Nenhum planejamento ainda</b>' +
        '<em>organize o que este cliente vai publicar no mês</em></span>' +
        '<span class="vg-pilula">+ Criar</span></div>';
    }
    const atual = linhas[0], anteriores = linhas.slice(1, 4);
    const progresso = atual.total_conteudos ? (atual.total_estruturados / atual.total_conteudos) * 100 : 0;
    return '<div class="vg-tile" data-abrir-linha="' + esc(atual.id) + '" role="link" tabindex="0">' +
        '<span class="vg-tile-ic vg-tom-rosa">' + IC_CAL + '</span>' +
        '<span class="vg-tile-tx"><small>Linha editorial atual</small><b>' + esc(nomeLinha(atual)) + '</b>' +
        '<em>' + atual.total_estruturados + ' de ' + atual.total_conteudos + ' conteúdo' + (atual.total_conteudos === 1 ? '' : 's') +
        ' estruturado' + (atual.total_estruturados === 1 ? '' : 's') + '</em></span>' +
        anel(progresso, Math.round(progresso) + '% estruturado') +
      '</div>' +
      (anteriores.length ? '<div class="vg-anteriores"><small>Anteriores</small>' +
        anteriores.map(l => '<button type="button" data-abrir-linha="' + esc(l.id) + '">' + esc(nomeLinha(l)) +
          '<span>' + l.total_conteudos + '</span></button>').join('') + '</div>' : '');
  }

  /* Status semanal: a semana mais recente e o caminho para criar outra.
     Sem virar um segundo dashboard dentro do client home. */
  function blocoStatusSemanal(c, semanas) {
    semanas = semanas || [];
    if (!semanas.length) {
      return '<div class="vg-tile vg-tile-vazio" data-nova-semana="' + esc(c.id) + '" role="button" tabindex="0">' +
        '<span class="vg-tile-ic vg-tom-violeta">' + IC_SEMANA + '</span>' +
        '<span class="vg-tile-tx"><small>Status semanal</small><b>Nenhuma semana registrada</b>' +
        '<em>o acompanhamento de sete dias que vai para o cliente</em></span>' +
        '<span class="vg-pilula">+ Novo</span></div>';
    }
    const atual = semanas[0], anteriores = semanas.slice(1, 4);
    return '<div class="vg-tile" data-abrir-semana="' + esc(atual.id) + '" role="link" tabindex="0">' +
        '<span class="vg-tile-ic vg-tom-violeta">' + IC_SEMANA + '</span>' +
        '<span class="vg-tile-tx"><small>Status semanal</small><b>' +
          esc(B7.DocSemana.periodoTexto(atual.semana_inicio, atual.semana_fim)) + '</b>' +
        '<em>' + atual.total_itens + ' demanda' + (atual.total_itens === 1 ? '' : 's') +
          (atual.total_atencao ? ' · <i class="vg-atencao">' + atual.total_atencao + ' aguardando</i>' : '') +
          ' · ' + esc(atual.situacao || 'Rascunho') + '</em></span>' +
        '<button type="button" class="vg-pilula" data-nova-semana="' + esc(c.id) + '">+ Nova</button>' +
      '</div>' +
      (anteriores.length ? '<div class="vg-anteriores"><small>Anteriores</small>' +
        anteriores.map(w => '<button type="button" data-abrir-semana="' + esc(w.id) + '">' +
          esc(B7.DocSemana.periodoTexto(w.semana_inicio, w.semana_fim)) +
          '<span>' + w.total_itens + '</span></button>').join('') + '</div>' : '');
  }

  /* última gravação compacta: o mesmo destino e o mesmo menu ⋯ do card grande */
  function ultimaCompacta(g) {
    const selo = g.cliente_logo_url ? '<img src="' + esc(g.cliente_logo_url) + '" alt="">' : esc(B7.UI.iniciais(g.cliente_nome));
    return '<div class="vg-ultima" data-gravacao="' + esc(g.id) + '" tabindex="0" role="link">' +
      '<span class="vg-ultima-capa"><i class="vg-ultima-malha"></i><span class="vg-ultima-selo">' + selo + '</span></span>' +
      '<span class="vg-ultima-tx"><small>Última gravação</small><b>' + esc(g.nome) + '</b>' +
        '<span class="vg-ultima-meta">' + metaGravacao(g) + '</span>' +
        '<span class="vg-ultima-chip">' + chipGravacao(g) + '</span></span>' +
      '<span class="vg-play" aria-hidden="true">' + IC.play + '</span>' +
      '<div class="menu"><button class="ico" aria-label="Mais ações da gravação" onclick="event.stopPropagation()">⋯</button>' +
        '<div class="lista"><button data-dup="' + esc(g.id) + '">Duplicar gravação</button>' +
        '<button data-imprimir="' + esc(g.id) + '">Imprimir</button>' +
        '<button data-fixar-grav="' + esc(g.id) + '" data-fixado="' + (g.is_pinned ? '1' : '0') + '">' + (g.is_pinned ? 'Desafixar' : 'Fixar') + '</button>' +
        '<button data-arquivar="' + esc(g.id) + '" data-arq="' + (g.archived_at ? '1' : '0') + '">' + (g.archived_at ? 'Desarquivar' : 'Arquivar') + '</button><hr>' +
        '<button class="perigo" data-excluir="' + esc(g.id) + '" data-nome="' + esc(g.nome) + '">Excluir gravação</button>' +
      '</div></div></div>';
  }

  function visaoGeralCliente(c, gravacoes, roteiros, emAndamento, conta, ultima, linhas, semanas) {
    /* Espectro (quadro "Cliente · visão geral"): cada número é um cartão com rótulo, valor e uma linha de apoio
       (tirada dos mesmos dados desta função) */
    const numero = (n, rot, tom, apoio) => '<div class="vg-num vg-tom-' + tom + '"><b data-vg-conta="' + (+n || 0) + '">' + (+n || 0) + '</b><span>' + rot + '</span>' +
      (apoio ? '<small>' + apoio + '</small>' : '') + '</div>';
    const nProntas = conta('Pronto para gravar'), nRasc = conta('Rascunho');
    const numeros = '<div class="vg-numeros">' +
      numero(gravacoes.length, 'gravações', 'rosa', nProntas + (nProntas === 1 ? ' pronta' : ' prontas') + ' para gravar') +
      numero(c.total_roteiros, 'roteiros', 'violeta', roteiros.length ? 'último editado ' + esc(B7.UI.quando(roteiros[0].updated_at)) : 'nenhum ainda') +
      numero(emAndamento, 'em andamento', 'ambar', nRasc + ' em rascunho') +
      numero(conta('Gravado'), 'gravadas', 'verde', 'de ' + gravacoes.length + (gravacoes.length === 1 ? ' gravação' : ' gravações')) + '</div>';
    /* atalhos: o que era "Ações rápidas" (mesmas ações e handlers) */
    const atalho = (attrs, ic, rot, pri) => '<button type="button" class="vg-atalho' + (pri ? ' pri' : '') + '" ' + attrs + '>' + ic + '<span>' + rot + '</span></button>';
    const blocoObs = c.observacoes ? '<div class="bloco"><h3>Observações</h3>' +
      '<p style="font-size:13px;line-height:1.6;color:var(--ink-2)">' + esc(c.observacoes) + '</p></div>' : '';
    /* 5.25.0: agência parceira — só os blocos do módulo Clientes */
    if (souParceira()) return '<div class="vg-atalhos" role="toolbar" aria-label="Atalhos do cliente">' +
      atalho('data-editar-cli="' + esc(c.id) + '"', IC.pessoa, 'Editar cliente', true) + '</div>' + blocoObs;
    const atalhos = '<div class="vg-atalhos" role="toolbar" aria-label="Atalhos do cliente">' +
      atalho('data-nova-gravacao="' + esc(c.id) + '"', IC.mais, 'Nova gravação', true) +
      (ultima ? atalho('data-gravacao="' + esc(ultima.id) + '"', IC.play, 'Continuar ' + esc(ultima.nome)) +
        atalho('data-imprimir="' + esc(ultima.id) + '"', IC.imprimir, 'Imprimir') +
        atalho('data-dup="' + esc(ultima.id) + '"', IC_DUP, 'Duplicar') : '') +
      atalho('data-editar-cli="' + esc(c.id) + '"', IC.pessoa, 'Editar cliente') + '</div>';
    /* zzz164: cliente sem linha editorial não vê o bloco dela; "só roteiros" também não vê o status semanal */
    const md = modosDe(c), blocos = [];
    if (md.includes('linha')) blocos.push(blocoLinhaEditorial(c, linhas || []));
    if (md.includes('linha') || md.includes('semana')) blocos.push(blocoStatusSemanal(c, semanas));
    const planos = blocos.length ? '<div class="vg-planos">' + blocos.map(b => '<div class="vg-plano">' + b + '</div>').join('') + '</div>' : '';
    const topo = numeros + atalhos + planos;

    if (!gravacoes.length) {
      return topo + '<div class="cartao vazio vg-vazio" style="position:relative;overflow:hidden">' +
        '<div class="b7-marca fraca" style="right:24px;bottom:-10px;width:110px;height:110px"></div>' +
        '<div class="ilu">' + IC.gravacoes + '</div>' +
        '<b>Nenhuma gravação ainda</b><p>Crie a primeira gravação deste cliente para começar.</p>' +
        '<button class="b pri" data-nova-gravacao="' + esc(c.id) + '">' + IC.mais + 'Nova gravação</button></div>';
    }

    /* atividade recente: derivada de updated_at, sem inventar histórico */
    const atividade = gravacoes.slice(0, 5).map(g =>
      '<div class="item" data-gravacao="' + esc(g.id) + '"><div class="pt"></div>' +
      '<div class="tx"><b>' + esc(g.nome) + '</b><small>' +
      (g.status === 'Gravado' ? 'marcada como gravada' : 'atualizada') + ' ' + B7.UI.quando(g.updated_at) +
      ' · ' + g.total_roteiros + ' roteiro' + (g.total_roteiros === 1 ? '' : 's') + '</small></div></div>').join('');

    const listaRoteiros = roteiros.length ? '<div class="vg-lista">' + roteiros.map(r =>
      '<div class="roteiro-linha" data-gravacao="' + esc(r.recording_session_id || (r.client_id ? 'banco-' + r.client_id : 'banco-geral')) +
        '" data-roteiro="' + esc(r.id) + '">' +
        '<div class="n">' + String((r.position || 0) + 1).padStart(2, '0') + '</div>' +
        '<div class="tx"><b>' + esc(r.titulo || 'Sem título') + '</b><small>' +
        (r.gravacao ? esc(r.gravacao.nome) + ' · ' : '') + 'editado ' + B7.UI.quando(r.updated_at) + '</small></div>' +
        (r.gravacao ? B7.UI.chipStatus(r.gravacao.status) : '') + IC_SETA_VG + '</div>').join('') + '</div>'
      : '<div class="vazio" style="padding:26px"><b>Nenhum roteiro ainda</b></div>';
    const cab = (titulo, n, aba, rot) => '<div class="vg-sec-cab"><h2>' + titulo + '</h2>' + (n ? '<span class="conta">' + n + '</span>' : '') +
      (aba ? '<button type="button" class="vg-ver" data-aba-cli="' + aba + '">' + rot + IC_SETA_VG + '</button>' : '') + '</div>';

    return topo +
      '<div class="colunas vg-colunas"><div>' +
        ultimaCompacta(ultima) +
        '<div class="secao vg-sec">' + cab('Roteiros recentes', 0, 'roteiros', 'Ver todos') + listaRoteiros + '</div>' +
        (gravacoes.length > 1 ? '<div class="secao vg-sec vg-outras">' + cab('Outras gravações', gravacoes.length - 1, 'gravacoes', 'Ver todas') +
          '<div class="grade">' + gravacoes.slice(1, 4).map(cardGravacao).join('') + '</div></div>' : '') +
      '</div><div class="apoio">' +
        '<div class="bloco vg-atividade"><h3>Atividade recente</h3><div class="atividade">' + atividade + '</div></div>' +
        blocoObs +
      '</div></div>';
  }
  /* números contam de 0 ao valor quando a visão geral entra */
  function contarVisaoGeral(raiz) {
    if (!raiz || window.matchMedia('(prefers-reduced-motion: reduce)').matches) return;
    raiz.querySelectorAll('[data-vg-conta]').forEach((el, i) => {
      const fim = +el.dataset.vgConta; if (!(fim > 1)) return;
      const t0 = performance.now() + i * 70, DUR = 800;
      el.textContent = '0';
      const passo = agora => {
        const p = Math.max(0, Math.min(1, (agora - t0) / DUR)), e = 1 - Math.pow(1 - p, 3);
        el.textContent = String(Math.round(fim * e));
        if (p < 1 && el.isConnected) requestAnimationFrame(passo); else el.textContent = String(fim);
      };
      requestAnimationFrame(passo);
    });
  }

  function abaGravacoesCliente(c, gravacoes) {
    return '<div class="barra-filtros">' +
        '<div class="filtro" id="filtro-cli-grav">' +
          ['Todas', 'Em andamento', 'Prontas', 'Gravadas'].map((f, i) =>
            '<button data-f="' + esc(f) + '"' + (i === 0 ? ' class="on"' : '') + '>' + esc(f) + '</button>').join('') +
        '</div>' +
        '<input class="campo" id="busca-grav" placeholder="Buscar gravações…">' +
        '<div class="espaco" style="flex:1"></div>' +
        '<a class="b contorno" href="#/gravacao/banco-' + esc(c.id) + '/roteiros" title="Roteiros escritos antes de ter gravação marcada">📥 Banco de roteiros</a>' +
        '<button class="b pri" data-nova-gravacao="' + esc(c.id) + '">' + IC.mais + 'Nova gravação</button>' +
      '</div>' +
      (gravacoes.length
        ? '<div class="grade" id="lista-grav-cli">' + gravacoes.map(cardGravacao).join('') + '</div>'
        : '<div class="cartao vazio"><div class="ilu">' + IC.gravacoes + '</div><b>Nenhuma gravação ainda</b>' +
          '<p>Crie a primeira gravação deste cliente para começar.</p>' +
          '<button class="b pri" data-nova-gravacao="' + esc(c.id) + '">' + IC.mais + 'Nova gravação</button></div>');
  }

  function ligarFiltrosGravacoes(gravacoes) {
    const mapa = { 'Todas': null, 'Em andamento': 'Rascunho', 'Prontas': 'Pronto para gravar', 'Gravadas': 'Gravado' };
    let filtro = 'Todas', termo = '';
    const aplicar = () => {
      let lista = gravacoes.slice();
      if (mapa[filtro]) lista = lista.filter(g => g.status === mapa[filtro]);
      if (termo) lista = lista.filter(g => g.nome.toLowerCase().includes(termo));
      const cx = document.getElementById('lista-grav-cli');
      if (!cx) return;
      cx.innerHTML = lista.length ? lista.map(cardGravacao).join('')
        : '<div class="vazio" style="grid-column:1/-1"><b>Nada por aqui</b><p>Tente outro filtro ou outra busca.</p></div>';
      ligar();
    };
    const f = document.getElementById('filtro-cli-grav');
    if (f) f.querySelectorAll('button').forEach(b => b.onclick = () => {
      f.querySelectorAll('button').forEach(x => x.classList.remove('on'));
      b.classList.add('on'); filtro = b.dataset.f; aplicar();
    });
    const busca = document.getElementById('busca-grav');
    if (busca) busca.oninput = () => { termo = busca.value.trim().toLowerCase(); aplicar(); };
  }

  function abaRoteirosCliente(c, roteiros) {
    if (!roteiros.length) {
      return '<div class="cartao vazio"><div class="ilu">' + IC.roteiros + '</div>' +
        '<b>Nenhum roteiro ainda</b><p>Crie uma gravação e comece a escrever.</p>' +
        '<button class="b pri" data-nova-gravacao="' + esc(c.id) + '">' + IC.mais + 'Nova gravação</button></div>';
    }
    /* mesma lista única da visão geral (zzd) */
    return '<div class="vg-lista">' + roteiros.map(r =>
      '<div class="roteiro-linha" data-gravacao="' + esc(r.recording_session_id || (r.client_id ? 'banco-' + r.client_id : 'banco-geral')) +
        '" data-roteiro="' + esc(r.id) + '">' +
        '<div class="n">' + String((r.position || 0) + 1).padStart(2, '0') + '</div>' +
        '<div class="tx"><b>' + esc(r.titulo || 'Sem título') + '</b><small>' +
        (r.gravacao ? esc(r.gravacao.nome) + ' · ' : '') + 'editado ' + B7.UI.quando(r.updated_at) + '</small></div>' +
        (r.gravacao ? B7.UI.chipStatus(r.gravacao.status) : '') + IC_SETA_VG + '</div>').join('') + '</div>';
  }


  /* =================================================== CONFIGURAÇÕES */
  /* Uma pergunta só decide o que aparece: a regra vive em B7.Perm. */
  const pode = secao => !B7.Perm || B7.Perm.podeConfig(secao);

  /* Redesenho (03/10, pacote zza): lista agrupada no jeito dos Ajustes do
     celular — perfil no topo, grupos com ícone colorido, chave liga/
     desliga para o que é sim/não, seletor com pílula que desliza, linhas
     com seta para o que abre outra coisa e "Sair" em vermelho no fim.
     Mesmas preferências, mesmas permissões (pode()), mesmas ações.
     No celular some o que só existe no computador (barra lateral e
     atalhos de teclado). */
  const ICF = {
    tema: '<path d="M20 14.5A8 8 0 0 1 9.5 4a8 8 0 1 0 10.5 10.5z"/>',
    sol: '<circle cx="12" cy="12" r="4"/><path d="M12 2.5v2M12 19.5v2M4.6 4.6l1.4 1.4M18 18l1.4 1.4M2.5 12h2M19.5 12h2M4.6 19.4L6 18M18 6l1.4-1.4"/>',
    tela: '<rect x="3" y="4.5" width="18" height="12.5" rx="3"/><path d="M9 20.2h6M12 17v3.2"/>',
    densidade: '<rect x="3.5" y="4" width="17" height="6.5" rx="1.8"/><rect x="3.5" y="13.5" width="17" height="6.5" rx="1.8"/>',
    raio: '<path d="M13 2.5L5 13.5h6l-1 8 8-11h-6z"/>',
    animacao: '<path d="M11 3.5l1.7 4.5 4.6 1.7-4.6 1.7L11 16l-1.7-4.6L4.7 9.7l4.6-1.7z"/><path d="M18.5 14.5l.8 2 2 .8-2 .8-.8 2-.8-2-2-.8 2-.8z"/>',
    som: '<path d="M11 5.5L6.5 9H3.5v6h3l4.5 3.5z"/><path d="M15.5 9a4.5 4.5 0 0 1 0 6M18.3 6.2a8.5 8.5 0 0 1 0 11.6"/>',
    play: '<circle cx="12" cy="12" r="8.6"/><path d="M10.3 8.8a.6.6 0 0 1 .9-.5l4.7 3.2a.6.6 0 0 1 0 1l-4.7 3.2a.6.6 0 0 1-.9-.5z"/>',
    lateral: '<rect x="3" y="4.5" width="18" height="15" rx="2.5"/><path d="M9.5 4.5v15"/>',
    teclado: '<rect x="2.5" y="5.5" width="19" height="13" rx="3.2"/><path d="M7 10h.01M10.3 10h.01M13.7 10h.01M17 10h.01M8 14.2h8"/>',
    impressao: '<path d="M7.5 9V5.5A1.5 1.5 0 0 1 9 4h6a1.5 1.5 0 0 1 1.5 1.5V9"/><rect x="3.5" y="9" width="17" height="8.5" rx="2.6"/><path d="M7.5 14.5h9V19a1 1 0 0 1-1 1h-7a1 1 0 0 1-1-1z"/>',
    usuarios: '<circle cx="9" cy="8" r="3.4"/><path d="M2.8 19.2a6.2 6.2 0 0 1 12.4 0 .8.8 0 0 1-.8.8H3.6a.8.8 0 0 1-.8-.8z"/><path d="M15.8 4.9a3.4 3.4 0 0 1 0 6.2M17.9 13.7a6 6 0 0 1 3.4 5.5.8.8 0 0 1-.8.8h-1.3"/>',
    banco: '<ellipse cx="12" cy="5.5" rx="7.5" ry="2.8"/><path d="M4.5 5.5v13c0 1.5 3.4 2.8 7.5 2.8s7.5-1.3 7.5-2.8v-13"/><path d="M4.5 12c0 1.5 3.4 2.8 7.5 2.8s7.5-1.3 7.5-2.8"/>',
    exportar: '<path d="M12 3.5v11M7.5 10l4.5 4.5 4.5-4.5"/><path d="M4.5 16.5v2.5A1.5 1.5 0 0 0 6 20.5h12a1.5 1.5 0 0 0 1.5-1.5v-2.5"/>',
    importar: '<path d="M12 14.5v-11M7.5 8L12 3.5 16.5 8"/><path d="M4.5 16.5v2.5A1.5 1.5 0 0 0 6 20.5h12a1.5 1.5 0 0 0 1.5-1.5v-2.5"/>',
    versao: '<circle cx="12" cy="12" r="9"/><path d="M12 11v5.2M12 7.8h.01"/>',
    rede: '<path d="M2.5 8.8a14 14 0 0 1 19 0M5.5 12.2a9.5 9.5 0 0 1 13 0M8.7 15.5a5 5 0 0 1 6.6 0"/><path d="M12 19.2h.01"/>',
    acesso: '<rect x="4.5" y="10.5" width="15" height="10" rx="3"/><path d="M8 10.5V7.8a4 4 0 0 1 8 0v2.7"/>',
    sino: '<path d="M6 16V11a6 6 0 0 1 12 0v5l1.5 2h-15z"/><path d="M10 20a2 2 0 0 0 4 0"/>',
    camera: '<path d="M4 8.5A2.5 2.5 0 0 1 6.5 6h1.8l1.4-2h4.6l1.4 2h1.8A2.5 2.5 0 0 1 20 8.5v8a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 16.5z"/><circle cx="12" cy="12.5" r="3.3"/>',
    lupa: '<circle cx="11" cy="11" r="6.5"/><path d="M20 20l-4.2-4.2"/>',
    casa: '<path d="M4 10.8L12 4l8 6.8V18a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 18z"/><path d="M9.8 20.5v-5a1 1 0 0 1 1-1h2.4a1 1 0 0 1 1 1v5"/>',
    calendario: '<rect x="3.5" y="4.5" width="17" height="16" rx="3.6"/><path d="M3.5 9.5h17M8 2.8v3M16 2.8v3"/>',
    ler: '<rect x="3" y="4.5" width="18" height="12.5" rx="3"/><path d="M7.5 9.2h9M7.5 12.6h6M9 20.2h6"/>',
    letra: '<path d="M4 18l5-12 5 12M6 14h6"/><path d="M15.5 18l2.5-6 2.5 6M16.5 16h3"/>',
    espelho: '<path d="M12 3v18"/><path d="M8.5 7L4 17h4.5zM15.5 7L20 17h-4.5z"/>',
    relogio: '<circle cx="12" cy="12" r="8.6"/><path d="M12 7.6V12l3 1.9"/>',
    filtro: '<path d="M4 6h16M7 12h10M10 18h4"/>',
    google: '<path d="M20 12.2c0 4.6-3.2 7.8-7.8 7.8a8 8 0 1 1 5.4-13.9"/><path d="M12.2 12.2H20"/>',
    ia: '<path d="M10 4.6l1.6 4.3a1.5 1.5 0 0 0 .9.9l4.3 1.6-4.3 1.6a1.5 1.5 0 0 0-.9.9L10 18.2l-1.6-4.3a1.5 1.5 0 0 0-.9-.9l-4.3-1.6 4.3-1.6a1.5 1.5 0 0 0 .9-.9z"/><path d="M18.2 14.6l.7 1.8 1.8.7-1.8.7-.7 1.8-.7-1.8-1.8-.7 1.8-.7z"/>',
    atualizar: '<path d="M20 11a8 8 0 1 0-2.3 5.7"/><path d="M20 5v6h-6"/>',
    celular: '<rect x="6.5" y="2.5" width="11" height="19" rx="3.2"/><path d="M10.5 18.2h3"/>',
    vassoura: '<path d="M14 4l6 6"/><path d="M12.5 5.5l6 6-3 3-6-6z"/><path d="M9.5 8.5C6 10 4 14 4 20c5 0 9-1.5 11.5-5.5"/>',
    sair: '<path d="M14 4.5h3A2.5 2.5 0 0 1 19.5 7v10a2.5 2.5 0 0 1-2.5 2.5h-3"/><path d="M10 15.5L6.5 12 10 8.5M6.5 12H15"/>'
  };
  /* zzz240: ícones das seções novas (Super admin, arquivo) */
  Object.assign(ICF, {
    coroa: '<path d="M3.5 8l4.2 3.6L12 5l4.3 6.6L20.5 8l-1.6 10H5.1z"/><path d="M5.5 21h13"/>',
    escudo: '<path d="M12 3l7.5 3v5.5c0 4.6-3.2 8.3-7.5 9.5-4.3-1.2-7.5-4.9-7.5-9.5V6z"/>',
    pacote: '<path d="M12 3l8 4.5v9L12 21l-8-4.5v-9z"/><path d="M4 7.5l8 4.5 8-4.5M12 12v9"/>',
    painel: '<rect x="3.5" y="3.5" width="7" height="7" rx="2"/><rect x="13.5" y="3.5" width="7" height="7" rx="2"/><rect x="3.5" y="13.5" width="7" height="7" rx="2"/><rect x="13.5" y="13.5" width="7" height="7" rx="2"/>',
    caixa: '<path d="M3.5 13.5l2.6-7.2A2 2 0 0 1 8 5h8a2 2 0 0 1 1.9 1.3l2.6 7.2V18a2 2 0 0 1-2 2h-13a2 2 0 0 1-2-2z"/><path d="M3.5 13.5h4.5l1.5 2.5h5l1.5-2.5h4.5"/>',
    limites: '<path d="M4 6h9M17 6h3M4 12h3M11 12h9M4 18h11M19 18h1"/><circle cx="15" cy="6" r="2"/><circle cx="9" cy="12" r="2"/><circle cx="17" cy="18" r="2"/>',
    grafico: '<path d="M4 20V10M10 20V4M16 20v-7M21 20H3"/>',
    estrela: '<path d="M12 3.8l2.5 5.2 5.7.8-4.1 4 1 5.6-5.1-2.7-5.1 2.7 1-5.6-4.1-4 5.7-.8z"/>',
    /* 5.24.0: Agências parceiras */
    predio: '<path d="M4.5 20.5V5.5L12.5 3v17.5M12.5 8.5h7v12M2.5 20.5h19M7.5 8.5h2M7.5 12.5h2M7.5 16.5h2M15.5 12.5h1.5M15.5 16.5h1.5"/>',
    lixo: '<path d="M5 7h14M10 7V5h4v2M6.5 7l.8 12.2a1.5 1.5 0 0 0 1.5 1.3h6.4a1.5 1.5 0 0 0 1.5-1.3L17.5 7"/>'
  });
  const svgF = k => '<svg viewBox="0 0 24 24" aria-hidden="true">' + (ICF[k] || '') + '</svg>';
  const SETA_CFG = '<svg class="cfg-seta" viewBox="0 0 24 24" aria-hidden="true"><path d="M9 6l6 6-6 6"/></svg>';
  const PAPEL_CFG = { admin: 'Administrador', coordenador: 'Coordenação', designer: 'Designer', videomaker: 'Videomaker', cliente: 'Cliente' };

  function descAnimacoes() {
    if (!B7.Desempenho.animacoesLigadas()) return 'desligadas: tudo aparece na hora, sem movimento';
    return window.matchMedia('(prefers-reduced-motion: reduce)').matches
      ? 'o sistema do aparelho pede movimento reduzido' : 'transições, voo dos cartões e abertura';
  }
  function descDesempenho() {
    const e = B7.Desempenho.estado();
    if (e.modo === 'leve') return 'sem vidro desfocado: mais fluido';
    if (e.modo === 'completo') return 'vidro em tudo, mesmo se travar';
    return e.leve ? 'agora: leve — este aparelho travava com o vidro' : 'agora: completo — fica leve sozinho se travar';
  }

  /* zzz165: escolher o ícone do app Android */
  async function escolherIconeApp() {
    const OPS = [['Padrao', 'Padrão B7', 'padrao'], ['Noite', 'Noite', 'noite'], ['Oceano', 'Oceano', 'oceano'], ['Floresta', 'Floresta', 'floresta'],
      ['PorDoSol', 'Pôr do sol', 'pordosol'], ['Rosa', 'Rosa', 'rosa'], ['Dourado', 'Dourado', 'dourado']];
    const atual = (await B7.AppNativo.iconeAtual()) || 'Padrao';
    const m = B7.UI.modal('<h3>Ícone do app</h3><p class="sub">Escolha como o B7 aparece na tela inicial. Alguns celulares levam alguns segundos para trocar, e atalhos fixados podem precisar ser colocados de novo.</p>' +
      '<div class="ic-app-grade">' + OPS.map(o => '<button type="button" class="ic-app' + (o[0] === atual ? ' on' : '') + '" data-ic="' + o[0] + '">' +
        '<img src="assets/icons/app/' + o[2] + '.png" alt="" width="64" height="64"><span>' + o[1] + '</span></button>').join('') + '</div>' +
      '<div class="acoes"><button type="button" class="b contorno" data-fecha>Fechar</button></div>');
    m.querySelectorAll('[data-ic]').forEach(b => b.onclick = async () => {
      if (b.classList.contains('on')) return;
      const r = await B7.AppNativo.icone(b.dataset.ic);
      if (!r || !r.ok) { B7.UI.toast('Este app ainda não troca de ícone. Atualize o app e tente de novo.', { tipo: 'erro' }); return; }
      m.querySelectorAll('[data-ic]').forEach(x => x.classList.toggle('on', x === b));
      B7.UI.toast('Ícone trocado. Volte à tela inicial para ver.');
    });
  }

  function abrirConfig() {
    marcarNav('#/config');
    B7.Rota.titulo(['Configurações']);
    /* sem escolha guardada = segue o sistema (antes "Sistema" nunca
       aparecia marcado, porque o atributo é sempre light/dark) */
    let temaGuardado = null; try { temaGuardado = localStorage.getItem('b7_tema'); } catch (e) {}
    const tema = temaGuardado ? document.documentElement.getAttribute('data-theme') : 'auto';
    const densidade = B7.pref.ler('densidade', 'confortavel');
    const abertura = B7.pref.ler('abertura', false);
    const recolhida = document.body.classList.contains('recolhida');
    const online = navigator.onLine;
    const u = B7.Auth && B7.Auth.usuario();
    const reduz = window.matchMedia('(prefers-reduced-motion: reduce)').matches;

    const ic = (k, tom) => '<span class="cfg-ic cfg-tom-' + tom + '">' + svgF(k) + '</span>';
    /* uma linha da lista: ícone, texto, e à direita o controle (ou a seta) */
    /* zzz241/zzz242: botão com a ação só quando a linha FAZ algo (Sair, Testar,
       Buscar…). A linha que só abre outra tela fica com a setinha discreta —
       um "Abrir" em cada linha ficava repetitivo (Kevin) */
    const VERBO_CFG = /^(Sair|Buscar|Atualizar|Limpar|Instalar|Testar|Enviar|Publicar|Exportar|Restaurar|Visualizar|Refazer)\b/;
    const acaoDe = o => o.acao || (VERBO_CFG.exec(String(o.t)) || [])[1] ||
      (/^App /.test(String(o.t)) ? (o.dir ? 'Verificar' : 'Baixar') : '');
    const L = o => {
      const tag = o.botao ? 'button type="button"' : 'div';
      return '<' + tag + ' class="cfg-l' + (o.cls ? ' ' + o.cls : '') + '"' + (o.attrs || '') + '>' +
        ic(o.ic, o.tom) +
        '<span class="cfg-l-tx"><b>' + o.t + '</b>' + (o.d ? '<small>' + o.d + '</small>' : '') + '</span>' +
        (o.dir || '') + (o.botao && !o.semSeta ? SETA_CFG : '') +
        (o.botao && acaoDe(o) ? '<span class="cfg-acao" aria-hidden="true">' + acaoDe(o) + '</span>' : '') +
        '</' + (o.botao ? 'button' : 'div') + '>' + (o.abaixo ? '<div class="cfg-l-abaixo">' + o.abaixo + '</div>' : '');
    };
    /* chave liga/desliga (a linha inteira alterna) */
    const chave = (pref, ligada, rot) => '<span class="cfg-sw' + (ligada ? ' on' : '') + '" role="switch" tabindex="0" aria-checked="' + ligada +
      '" aria-label="' + esc(rot) + '" data-chave="' + pref + '"><i></i></span>';
    /* seletor com pílula deslizante */
    const seletor = (grupo, atual, itens) =>
      '<div class="cfg-seg" data-grupo="' + grupo + '" role="radiogroup"><i class="cfg-seg-pill" aria-hidden="true"></i>' + itens.map(([v, r, icone]) =>
        '<button type="button" role="radio" data-v="' + v + '" aria-checked="' + (atual === v) + '"' + (atual === v ? ' class="on"' : '') + '>' +
        (icone ? svgF(icone) : '') + '<span>' + r + '</span></button>').join('') + '</div>';
    const grupo = (titulo, nota, linhas, cls) => linhas ?
      '<section class="cfg-g' + (cls ? ' ' + cls : '') + '">' + (titulo ? '<h2 class="cfg-g-t">' + titulo + '</h2>' : '') +
        '<div class="cfg-lista">' + linhas + '</div>' + (nota ? '<p class="cfg-g-nota">' + nota + '</p>' : '') + '</section>' : '';

    /* =================================================================
       zzz71: ABAS. A tela ganhou bastante coisa; cada aba fica curta.
       Uma aba só existe se tiver alguma linha para aquela pessoa.
       ================================================================= */
    const ehCli = !!(B7.Auth && B7.Auth.ehCliente && B7.Auth.ehCliente());
    const ehAdm = !!(u && B7.Auth.papel && B7.Auth.papel() === 'admin');
    const PM = B7.Perm || {};
    const abre = r => !!(u && !ehCli && PM.podeRota && PM.podeRota(r));
    const sel = (id, atual, itens, rot) => '<select class="cfg-sel" data-sel="' + id + '" aria-label="' + esc(rot) + '">' +
      itens.map(([v, r]) => '<option value="' + esc(v) + '"' + (v === atual ? ' selected' : '') + '>' + esc(r) + '</option>').join('') + '</select>';
    const passo = (id, valor, rot) => '<span class="cfg-passo" data-passo="' + id + '" role="group" aria-label="' + esc(rot) + '">' +
      '<button type="button" data-d="-1" aria-label="Diminuir">−</button><b>' + valor + '</b>' +
      '<button type="button" data-d="1" aria-label="Aumentar">+</button></span>';

    /* tela inicial: só entre as telas que a pessoa abre */
    const opInicio = [];
    if (u && !ehCli) {
      if (PM.painelElegivel && PM.painelElegivel()) opInicio.push(['#/painel', 'Painel']);
      if (B7.Auth.papel() !== 'videomaker' && (!PM.podeRota || PM.podeRota(''))) opInicio.push(['#/', 'Panorama']);
      (PM.MODULOS || []).forEach(md => { if (PM.temModulo && PM.temModulo(md.id)) opInicio.push(['#/' + md.rotas[0], md.rotulo]); });
    }
    /* zzz72: os ajustes do teleprompter são de quem grava ou coordena */
    const fnc = u && B7.Auth.funcao ? B7.Auth.funcao() : null;
    const usaTp = !!u && !ehCli && (ehAdm || fnc === 'videomaker' || fnc === 'coordenador');
    const tp = Object.assign({ velocidade: 7, espelho: false, contagem: 3, fonte: 0 }, B7.pref.ler('teleprompter', {}) || {});
    const iaCfg = (window.B7_CONFIG && window.B7_CONFIG.IA) || {};
    const iaRemoto = Object.assign({ roteiros: true, linhas: true, chat: true }, B7.IA && B7.IA.remoto ? B7.IA.remoto() : {});
    const instalado = (window.matchMedia && window.matchMedia('(display-mode: standalone)').matches) || window.navigator.standalone === true;
    /* zzz157: o app de Windows só é oferecido em computador (sem toque) */
    const toque = !!(window.matchMedia && window.matchMedia('(pointer: coarse)').matches);

    const emOutraConta = !!(B7.Auth && B7.Auth.naContaDeOutro && B7.Auth.naContaDeOutro());
    const blocoSessao =
      /* Diagnóstico do acesso: aparece enquanto não há sessão, e diz
         exatamente qual etapa falta. */
      (B7.Auth && !u ? grupo('Acesso', 'Situação da autenticação nesta instalação.',
        '<div class="cfg-l cfg-l-livre">' + ic('acesso', 'cinza') + '<div id="cfg-acesso" class="cfg-l-tx"><div class="cfg-estado">' +
        '<span class="cfg-ponto"></span><span>Verificando…</span></div></div></div>') : '') +
      (u ? grupo('Sessão', emOutraConta ? '' : 'Sair de todos encerra o B7 também nos outros celulares e computadores desta conta.',
        (u.last_login_at ? L({ ic: 'relogio', tom: 'azul', t: 'Último login', d: 'quando esta conta entrou pela última vez',
            dir: '<span class="cfg-valor">' + esc(B7.UI.quando ? B7.UI.quando(u.last_login_at) : '') + '</span>' }) : '') +
        L({ ic: 'sair', tom: 'vermelho', t: 'Sair da conta', d: 'só neste aparelho', botao: true, semSeta: true, cls: 'cfg-perigo', attrs: ' data-sair-config' }) +
        (emOutraConta ? '' : L({ ic: 'celular', tom: 'vermelho', t: 'Sair de todos os aparelhos', d: 'encerra todas as sessões desta conta',
            botao: true, semSeta: true, cls: 'cfg-perigo', attrs: ' data-sair-todos' }))) : '');

    /* zzz163: as cores aparecem aqui mesmo; tocar já troca (só para você,
       neste aparelho). Menu, botões, brilho e "sua cor" ficam em Mais opções. */
    const OK_COR = '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg>';
    /* 5.17.0 identidade nova: as 3 paletas da marca em cartões (quadro Config-aparencia), sem "Mais opções" */
    const coresRapidas = () => '<div class="cfg-cores cfg-pals" role="radiogroup" aria-label="Paleta">' +
      B7.Aparencia.bolinhas().map(b => '<button type="button" role="radio" class="cfg-cor cfg-pal' + (b.on ? ' on' : '') + '" aria-checked="' + b.on + '" data-cor="' + b.id + '">' +
        '<span class="cfg-pal-faixa">' + (b.faixa || []).map(c => '<b style="background:' + c + '"></b>').join('') + '</span>' +
        '<span class="cfg-pal-pe"><span>' + esc(b.nome) + '</span>' + OK_COR + '</span></button>').join('') +
      '</div><div class="cfg-cores-pe">' +
        (B7.Aparencia.pessoal() ? '<button type="button" class="cfg-cor-link" data-cor-equipe>Usar a da equipe</button>' : '<span class="cfg-cor-nota">Igual à da equipe</span>') + '</div>';

    /* zzz164: os aplicativos ficam na aba Geral, para todo mundo (antes
       só o administrador via, na aba Sistema). Celular Android no
       navegador ganha o atalho do APK. */
    const ehAndroidWeb = /Android/i.test(navigator.userAgent || '') && !(B7.AppNativo && B7.AppNativo.ativo);
    const linhasApp = /* zzz157: app de Windows (Electron). No próprio app mostra a
           versão dele; num computador sem ele, o atalho para baixar. */
        (window.B7Desktop
          ? L({ ic: 'versao', tom: 'azul', t: 'App Windows',
                d: '<span id="cfg-win-d">toque para procurar versão nova</span>',
                botao: true, semSeta: true, attrs: ' data-win-atu',
                dir: '<span class="cfg-valor ok" id="cfg-win-v">Instalado</span>' })
          : !toque && !(B7.AppNativo && B7.AppNativo.ativo)
          ? L({ ic: 'versao', tom: 'azul', t: 'App para Windows', d: 'o B7 numa janela própria, sem barra de navegador',
                botao: true, semSeta: true, attrs: ' data-baixar-windows' })
          : '') +
      (B7.AppNativo && B7.AppNativo.ativo && B7.AppNativo.icone ? L({ ic: 'tema', tom: 'rosa', t: 'Ícone do app', d: 'a cor do B7 na tela inicial do celular',
          botao: true, attrs: ' data-icone-app' }) : '') +
      (ehAndroidWeb && !instalado ? L({ ic: 'celular', tom: 'verde', t: 'App para Android', d: 'abre na hora, com avisos e atalhos no ícone',
          botao: true, semSeta: true, attrs: ' data-baixar-android' }) : '');

    /* =================================================================
       zzz240: CONFIGURAÇÕES REPAGINADAS. Pedido do Kevin: "muda toda essas
       configurações… quero mais opções de admin, super admin tb tem que
       aparecer ai". Em vez de 4 abas, seções curtas em três blocos —
       Você · Administração · Super admin — num menu com ícones:
         • computador: o menu fica à esquerda e a seção aberta à direita;
         • celular: o menu é a primeira tela (como os Ajustes do telefone)
           e tocar numa seção entra nela (#/config?s=<seção>, o Voltar do
           aparelho volta para o menu).
       As seções de administração viram um mosaico de atalhos.
       ================================================================= */
    /* 5.24.0: agência parceira — sem Super admin e sem o que vale para a B7 inteira */
    const ehParc = !!(B7.Auth && B7.Auth.ehParceira && B7.Auth.ehParceira());
    const ehSuper = !ehParc && !!(B7.Auth && B7.Auth.superadmin && B7.Auth.superadmin());
    const ehSupremo = ehSuper && B7.Auth.superadmin() === 'supremo';
    const SUPER_AREAS = [
      ['painel', 'Painel do super admin', 'painel', 'violeta', 'alertas, pedidos e o que a equipe fez hoje'],
      ['aprovacoes', 'Pedidos para aprovar', 'caixa', 'rosa', 'o que precisa do seu aval antes de valer'],
      ['limites', 'Limites dos administradores', 'limites', 'azul', 'o que cada administrador pode fazer'],
      ['seguranca', 'Segurança', 'escudo', 'verde', 'sessões, verificação em 2 etapas e emergência'],
      ['uso', 'Uso e backup', 'grafico', 'laranja', 'espaço ocupado, uso do sistema e cópias'],
      ['avaliacoes', 'Avaliações do suporte', 'estrela', 'rosa', 'as notas que a equipe deu aos atendimentos'],
      ['supremo', 'Programador', 'coroa', 'violeta', 'o cargo de programador e as ações mais críticas']
    ].filter(a => a[0] !== 'supremo' || ehSupremo);

    /* zzz245: o perfil mora aqui. Cada parte é uma seção editável no lugar
       (B7.Perfil.montar desenha em .cfg-perfil); antes as três linhas abriam
       a mesma janela. O cartão da conta fica só no alto do menu. */
    const perfilEm = qual => '<div class="cfg-meu-perfil cfg-g" data-perfil="' + qual + '"></div>';
    const secConta = !u ? '' : perfilEm('conta') + blocoSessao;
    const secSeg = !u ? '' : perfilEm('seg');
    const secNotif = !u || !B7.Notif ? '' : perfilEm('notif');

    const secPref =
      (opInicio.length > 1 ? grupo('Início', 'Um link direto continua abrindo a tela do link.',
        L({ ic: 'casa', tom: 'violeta', t: 'Tela inicial', d: 'o que abre ao entrar no B7',
            dir: sel('inicio', B7.pref.ler('inicio', ''), [['', 'Padrão do B7']].concat(opInicio), 'Tela inicial') })) : '') +

      (abre('calendario') ? grupo('Calendário', '',
        L({ ic: 'calendario', tom: 'azul', t: 'Visão padrão', d: 'como o Calendário abre',
            dir: seletor('cal_vista', B7.pref.ler('calendario_vista', 'mes'), [['mes', 'Mês'], ['semana', 'Semana'], ['dia', 'Dia']]) })) : '') +
      (pode('interface') ? grupo('Interface', '',
        L({ ic: 'lateral', tom: 'cinza', t: 'Começar com a barra recolhida', d: 'só os ícones na lateral', cls: 'cfg-alterna',
            dir: chave('sidebar', recolhida, 'Barra lateral recolhida') }) +
        L({ ic: 'teclado', tom: 'cinza', t: 'Atalhos de teclado', d: 'a lista completa', botao: true, attrs: ' data-atalhos' }),
        'cfg-so-largo') : '') +
      (pode('impressao') ? grupo('Impressão', 'A ficha A4 não muda com o tema: ela é sempre clara.',
        L({ ic: 'impressao', tom: 'verde', t: 'Folha de abertura', d: 'já vem marcada na janela de impressão', cls: 'cfg-alterna',
            dir: chave('abertura', !!abertura, 'Folha de abertura marcada por padrão') })) : '') +
      (u && !ehCli ? grupo('Filtros', '',
        L({ ic: 'filtro', tom: 'cinza', t: 'Limpar filtros guardados', d: 'Calendário, Produção, Vídeo e Design voltam ao padrão',
            botao: true, semSeta: true, attrs: ' data-limpar-filtros' })) : '') +
      (u && !ehCli && B7.Tour ? grupo('Ajuda', '',
        L({ ic: 'play', tom: 'azul', t: 'Refazer o tour', d: 'o passeio de 1 minuto pelo que você mais usa', botao: true, attrs: ' data-refazer-tour' })) : '');

    const secAparencia =
      /* Espectro (quadro Config-aparencia): Tema · Paleta · Conforto, e a chave da identidade nova por último */
      grupo('Tema', 'Vale só para este aparelho — cada pessoa da equipe ajusta o seu.',
        '<div class="cfg-seg cfg-temas" data-grupo="tema" role="radiogroup" aria-label="Tema"><i class="cfg-seg-pill" aria-hidden="true"></i>' +
          [['light', 'Claro'], ['dark', 'Escuro'], ['auto', 'Igual ao aparelho']].map(([v, r]) =>
            '<button type="button" role="radio" data-v="' + v + '" aria-checked="' + (tema === v) + '"' + (tema === v ? ' class="on"' : '') + '>' +
            '<span class="cfg-tm cfg-tm-' + v + '" aria-hidden="true"><i class="cfg-tm-lado"></i><i class="cfg-tm-topo"></i><i class="cfg-tm-a"></i><i class="cfg-tm-b"></i>' +
            '<b class="cfg-tm-ok"><svg viewBox="0 0 24 24"><path d="M5 12.5l4.5 4.5L19 7.5"/></svg></b></span>' +
            '<span class="cfg-tm-rot">' + r + '</span></button>').join('') + '</div>', 'cfg-g-tema') +
      (B7.Aparencia ? grupo('Paleta', '<span data-ap-eu-d>' + esc(B7.Aparencia.resumoPessoal()) + '</span>', coresRapidas(), 'cfg-g-paleta') : '') +
      grupo('Conforto', '',
        L({ ic: 'densidade', tom: 'azul', t: 'Densidade', d: 'quanto conteúdo cabe na tela',
            dir: seletor('densidade', densidade, [['confortavel', 'Confortável'], ['compacta', 'Compacta']]) }) +
        (B7.Desempenho && B7.Desempenho.animacoesLigadas
          ? L({ ic: 'animacao', tom: 'rosa', t: 'Animações', cls: 'cfg-alterna',
                d: '<span id="cfg-anim-d">' + descAnimacoes() + '</span>',
                dir: chave('animacoes', B7.Desempenho.animacoesLigadas(), 'Animações ligadas') })
          : L({ ic: 'animacao', tom: 'rosa', t: 'Animações', d: 'segue a preferência do seu sistema',
                dir: '<span class="cfg-valor">' + (reduz ? 'Reduzidas' : 'Normais') + '</span>' })) +
        (B7.Desempenho ? L({ ic: 'raio', tom: 'laranja', t: 'Desempenho', d: '<span id="cfg-desemp-d">' + descDesempenho() + '</span>',
            dir: seletor('desempenho', B7.Desempenho.modo(), [['auto', 'Automático'], ['leve', 'Leve'], ['completo', 'Completo']]) }) : ''));
      /* 5.23.0: o grupo "Identidade nova" (voltar ao visual antigo neste aparelho) saiu — o Espectro é o oficial */

    const secAbertura =
      grupo('Abertura e carregamento', 'Vale neste aparelho. Ao trocar, o aviso traz “Ver agora”.',
        (B7.Abertura ? L({ ic: 'animacao', tom: 'violeta', t: 'Estilo da abertura',
            d: 'como o B7 abre; vale neste aparelho · padrão do sistema: ' + esc((B7.Abertura.ESTILOS.find(e => e[0] === B7.Abertura.padraoDoSistema()) || ['', 'Streaming'])[1]),
            dir: sel('abertura_estilo', B7.Abertura.valido(B7.pref.ler('abertura_estilo', null)) || 'padrao',
              [['padrao', 'Padrão do sistema']].concat(B7.Abertura.ESTILOS), 'Estilo da abertura') }) : '') +
        (B7.Abertura && B7.Abertura.CARGAS ? L({ ic: 'atualizar', tom: 'azul', t: 'Tela de carregamento',
            d: 'o que aparece enquanto o B7 carrega; vale neste aparelho · padrão do sistema: ' + esc((B7.Abertura.CARGAS.find(e => e[0] === B7.Abertura.cargaDoSistema()) || ['', 'Relâmpago'])[1]),
            dir: sel('carregamento_estilo', B7.Abertura.cargaValida(B7.pref.ler('carregamento_estilo', null)) || 'padrao',
              [['padrao', 'Padrão do sistema']].concat(B7.Abertura.CARGAS), 'Estilo da tela de carregamento') }) : '') +
        (ehAdm ?         L({ ic: 'som', tom: 'laranja', t: 'Trilha sonora', d: 'som na animação de entrada', cls: 'cfg-alterna',
            dir: chave('som_abertura', !!B7.pref.ler('som_abertura', true), 'Trilha sonora da abertura') }) +
        L({ ic: 'play', tom: 'rosa', t: 'Testar abertura', d: 'a sequência completa, com som', botao: true, attrs: ' data-ver-abertura' }) +
        L({ ic: 'atualizar', tom: 'azul', t: 'Testar tela de carregamento', d: 'a versão curta, que aparece ao recarregar', botao: true, attrs: ' data-ver-carregamento' }) : '')) +
      grupo('Sons', 'O som que toca quando chega um aviso. Vale neste aparelho.',
        L({ ic: 'sino', tom: 'verde', t: 'Som de notificação', d: 'escolha ouvindo; vale neste aparelho',
            dir: sel('som_notif', (B7.Notif && B7.Notif.somEscolhido) ? B7.Notif.somEscolhido() : 'toque',
              (B7.Notif && B7.Notif.NOMES_SONS) || [['toque', 'Toque']], 'Som de notificação') }) +
        L({ ic: 'play', tom: 'verde', t: 'Testar som de notificação', d: 'toca o som escolhido', botao: true, attrs: ' data-testar-som' }));

    const secTp = (usaTp ? grupo('Leitura', 'O que já vem pronto ao abrir. Dá para mudar durante a leitura.',
        L({ ic: 'ler', tom: 'rosa', t: 'Velocidade', d: 'de 1 (devagar) a 20 (rápido)', dir: passo('tp_velocidade', tp.velocidade, 'Velocidade do teleprompter') }) +
        L({ ic: 'letra', tom: 'laranja', t: 'Tamanho da letra', d: 'automático ajusta ao tamanho da tela',
            dir: seletor('tp_fonte', String(tp.fonte || 0), [['0', 'Auto'], ['40', 'Pequena'], ['56', 'Média'], ['72', 'Grande'], ['96', 'Enorme']]) }) +
        L({ ic: 'relogio', tom: 'azul', t: 'Contagem antes de começar', d: 'segundos até o texto andar',
            dir: seletor('tp_contagem', String(tp.contagem), [['0', 'Sem'], ['3', '3 s'], ['5', '5 s'], ['10', '10 s']]) }) +
        L({ ic: 'espelho', tom: 'cinza', t: 'Texto espelhado', d: 'para usar com vidro de teleprompter', cls: 'cfg-alterna',
            dir: chave('tp_espelho', !!tp.espelho, 'Texto espelhado') })) : '');

    /* Espectro (quadro Config-apps-tv): cada bloco vira um cartão da grade, com a prévia azul no alto */
    const secApps = (x => x ? '<div class="cfg-apps">' + x + '</div>' : '')(
      (u && !ehCli && linhasApp ? grupo('Aplicativos', '', linhasApp, 'cfg-g-app cfg-app-pc') : '') +
      (u && !ehCli && B7.TV && B7.Recursos && B7.Recursos.ligado('tv') ? grupo('Painel de TV',
        'Só leitura: sem nomes da equipe, comentários ou notificações. Para sair, aperte Esc.',
        L({ ic: 'play', tom: 'violeta', t: 'Abrir o Painel de TV', d: 'a agência no mês, para deixar aberta numa tela',
            botao: true, attrs: ' data-ir="#/tv"' }) +
        L({ ic: 'animacao', tom: 'rosa', t: 'Abrir só a animação da B7', d: 'a abertura do sistema em ciclo, sem número nenhum',
            botao: true, attrs: ' data-ir="#/tv?modo=animacao"' }) +
        L({ ic: 'tema', tom: 'azul', t: 'Abrir só a logo', d: 'a marca parada na tela, com a frase e o relógio que você escolher',
            botao: true, attrs: ' data-ir="#/tv?modo=logo"' }), 'cfg-g-app cfg-app-tv') : '') +
      (u && !ehCli && B7.Novidades && B7.Novidades.total() ? grupo('Novidades', '',
        L({ ic: 'versao', tom: 'rosa', t: 'Novidades do B7', d: 'o que mudou no sistema', botao: true, attrs: ' data-novidades',
            dir: B7.Novidades.pendentes() ? '<span class="cfg-valor ok">' + B7.Novidades.pendentes() + (B7.Novidades.pendentes() === 1 ? ' nova' : ' novas') + '</span>' : '' }), 'cfg-g-app cfg-app-nov') : ''));

    /* Espectro (quadro Config-este-aparelho): o aparelho em cima, o diagnóstico (versão e atualização) embaixo */
    const secAparelho = !u ? '' :
      grupo('Este aparelho', u ? 'Limpar não apaga nada do banco nem tira você da conta: só o que o B7 guardou aqui para abrir mais rápido.' : '',
        (B7.AppNativo && B7.AppNativo.ativo
          ? L({ ic: 'celular', tom: 'azul', t: 'App Android', d: 'as telas do B7 estão neste aparelho; a internet é só para login e dados',
                dir: '<span class="cfg-valor ok">Instalado</span>' })
          : instalado
          ? L({ ic: 'celular', tom: 'azul', t: 'Aplicativo', d: 'o B7 está instalado neste aparelho', dir: '<span class="cfg-valor ok">Instalado</span>' })
          : L({ ic: 'celular', tom: 'azul', t: 'Instalar como aplicativo',
                d: '<span id="cfg-inst-d">' + (B7.instalacao ? 'abre direto, sem a barra do navegador' : 'no menu do navegador: “Instalar” ou “Adicionar à tela de início”') + '</span>',
                botao: !!B7.instalacao, semSeta: true, attrs: ' data-instalar' })) +
        (u ? L({ ic: 'vassoura', tom: 'laranja', t: 'Limpar dados deste aparelho', d: 'memória das telas, arquivos guardados e filtros',
            botao: true, semSeta: true, attrs: ' data-limpar-aparelho' }) : '')) +
      grupo('Diagnóstico', '',
        L({ ic: 'versao', tom: 'cinza', t: 'Versão', d: 'a que está rodando agora',
            dir: '<code class="cfg-versao">v' + esc((B7.Auth && B7.Auth.VERSAO) || '') + '</code>' }) +
        (location.protocol.startsWith('http') ? L({ ic: 'atualizar', tom: 'verde', t: 'Buscar atualização', d: '<span id="cfg-atu-d">confere se saiu versão nova</span>',
            botao: true, semSeta: true, attrs: ' data-buscar-atu' }) : '') +
        (ehAdm && location.protocol.startsWith('http') ? L({ ic: 'usuarios', tom: 'rosa', t: 'Atualizar todos agora',
            d: '<span id="cfg-todos-d">quem está com o B7 aberto recarrega sozinho na versão publicada</span>',
            botao: true, semSeta: true, attrs: ' data-atualizar-todos' }) : ''));

    /* zzz247: tudo o que o admin ajusta da equipe, num lugar só */
    const finAdm = !!(B7.Auth && B7.Auth.ehFinanceiro && B7.Auth.ehFinanceiro());
    /* 5.24.0: na parceira, Equipe e Ausências só com o módulo "equipe" da agência */
    const semEquipeParc = ehParc && !(B7.Perm && B7.Perm.temModulo && B7.Perm.temModulo('equipe'));
    const secEquipe = !ehAdm || semEquipeParc ? '' :
      (B7.Equipe && !ehParc || B7.Comunicado ? grupo('Recado e comunicado', 'O recado fica fixo no alto da tela de todo mundo até a data escolhida; o comunicado chega na conversa de cada pessoa.',
        (B7.Equipe && !ehParc ? L({ ic: 'sino', tom: 'violeta', t: 'Recado fixo para a equipe', d: '<span data-recado-d>verificando…</span>', botao: true, acao: 'Escrever', attrs: ' data-recado' }) : '') +
        (B7.Comunicado ? L({ ic: 'sino', tom: 'rosa', t: 'Enviar comunicado', d: 'para toda a equipe ou só para algumas pessoas', botao: true, acao: 'Enviar', attrs: ' data-comunicado' }) : '')) : '') +
      grupo('Segurança da equipe', 'Vale para todas as contas da equipe. O banco confere de novo em cada ação.',
        /* 4.86.0: 2 etapas da equipe e sessões são Pessoas e acessos — não aparecem para o Financeiro */
        (finAdm || ehParc ? '' : L({ ic: 'escudo', tom: 'verde', t: 'Verificação em 2 etapas', d: 'quem precisa ligar ao entrar',
            dir: '<select class="cfg-sel" data-eq-2fa aria-label="Verificação em 2 etapas para a equipe" disabled><option value="">verificando…</option></select>' })) +
        (B7.Sessoes && !finAdm ? L({ ic: 'celular', tom: 'azul', t: 'Sessões ativas', d: 'em quais aparelhos cada conta está aberta; encerre uma sessão', botao: true, acao: 'Ver', attrs: ' data-sessoes' }) : '') +
        (B7.Equipe ? L({ ic: 'exportar', tom: 'violeta', t: 'Exportar lista da equipe', d: 'planilha com nome, função, situação, último acesso, aniversário e ausência', botao: true, acao: 'Exportar', attrs: ' data-eq-csv' }) : '')) +
      grupo('Arquivo', 'Nada que vai para a lixeira é apagado do banco: dá para restaurar.',
        L({ ic: 'lixo', tom: 'vermelho', t: 'Lixeira', d: 'clientes, gravações e peças excluídos', botao: true, attrs: ' data-ir="#/lixeira"' }) +
        L({ ic: 'caixa', tom: 'cinza', t: 'Arquivados', d: 'o que saiu de circulação, guardado', botao: true, attrs: ' data-ir="#/arquivados"' })) +
      grupo('Ver como a equipe vê', 'Só para conferir: nada é decidido em nome de ninguém.',
        (B7.PreviaUsuario && B7.PreviaUsuario.abrirSeletor && B7.Auth.ehAdminReal && B7.Auth.ehAdminReal() &&
          !(B7.Auth.naContaDeOutro && B7.Auth.naContaDeOutro())
          ? L({ ic: 'usuarios', tom: 'laranja', t: 'Visualizar como outra pessoa', d: 'o sistema com o acesso de alguém da equipe', botao: true, attrs: ' data-ver-como' }) : '') +
        L({ ic: 'versao', tom: 'violeta', t: 'Ajuda da administração', d: 'onde fica cada ferramenta de admin e para que serve', botao: true, attrs: ' data-ir="#/ajuda"' })) +
      (ehAdm && B7.Redistribuicao ? grupo('Equipe e carga', 'Os números vêm do sistema. Nada muda sozinho.',
        (iaCfg.chat && B7.ResumoAgencia ? L({ ic: 'ia', tom: 'violeta', t: 'Resumo da semana', d: 'o que andou, o que travou e quem está com mais trabalho (IA)', botao: true, attrs: ' data-resumo-semana' }) : '') +
        (B7.Equipe ? L({ ic: 'usuarios', tom: 'rosa', t: 'Passar o trabalho de alguém', d: 'quando alguém sai ou vai ficar fora: tudo o que está em aberto com a pessoa vai para quem você escolher', botao: true, acao: 'Passar', attrs: ' data-repasse' }) : '') +
        L({ ic: 'usuarios', tom: 'azul', t: 'Sugestão de redistribuição', d: 'passar o que não começou de quem está sobrecarregado para quem está livre (avisa quem está de férias)', botao: true, attrs: ' data-redistribuir' })) : '');

    /* 4.92.0: módulos da agência — liga/desliga para todo mundo (B7.Perm.desligarModulo, zzz393) */
    function podeDesligarModulos() { return !!(B7.Perm && B7.Perm.desligarModulo && B7.Auth.ehAdmin() && !(B7.Auth.ehFinanceiro && B7.Auth.ehFinanceiro())); }
    function linhasModulos() {
      const P = B7.Perm, des = P.desligados();
      return P.MODULOS.map(m => {
        const info = des[m.id], ligado = !info, x = MODULO_INFO[m.id] || { ic: 'caixa', d: '' };
        const quando = info && info.em ? new Date(info.em).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' }) : '';
        const d = ligado ? esc(x.d) : '<span class="cfg-valor erro">Desligado</span> ' +
          esc([info.por_nome ? 'por ' + info.por_nome : '', quando ? 'em ' + quando : ''].filter(Boolean).join(' ')) + (info.motivo ? ' · “' + esc(info.motivo) + '”' : '');
        return L({ ic: x.ic, tom: ligado ? (x.tom || 'violeta') : 'cinza', t: esc(m.rotulo), d, cls: 'cfg-modulo',
          attrs: ' data-modulo="' + m.id + '"', dir: chave('mod_' + m.id, ligado, (ligado ? 'Desligar ' : 'Religar ') + m.rotulo) });
      }).join('');
    }
    const secSisEquipe = !ehAdm || ehParc ? '' :
      (ehAdm && B7.Aparencia ? grupo('Aparência do sistema', 'Vale para toda a equipe (é o padrão de quem não escolheu a sua).',
        L({ ic: 'tema', tom: 'rosa', t: 'Paleta da equipe', d: '<span data-ap-d>' + esc(B7.Aparencia.resumo()) + '</span>', botao: true, attrs: ' data-aparencia' }) +
        /* zzz231: a abertura de todo mundo ou de uma pessoa só */
        (B7.AberturaAdm ? L({ ic: 'play', tom: 'violeta', t: 'Abertura do sistema', d: 'a animação de entrada para todos ou para uma pessoa', botao: true, attrs: ' data-abertura-adm' }) : '')) : '') +
      (ehAdm && podeDesligarModulos() ? grupo('Módulos da agência',
        'Desligar um módulo tira ele do menu, da busca e dos botões de todas as telas, para toda a equipe (você inclusive). Nada é apagado: religar devolve tudo como estava.',
        '<div data-modulos>' + linhasModulos() + '</div>') : '') +
      (ehAdm && B7.Recursos ? grupo('Recursos',
        'Para quem cada recurso aparece. Serve para testar antes de liberar: não dá acesso a módulo nenhum. A equipe recebe a mudança ao reabrir o B7.',
        B7.Recursos.LISTA.map(r => L({ ic: r.ia ? 'ia' : 'raio', tom: r.ia ? 'violeta' : 'azul', t: esc(r.nome), d: esc(r.d), botao: true,
          attrs: ' data-recurso="' + r.id + '"', dir: '<span class="cfg-valor">' + esc(B7.Recursos.rotulo(r.id)) + '</span>' })).join('')) : '') +
      (ehAdm && B7.IA && B7.IA.remoto && (iaCfg.roteiros || iaCfg.linhas || iaCfg.chat) ? grupo('Inteligência artificial',
        'Vale para toda a equipe. Desligado, o assistente some da tela e o servidor recusa o pedido.',
        (iaCfg.roteiros ? L({ ic: 'ia', tom: 'violeta', t: 'Assistente nos Roteiros', d: 'sugerir, reescrever e revisar cenas', cls: 'cfg-alterna',
            dir: chave('ia_roteiros', iaRemoto.roteiros !== false, 'Assistente nos Roteiros') }) : '') +
        (iaCfg.linhas ? L({ ic: 'ia', tom: 'rosa', t: 'Assistente nas Linhas editoriais', d: 'ideias, textos e resumos da linha', cls: 'cfg-alterna',
            dir: chave('ia_linhas', iaRemoto.linhas !== false, 'Assistente nas Linhas editoriais') }) : '') +
        (iaCfg.chat ? L({ ic: 'ia', tom: 'azul', t: 'Chat com o assistente', d: 'botão no canto da tela, para perguntar e pedir ideias', cls: 'cfg-alterna',
            dir: chave('ia_chat', iaRemoto.chat !== false, 'Chat com o assistente') }) : '')) : '') +
      (ehAdm && B7.Textos ? grupo('Textos padrão', 'As mensagens prontas para o cliente e as frases do Portal.',
        L({ ic: 'letra', tom: 'rosa', t: 'Editar textos padrão', d:
            (n => n ? n + (n === 1 ? ' texto alterado' : ' textos alterados') : 'todos no padrão do B7')(B7.Textos.LISTA.filter(t => B7.Textos.mudado(t.id)).length),
            botao: true, attrs: ' data-textos' })) : '') +
      (ehAdm && B7.Novidades ? grupo('Novidades', 'As novidades de cada versão chegam sozinhas à equipe. Aqui é só para um aviso a mais, escrito por você.',
        L({ ic: 'versao', tom: 'rosa', t: 'Publicar um aviso', d: (n => n ? n + (n === 1 ? ' aviso seu publicado' : ' avisos seus publicados') : 'nenhum aviso seu publicado')(B7.Novidades.manuais()),
            botao: true, attrs: ' data-novidades-adm' })) : '') +
      (ehAdm && B7.TV && B7.TV.configurar ? grupo('Painel de TV', 'O que aparece na tela da agência.',
        L({ ic: 'play', tom: 'violeta', t: 'Configurar o Painel de TV', d: 'blocos, nomes de clientes e a troca de tela', botao: true, attrs: ' data-tv-config' })) : '') +
      (ehAdm ? grupo('Integrações', 'A conta Google é uma só para o sistema inteiro: o que a equipe marca vai para ela.',
        '<div id="cfg-google">' + L({ ic: 'google', tom: 'azul', t: 'Google Agenda', d: 'verificando…',
            dir: '<span class="cfg-ponto pulsa"></span>' }) + '</div>') : '');

    const secSaude = !ehAdm || ehParc ? '' :
      (ehAdm && B7.Manutencao ? grupo('Manutenção', 'Administradores continuam usando normalmente. É uma trava de tela: não altera regra de acesso.',
        L({ ic: 'acesso', tom: 'laranja', t: 'Modo manutenção', d: '<span data-mn-d>' + esc(B7.Manutencao.descricao()) + '</span>', botao: true, attrs: ' data-manutencao',
            dir: '<span class="cfg-valor' + (B7.Manutencao.fase() === 'nenhuma' ? '' : ' erro') + '" data-mn-v>' +
              ({ nenhuma: 'Desligado', agendada: 'Agendado', aviso: 'Marcado', ativa: 'Ligado' })[B7.Manutencao.fase()] + '</span>' })) : '') +
      (ehAdm && B7.Saude ? grupo('Cuidar do sistema', 'Só leitura: mostra o que precisa de atenção, sem mudar nada.',
        L({ ic: 'raio', tom: 'verde', t: 'Saúde do sistema', d: 'rotinas, avisos, Google Agenda, espaço e IA', botao: true, attrs: ' data-saude' }) +
        L({ ic: 'filtro', tom: 'laranja', t: 'Médico do sistema', d: 'cadastros incompletos: sem logo, sem responsável, sem função', botao: true, attrs: ' data-medico' })) : '') +
      (ehAdm && B7.UsoIA ? grupo('Uso da IA', 'Só números: o conteúdo dos pedidos não é guardado.',
        L({ ic: 'ia', tom: 'violeta', t: 'Uso da IA', d: 'chamadas por pessoa e por tarefa, erros e tempo de resposta', botao: true, attrs: ' data-uso-ia' })) : '') +
      (pode('banco') || pode('sistema') ? grupo('Servidor', '',
        (pode('banco') ? '<div id="cfg-banco">' + L({ ic: 'banco', tom: 'verde', t: 'Banco de dados', d: 'verificando…',
            dir: '<span class="cfg-ponto pulsa"></span>' }) + '</div>' : '') +
        (pode('sistema') ? L({ ic: 'rede', tom: 'azul', t: 'Conexão deste aparelho',
            d: online ? 'tudo certo por aqui' : 'reconecte para voltar a salvar',
            dir: '<span class="cfg-valor ' + (online ? 'ok' : 'erro') + '">' + (online ? 'Online' : 'Sem conexão') + '</span>' }) : '')) : '');

    /* zzz244: cada área do Super admin é uma seção daqui; o miolo é
       desenhado pelo B7.Super dentro de .cfg-hospede quando a seção abre */
    const hospede = (qual, parte) => '<div class="cfg-hospede" data-hospede="' + qual + '" data-parte="' + parte + '">' + B7.UI.skeleton('lista', { n: 4 }) + '</div>';
    const secBackup = !ehSuper ? '' :
      (pode('dados') && B7.Auth && B7.Auth.superadmin && B7.Auth.superadmin() ? grupo('Backup', 'O banco é o Supabase. O arquivo de backup é segurança extra.',
        L({ ic: 'exportar', tom: 'violeta', t: 'Exportar backup', d: 'clientes, gravações, roteiros e cenas', botao: true, attrs: ' data-exportar' }) +
        L({ ic: 'importar', tom: 'laranja', t: 'Restaurar de um arquivo', d: 'devolve os registros de um backup', botao: true, attrs: ' data-importar' })) : '');

    /* parte: [id, rótulo, ícone, cor, descrição, bloco, conteúdo, mosaico] — cada seção de antes */
    const PARTES = [
      ['conta', 'Perfil', 'camera', 'rosa', 'Foto, nome e sua conta', 'conta', secConta],
      ['seguranca', 'Senha e segurança', 'acesso', 'violeta', 'Senha, verificação em 2 etapas e Google', 'conta', secSeg],
      ['notificacoes', 'Notificações', 'sino', 'laranja', 'O que chega no sino, no celular e no computador', 'conta', secNotif],
      ['preferencias', 'Preferências', 'casa', 'violeta', 'Tela inicial, calendário e impressão', 'conta', secPref],
      ['aparencia', 'Aparência', 'tema', 'azul', 'Cores, tema, densidade e animações', 'conta', secAparencia],
      ['abertura', 'Abertura e sons', 'animacao', 'laranja', 'Abertura, carregamento e som dos avisos', 'conta', secAbertura],
      ['teleprompter', 'Teleprompter', 'ler', 'rosa', 'Velocidade, letra e contagem', 'conta', secTp],
      ['apps', 'Apps e TV', 'celular', 'verde', 'Aplicativos, Painel de TV e novidades', 'conta', secApps],
      ['aparelho', 'Este aparelho', 'versao', 'cinza', 'Versão, atualização e limpeza', 'conta', secAparelho],
      ['pessoas', 'Pessoas e acessos', 'usuarios', 'azul', 'Contas, senhas, funções e módulos', 'equipe', ehAdm && pode('usuarios') && B7.Usuarios ? hospede('usuarios', 'pessoas') : '', true],
      ['funcoes', 'Funções e permissões', 'escudo', 'violeta', 'O que cada função e cada pessoa pode fazer', 'equipe', ehAdm && pode('usuarios') && B7.Usuarios && B7.Usuarios.montarMatriz ? hospede('matriz', 'funcoes') : '', true],
      ['equipe', 'Equipe', 'usuarios', 'azul', 'Recado, segurança, carga e o que a equipe vê', 'equipe', secEquipe, true],
      ['agenda-equipe', 'Ausências e aniversários', 'calendario', 'rosa', 'Férias, folgas e os aniversários da equipe', 'equipe',
        (ehAdm || (B7.Perm && B7.Perm.podeNivel('equipe', 'editar'))) && B7.Equipe && !semEquipeParc ? '<div class="cfg-eq-agenda" data-eq-agenda></div>' : '', true],
      ['pacotes', 'Serviços contratados', 'pacote', 'verde', 'O que cada cliente contrata por mês', 'equipe',
        B7.Pacotes && B7.Perm && B7.Perm.podeNivel('linhas', 'ver') && !ehParc ? '<div data-pacotes></div>' : '', true],
      ['sis-equipe', 'Sistema da equipe', 'tema', 'rosa', 'Módulos, aparência, recursos, IA e textos para todos', 'equipe', secSisEquipe, true],
      ['saude', 'Saúde e manutenção', 'raio', 'verde', 'Manutenção, diagnóstico, uso da IA e servidor', 'sistema', secSaude, true],
      /* 5.24.0: só o administrador pleno da B7 (o banco confere de novo em agencias_listar/agencia_salvar) */
      ['agencias', 'Agências parceiras', 'predio', 'violeta', 'Agências que usam o sistema, os módulos de cada uma e a suspensão', 'sistema',
        ehAdm && pode('usuarios') && !ehParc && B7.Agencias ? '<div data-agencias></div>' : '', true]
    ].concat(ehSuper && B7.Super ? SUPER_AREAS.map(([k, r, icone, tom, d]) =>
      ['super-' + k, r, icone, tom, d.charAt(0).toUpperCase() + d.slice(1), 'super', hospede('super:' + k, 'super-' + k) + (k === 'uso' ? secBackup : ''), true]) : []);
    /* redesenho: as seções que se sobrepunham viram uma só. O id antigo continua valendo
       (links, ?s=, cfg_aba guardado e irAba do Super admin) e leva à seção nova */
    const CFG_APELIDO = { seguranca: 'conta', abertura: 'aparencia', aparelho: 'apps', funcoes: 'pessoas', 'agenda-equipe': 'equipe', 'super-aprovacoes': 'super-painel', 'super-seguranca': 'super-limites' };
    const CFG_JUNTA = { conta: 'Perfil e segurança', aparencia: 'Aparência e sons', apps: 'Apps e aparelho', pessoas: 'Pessoas e acessos', equipe: 'Equipe',
      'super-painel': 'Painel e pedidos', 'super-limites': 'Limites e segurança' };
    /* rótulo curto no seletor das seções com duas áreas hospedadas */
    const CFG_PARTE_CURTA = { pessoas: 'Pessoas', funcoes: 'Funções', 'super-painel': 'Painel', 'super-aprovacoes': 'Pedidos', 'super-limites': 'Limites', 'super-seguranca': 'Segurança' };
    const novoId = id => CFG_APELIDO[id] || id;
    const ehHosp = x => x[6].indexOf('<div class="cfg-hospede"') === 0;
    /* seção: [id, rótulo, ícone, cor, descrição, bloco, conteúdo, mosaico]; aparece se qualquer parte tiver conteúdo */
    const SECOES = PARTES.filter(x => !CFG_APELIDO[x[0]]).map(x => {
      const partes = [x].concat(PARTES.filter(y => CFG_APELIDO[y[0]] === x[0])).filter(y => y[6]);
      if (!CFG_JUNTA[x[0]] || !partes.length) return x;
      const hosp = partes.filter(ehHosp);
      /* .cfg-ancora marca onde começa cada parte juntada (o link antigo rola até ela) */
      const corpo = (hosp.length > 1 ? seletor('parte', hosp[0][0], hosp.map(y => [y[0], CFG_PARTE_CURTA[y[0]] || y[1]])) : '') +
        partes.map(y => (y === x ? '' : '<i class="cfg-ancora" data-ancora="' + y[0] + '"></i>') + y[6]).join('');
      return [x[0], CFG_JUNTA[x[0]], x[2], x[3], partes.length > 1 ? partes.map(y => y[1]).join(' · ') : partes[0][4], x[5], corpo, x[7]];
    }).filter(x => x[6]);
    const BLOCOS = [['conta', 'Sua conta'], ['equipe', 'Equipe'], ['sistema', 'Sistema'], ['super', 'Super admin']];
    /* redesenho: até 3 ajustes mais usados de cada seção sobem para cartões no topo
       (a linha é achada pelo atributo que já tem; a que não existir para a pessoa é ignorada) */
    const CFG_DESTAQUE = {
      preferencias: ['[data-sel="inicio"]', '[data-grupo="cal_vista"]'],
      equipe: ['[data-recado]', '[data-comunicado]'],
      'sis-equipe': ['[data-aparencia]', '[data-textos]', '[data-novidades-adm]'],
      saude: ['[data-saude]', '[data-medico]', '[data-uso-ia]']
    };
    /* o raro ou técnico vai para "Mais opções" no fim da seção (pelo título do grupo). Nunca segurança */
    const CFG_MAIS = {
      preferencias: ['Filtros'],
      apps: ['Diagnóstico'],
      'sis-equipe': ['Painel de TV', 'Integrações'],
      saude: ['Servidor']
    };
    const qsCfg = new URLSearchParams((location.hash.split('?')[1]) || '');
    const pedidaBruta = qsCfg.get('s') === 'super' ? 'super-painel' : qsCfg.get('s');
    const pedida = pedidaBruta && novoId(pedidaBruta);
    const guardada = B7.pref.ler('cfg_aba', '');
    let abaAtual = SECOES.some(x => x[0] === pedida) ? pedida : novoId(guardada);
    /* a parte pedida (?s=funcoes, cfg_aba de antes) abre a seção já na área certa */
    const parteAtual = abaAtual === pedida ? pedidaBruta : guardada;
    if (!SECOES.some(x => x[0] === abaAtual)) abaAtual = SECOES[0][0];
    /* grupos que fecham: a escolha fica no aparelho; Super admin começa fechado */
    const gruposAbertos = Object.assign({ conta: true, equipe: true, sistema: true, super: false }, B7.pref.ler('cfg_grupos', {}) || {});
    const dentro = !!pedida && SECOES.some(x => x[0] === pedida);
    const largoCfg = !!(window.matchMedia && window.matchMedia('(min-width:1024px)').matches);
    const secDe = id => SECOES.find(x => x[0] === id);
    /* Espectro: "Você › Perfil" acima do título (quadros Config-*) */
    const blocoDe = x => (BLOCOS.find(b => b[0] === x[5]) || [])[1] || '';
    /* sem repetir: "Equipe › Equipe" vira só "Equipe" */
    const trilhaCfg = id => { const s = secDe(id); return s ? esc(blocoDe(s) === s[1] ? s[1] : blocoDe(s) + ' › ' + s[1]) : ''; };

    painel().innerHTML = '<div class="conteudo entra cfg-tela cfg-v2' + (dentro ? ' cfg-dentro' : '') + '">' +
      '<div class="cfg-grade"><aside class="cfg-lado">' +
        '<header class="cfg-topo">' + ('<p class="cfg-trilha" data-cfg-trilha>' + trilhaCfg(abaAtual) + '</p>') + '<h1 class="cfg-titulo">Configurações</h1>' +
          '<p class="cfg-sub">Sua conta e o jeito do B7' + (ehAdm ? ' — e o da equipe' : '') + '.</p></header>' +
        (u ? '<button type="button" class="cfg-eu" data-abrir-perfil><span class="cfg-eu-marca" aria-hidden="true"></span>' + (B7.UI.avatarPessoa ? B7.UI.avatarPessoa(u, 'cfg-eu-av') : '') +
          '<span class="cfg-eu-tx"><b>' + esc(u.nome || u.username || '') + '</b><small>' + esc((u.papel === 'admin' && (B7.Auth && B7.Auth.ehFinanceiro && B7.Auth.ehFinanceiro()) ? 'Financeiro' : PAPEL_CFG[u.papel]) || u.papel || '') +
          (ehSuper ? ' · Super admin' : '') + '</small></span>' + SETA_CFG + '</button>' : '') +
        '<label class="cfg-busca">' + svgF('lupa') + '<input type="search" id="cfg-q" placeholder="Procurar um ajuste" autocomplete="off" aria-label="Procurar um ajuste"></label>' +
        '<nav class="cfg-nav" aria-label="Seções das configurações">' + BLOCOS.map(([b, rot]) => {
          const lista = SECOES.filter(x => x[5] === b);
          if (!lista.length) return '';
          /* zzz243: --k = posição no degradê da B7 (violeta → magenta) */
          const kDe = x => (SECOES.length > 1 ? SECOES.indexOf(x) / (SECOES.length - 1) : 0).toFixed(3);
          /* no celular a lista vem antes da seção: vale só a escolha guardada */
          const aberto = !!gruposAbertos[b] || (largoCfg && lista.some(x => x[0] === abaAtual));
          return '<p class="cfg-nav-g"><button type="button" class="cfg-nav-gb" data-cfg-grupo="' + b + '" aria-expanded="' + aberto + '">' + rot +
            '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M6 9l6 6 6-6"/></svg></button></p><div class="cfg-nav-lista"' + (aberto ? '' : ' hidden') + '>' + lista.map(x =>
            '<button type="button" class="cfg-nav-i' + (x[0] === abaAtual ? ' on' : '') + '" data-secao="' + x[0] + '" style="--k:' + kDe(x) + '"' + (x[0] === abaAtual ? ' aria-current="page"' : '') + '>' +
              ic(x[2], x[3]) + '<span class="cfg-nav-tx"><b>' + x[1] + '</b><small>' + esc(x[4]) + '</small></span>' + SETA_CFG + '</button>').join('') + '</div>';
        }).join('') + '</nav>' +
        '<footer class="cfg-assina"><span class="cfg-assina-b7" aria-hidden="true"></span><b>Sistema B7</b><small>v' + esc((B7.Auth && B7.Auth.VERSAO) || '') + ' · feito pela Branding7</small></footer>' +
      '</aside><div class="cfg-main">' +
        '<button type="button" class="cfg-voltar" data-cfg-voltar>' + '<svg viewBox="0 0 24 24" aria-hidden="true"><path d="M15 6l-6 6 6 6"/></svg>Configurações</button>' +
        '<p class="cfg-nada" hidden>Nenhum ajuste com esse nome.</p>' +
        SECOES.map(x => '<section class="cfg-painel" data-painel="' + x[0] + '"' + (x[0] === abaAtual ? '' : ' hidden') + '>' +
          '<header class="cfg-painel-cab"><span class="cfg-painel-bloco">' + (blocoDe(x) === x[1] ? '' : blocoDe(x)) + '</span><h2>' + x[1] + '</h2><p>' + esc(x[4]) + '</p></header>' +
          '<div class="cfg-painel-corpo">' + x[6] + '</div></section>').join('') +
      '</div></div>' +
    '</div>';

    /* redesenho: destaques e "Mais opções" mudam de lugar no DOM antes de ligar os eventos */
    const maisAberto = abrirConfig.maisAberto || (abrirConfig.maisAberto = {});
    painel().querySelectorAll('[data-painel]').forEach(pn => {
      const corpo = pn.querySelector('.cfg-painel-corpo'), id = pn.dataset.painel;
      /* cada filho do corpo sabe de que parte veio (a marca .cfg-ancora abre a parte seguinte) */
      let parte = id;
      Array.from(corpo.children).forEach(e => { if (e.classList.contains('cfg-ancora')) { parte = e.dataset.ancora; e.remove(); } else e.dataset.parteDe = parte; });
      const tituloDe = g => ((g && g.querySelector('.cfg-g-t')) || {}).textContent || '';
      const linhas = (CFG_DESTAQUE[id] || []).map(sl => { const e = corpo.querySelector(sl); return e && e.closest('.cfg-l'); })
        .filter((l, i, a) => l && !l.closest('.cfg-hospede') && a.indexOf(l) === i).slice(0, 3);
      if (linhas.length) {
        const dest = document.createElement('div'), deGrupo = new Map(); dest.className = 'cfg-destaque';
        linhas.forEach(l => {
          const g = l.closest('.cfg-g'), ab = l.nextElementSibling, c = document.createElement('div');
          c.className = 'cfg-dest'; if (g) c.dataset.parteDe = g.dataset.parteDe;
          /* a busca continua achando pelo título do grupo de onde a linha saiu */
          l.dataset.grupoT = tituloDe(g); c.appendChild(l);
          if (ab && ab.classList.contains('cfg-l-abaixo')) c.appendChild(ab);
          dest.appendChild(c); if (g) deGrupo.set(g, (deGrupo.get(g) || []).concat(c));
        });
        /* grupo que ficou sem linha sai, mas a explicação dele fica: no cartão, ou embaixo dos cartões quando vale para mais de um */
        deGrupo.forEach((cs, g) => {
          if (g.querySelector('.cfg-lista > *')) return;
          const nota = g.querySelector('.cfg-g-nota');
          if (nota) { nota.classList.add(cs.length > 1 ? 'cfg-destaque-nota' : 'cfg-dest-nota'); (cs.length > 1 ? dest : cs[0]).appendChild(nota); }
          g.remove();
        });
        corpo.insertBefore(dest, corpo.firstChild);
      }
      const titulos = CFG_MAIS[id] || [];
      const gs = Array.from(corpo.querySelectorAll(':scope > .cfg-g')).filter(g => titulos.includes(tituloDe(g).trim()));
      if (gs.length) {
        const mais = document.createElement('details'); mais.className = 'cfg-mais';
        mais.innerHTML = '<summary>Mais opções</summary>';
        gs.forEach(g => mais.appendChild(g));
        corpo.appendChild(mais);
        /* aberto ou fechado continua assim ao redesenhar (só na memória desta aba) */
        mais.open = !!maisAberto[id];
        mais.addEventListener('toggle', () => { if (!mais.dataset.buscaAbriu) maisAberto[id] = mais.open; });
      }
      /* a marca de cada parte juntada vai para o primeiro pedaço dela que ficou: no corpo, num cartão ou em Mais opções */
      new Set(Array.from(corpo.querySelectorAll('[data-parte-de]')).map(e => e.dataset.parteDe)).forEach(pt => {
        if (pt === id) return;
        const q = '[data-parte-de="' + pt + '"]';
        const alvo = corpo.querySelector(':scope > ' + q + ':not(.cfg-destaque):not(.cfg-mais)') || corpo.querySelector('.cfg-destaque > ' + q) || corpo.querySelector('.cfg-mais > ' + q);
        if (alvo) alvo.dataset.ancora = pt;
      });
    });

    ligar();
    const p = painel();
    /* topo sem corte: outra seção (ou a lista) abre do alto, não na rolagem da anterior.
       Redesenhar a mesma (depois de salvar) mantém a rolagem */
    const entrou = abrirConfig.hash !== location.hash;
    if (entrou) p.scrollTop = 0;
    abrirConfig.hash = location.hash;
    if (!abrirConfig.ouveSaida) {
      abrirConfig.ouveSaida = true;
      /* saiu das Configurações: voltar ao mesmo endereço é entrar de novo */
      window.addEventListener('hashchange', () => { if (location.hash.indexOf('#/config') !== 0) abrirConfig.hash = ''; });
    }
    p.querySelectorAll('[data-abrir-perfil]').forEach(b => b.onclick = () => irSecao('conta'));
    if (B7.Pacotes) p.querySelectorAll('[data-pacotes]').forEach(el => B7.Pacotes.montar(el));
    if (B7.Agencias) p.querySelectorAll('[data-agencias]').forEach(el => B7.Agencias.montar(el));
    if (B7.Perfil && B7.Perfil.montar) p.querySelectorAll('[data-perfil]').forEach(el => B7.Perfil.montar(el, el.dataset.perfil));
    /* zzz247: equipe — agenda, recado, exportar e a regra de 2 etapas */
    if (B7.Equipe) {
      p.querySelectorAll('[data-eq-agenda]').forEach(el => B7.Equipe.montar(el));
      const pintarRecado = () => { const d = p.querySelector('[data-recado-d]'); if (d) B7.Equipe.resumoRecado().then(t => { d.textContent = t; }); };
      const btRec = p.querySelector('[data-recado]'); if (btRec) { btRec.onclick = () => B7.Equipe.modalRecado(pintarRecado); pintarRecado(); }
      const btCsv = p.querySelector('[data-eq-csv]'); if (btCsv) btCsv.onclick = () => B7.Equipe.exportarCSV();
      const btRp = p.querySelector('[data-repasse]'); if (btRp) btRp.onclick = () => B7.Equipe.escolherRepasse();
    }
    const sel2fa = p.querySelector('[data-eq-2fa]');
    if (sel2fa) (async () => {
      const OPS = [['ninguem', 'Cada pessoa decide'], ['gestao', 'Exigir de admin e coordenação'], ['todos', 'Exigir de toda a equipe']];
      let st = null;
      try { st = await B7.DB.chamarAuth({ acao: 'seg_status' }); } catch (e) { sel2fa.innerHTML = '<option>indisponível</option>'; return; }
      if (!sel2fa.isConnected) return;
      sel2fa.innerHTML = OPS.map(([v, r]) => '<option value="' + v + '">' + r + '</option>').join('');
      sel2fa.value = st.politica || 'ninguem'; sel2fa.disabled = false;
      sel2fa.onchange = async () => {
        const antes = st.politica || 'ninguem', v = sel2fa.value;
        sel2fa.disabled = true;
        try { await B7.DB.chamarAuth({ acao: 'seg_politica', exigir_2fa: v }); st.politica = v; B7.UI.toast('Regra salva. Vale a partir da próxima entrada de cada pessoa.'); }
        catch (e) { sel2fa.value = antes; B7.UI.toast((e && e.message) || 'Não foi possível salvar.', { tipo: 'erro' }); }
        sel2fa.disabled = false;
      };
    })();
    /* zzz240: menu das seções. No computador troca no lugar; no celular entra
       na seção pelo endereço (o Voltar do aparelho volta para o menu) */
    const largo = () => !!(window.matchMedia && window.matchMedia('(min-width:1024px)').matches);
    /* zzz244: seções que outro módulo desenha (Pessoas, Super admin). Só uma
       fica montada por vez: as outras esvaziam (os ids internos não repetem) */
    /* seção com duas áreas (Pessoas | Funções, …): o seletor .cfg-seg escolhe qual montar */
    const carregarHospede = (id, parte) => {
      const pn = p.querySelector('[data-painel="' + id + '"]');
      const hs = pn ? Array.from(pn.querySelectorAll('.cfg-hospede')) : [];
      const sg = pn && pn.querySelector('.cfg-seg[data-grupo="parte"]');
      const marcada = sg && sg.querySelector('button.on');
      const alvo = hs.find(h => h.dataset.parte === parte) || hs.find(h => marcada && h.dataset.parte === marcada.dataset.v) || hs[0];
      if (sg && alvo) {
        sg.querySelectorAll('button').forEach(b => { const on = b.dataset.v === alvo.dataset.parte; b.classList.toggle('on', on); b.setAttribute('aria-checked', String(on)); });
        hs.forEach(h => { h.hidden = h !== alvo; });
      }
      p.querySelectorAll('.cfg-hospede').forEach(h => { if (h !== alvo && h.dataset.montado) { h.innerHTML = ''; delete h.dataset.montado; } });
      if (!alvo || alvo.dataset.montado) return;
      alvo.dataset.montado = '1';
      const [mod, k] = alvo.dataset.hospede.split(':');
      if (mod === 'usuarios') B7.Usuarios.abrir({ alvo });
      if (mod === 'matriz') B7.Usuarios.montarMatriz(alvo);
      if (mod === 'super') B7.Super.abrir(k, { alvo, irAba: k2 => irSecao('super-' + k2) });
    };
    const irSecao = pedido => {
      const id = novoId(pedido);
      if (!p.querySelector('[data-painel="' + id + '"]')) return;
      if (largo()) mostrarSecao(id, pedido);
      else { B7.pref.gravar('cfg_aba', id); location.hash = '#/config?s=' + pedido; }
    };
    const mostrarSecao = (id, parte) => {
      B7.pref.gravar('cfg_aba', id);
      carregarHospede(id, parte);
      /* o grupo da seção atual abre sozinho (sem mudar a escolha guardada) */
      const bt = p.querySelector('.cfg-nav-i[data-secao="' + id + '"]'), ls = bt && bt.closest('.cfg-nav-lista');
      if (ls && ls.hidden) { ls.hidden = false; const gb = ls.previousElementSibling && ls.previousElementSibling.querySelector('[data-cfg-grupo]'); if (gb) gb.setAttribute('aria-expanded', 'true'); }
      p.querySelectorAll('[data-painel]').forEach(x => { x.hidden = x.dataset.painel !== id; });
      const tr = p.querySelector('[data-cfg-trilha]'); if (tr) tr.innerHTML = trilhaCfg(id);
      p.querySelectorAll('.cfg-nav-i').forEach(b => { const on = b.dataset.secao === id; b.classList.toggle('on', on); if (on) b.setAttribute('aria-current', 'page'); else b.removeAttribute('aria-current'); });
      try { history.replaceState(history.state, '', '#/config?s=' + id); } catch (e) {}
      abrirConfig.hash = location.hash;
      p.scrollTop = 0; rolarParte(id, parte);
      requestAnimationFrame(() => p.querySelectorAll('.cfg-seg').forEach(x => moverPilula(x, false)));
    };
    p.querySelectorAll('.cfg-nav-i').forEach(b => b.onclick = () => irSecao(b.dataset.secao));
    /* link antigo de uma parte juntada (?s=seguranca, abertura…): a seção abre rolada até ela */
    function rolarParte(id, parte) {
      const pn = p.querySelector('[data-painel="' + id + '"]'), a = pn && parte && parte !== id && pn.querySelector('[data-ancora="' + parte + '"]');
      if (!a || a.classList.contains('cfg-hospede')) return;
      const m = a.closest('.cfg-mais'); if (m) m.open = true;
      requestAnimationFrame(() => a.scrollIntoView({ block: 'start' }));
    }
    if (largo() || dentro) { carregarHospede(abaAtual, parteAtual); if (entrou) rolarParte(abaAtual, parteAtual); }
    p.querySelectorAll('[data-cfg-grupo]').forEach(b => b.onclick = () => {
      const ls = b.parentNode.nextElementSibling, abrir = ls.hidden;
      ls.hidden = !abrir; delete ls.dataset.buscaAbriu; b.setAttribute('aria-expanded', String(abrir));
      const o = B7.pref.ler('cfg_grupos', {}) || {}; o[b.dataset.cfgGrupo] = abrir; B7.pref.gravar('cfg_grupos', o);
    });
    const btVoltar = p.querySelector('[data-cfg-voltar]');
    if (btVoltar) btVoltar.onclick = () => { location.hash = '#/config'; };
    const btVc = p.querySelector('[data-ver-como]');
    if (btVc) btVc.onclick = () => B7.PreviaUsuario.abrirSeletor();
    const btTour = p.querySelector('[data-refazer-tour]');
    if (btTour) btTour.onclick = () => { if (B7.Tour && B7.Tour.boasVindas) B7.Tour.boasVindas(); };
    p.querySelectorAll('[data-pf]').forEach(b => b.onclick = () => B7.Perfil.abrir(b.dataset.pf));
    const btSair = p.querySelector('[data-sair-config]');
    if (btSair) btSair.onclick = () => B7.Auth.sair();

    /* teleprompter: mesma preferência que o próprio teleprompter lê e grava */
    const gravarTp = (k, v) => {
      const o = B7.pref.ler('teleprompter', {}) || {};
      if (k === 'fonte' && !v) delete o.fonte; else o[k] = v;
      B7.pref.gravar('teleprompter', o);
    };
    /* IA: vale para todos — grava no banco (só administrador consegue) */
    const salvarIA = async (sw, v) => {
      const atual = Object.assign({ roteiros: true, linhas: true, chat: true }, B7.IA.remoto());
      atual[sw.dataset.chave.slice(3)] = v;
      try {
        await B7.DB.rpc('sistema_config_definir', { p_chave: 'ia', p_valor: { roteiros: atual.roteiros !== false, linhas: atual.linhas !== false, chat: atual.chat !== false } });
        B7.IA.definirRemoto(atual);
        B7.UI.toast(v ? 'Assistente ligado para a equipe.' : 'Assistente desligado para a equipe.');
      } catch (e) {
        sw.classList.toggle('on', !v); sw.setAttribute('aria-checked', String(!v));
        B7.UI.toast(e.message || 'Não foi possível salvar.');
      }
    };

    /* seletores: a pílula desliza até a opção escolhida */
    const moverPilula = (cx, anima) => {
      const on = cx.querySelector('button.on'), pill = cx.querySelector('.cfg-seg-pill');
      if (!on || !pill) return;
      if (!anima) pill.style.transition = 'none';
      pill.style.width = on.offsetWidth + 'px';
      /* zzz239: as seções no computador ficam em coluna — a pílula desce em vez de andar de lado */
      if (getComputedStyle(cx).flexDirection === 'column') {
        pill.style.height = on.offsetHeight + 'px';
        pill.style.transform = 'translate3d(0,' + on.offsetTop + 'px,0)';
      } else {
        pill.style.height = '';
        pill.style.transform = 'translate3d(' + on.offsetLeft + 'px,0,0)';
      }
      if (!anima) { pill.offsetWidth; pill.style.transition = ''; }
    };
    /* virar o celular ou redimensionar a janela troca o desenho das seções */
    const reposicionar = B7.UI.debounce ? B7.UI.debounce(() => p.querySelectorAll('.cfg-seg').forEach(x => moverPilula(x, false)), 120)
      : () => p.querySelectorAll('.cfg-seg').forEach(x => moverPilula(x, false));
    addEventListener('resize', reposicionar);
    if (B7.Rota && B7.Rota.aoSair) B7.Rota.aoSair(() => removeEventListener('resize', reposicionar));
    p.querySelectorAll('.cfg-seg').forEach(cx => {
      moverPilula(cx, false);
      cx.querySelectorAll('button').forEach(b => b.onclick = () => {
        if (b.classList.contains('on')) return;
        cx.querySelectorAll('button').forEach(x => { x.classList.remove('on'); x.setAttribute('aria-checked', 'false'); });
        b.classList.add('on'); b.setAttribute('aria-checked', 'true');
        moverPilula(cx, true);
        const g = cx.dataset.grupo, v = b.dataset.v;
        if (g === 'aba') {
          B7.pref.gravar('cfg_aba', v);
          cx.querySelectorAll('button').forEach(x => x.setAttribute('aria-selected', String(x === b)));
          p.querySelectorAll('[data-painel]').forEach(x => { x.hidden = x.dataset.painel !== v; });
          /* as pílulas das abas escondidas não tinham largura para medir */
          p.querySelectorAll('.cfg-seg').forEach(x => { if (x !== cx) moverPilula(x, false); });
        }
        if (g === 'parte') carregarHospede(cx.closest('[data-painel]').dataset.painel, v);
        if (g === 'cal_vista') B7.pref.gravar('calendario_vista', v);
        if (g === 'tp_fonte') gravarTp('fonte', Number(v) || 0);
        if (g === 'tp_contagem') gravarTp('contagem', Number(v) || 0);
        if (g === 'tema') {
          /* mesma função do menu da conta: um lugar só decide o tema */
          if (B7.definirTema) B7.definirTema(v === 'auto' ? 'sistema' : v);
        }
        if (g === 'desempenho' && B7.Desempenho) {
          B7.Desempenho.definir(v);
          const d = p.querySelector('#cfg-desemp-d'); if (d) d.textContent = descDesempenho();
        }
        if (g === 'densidade') {
          B7.aplicarDensidade(v);
          /* a densidade muda o tamanho das letras: a pílula se ajusta */
          requestAnimationFrame(() => p.querySelectorAll('.cfg-seg').forEach(x => moverPilula(x, false)));
        }
      });
    });
    const aoRedimensionar = () => p.querySelectorAll('.cfg-seg').forEach(x => moverPilula(x, false));
    window.addEventListener('resize', aoRedimensionar);
    B7.Rota.aoSair(() => window.removeEventListener('resize', aoRedimensionar));

    /* chaves: a linha inteira alterna; mesmas preferências de antes */
    const alternar = sw => {
      const v = !sw.classList.contains('on');
      sw.classList.toggle('on', v); sw.setAttribute('aria-checked', String(v));
      const pref = sw.dataset.chave;
      if (pref === 'sidebar') {
        document.body.classList.toggle('recolhida', v);
        B7.pref.gravar('sidebar_recolhida', v);
      }
      if (pref === 'abertura') B7.pref.gravar('abertura', v);
      if (pref === 'animacoes' && B7.Desempenho) {
        B7.Desempenho.definirAnimacoes(v);
        const d = p.querySelector('#cfg-anim-d'); if (d) d.textContent = descAnimacoes();
      }
      if (pref === 'som_abertura') B7.pref.gravar('som_abertura', v);
      if (pref === 'tp_espelho') gravarTp('espelho', v);
      if (pref === 'ia_roteiros' || pref === 'ia_linhas' || pref === 'ia_chat') salvarIA(sw, v);
    };
    p.querySelectorAll('.cfg-alterna').forEach(l => {
      const sw = l.querySelector('.cfg-sw');
      l.onclick = () => alternar(sw);
      sw.onkeydown = e => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); alternar(sw); } };
    });

    const va = p.querySelector('[data-ver-abertura]');
    if (va) va.onclick = () => { if (B7.reverAbertura) B7.reverAbertura(); };
    const ts = p.querySelector('[data-testar-som]');
    if (ts) ts.onclick = () => {
      if (B7.Notif && B7.Notif.tocarSom) B7.Notif.tocarSom();
    };
    const vc = p.querySelector('[data-ver-carregamento]');
    if (vc) vc.onclick = () => { if (B7.testarCarregamento) B7.testarCarregamento(); };
    const at = p.querySelector('[data-atalhos]'); if (at) at.onclick = () => B7.UI.atalhos();
    if (pode('banco')) desenharBanco();
    desenharAcesso();
    const ex = p.querySelector('[data-exportar]'); if (ex) ex.onclick = () => B7.Backup.exportar();

    /* ---- zzz71: o que entrou com as abas ---- */
    p.querySelectorAll('[data-sel]').forEach(sl => sl.onchange = () => {
      if (sl.dataset.sel === 'abertura_estilo') {
        B7.pref.gravar('abertura_estilo', sl.value);
        if (B7.Abertura) B7.Abertura.aplicar();
        /* zzz234: o "Testar abertura" é só do administrador; o aviso já oferece a prévia para todo mundo */
        B7.UI.toast(sl.value === 'padrao' ? 'Você segue a abertura padrão do sistema.' : 'Estilo da abertura guardado neste aparelho.',
          { tipo: 'ok', acao: 'Ver agora', aoClicar: () => { if (B7.reverAbertura) B7.reverAbertura(); } });
      }
      if (sl.dataset.sel === 'carregamento_estilo') {
        B7.pref.gravar('carregamento_estilo', sl.value);
        if (B7.Abertura) B7.Abertura.aplicar();
        B7.UI.toast(sl.value === 'padrao' ? 'Você segue o carregamento padrão do sistema.' : 'Tela de carregamento guardada neste aparelho.',
          { tipo: 'ok', acao: 'Ver agora', aoClicar: () => { if (B7.testarCarregamento) B7.testarCarregamento(); } });
      }
      if (sl.dataset.sel === 'inicio') { B7.pref.gravar('inicio', sl.value); B7.UI.toast('Tela inicial guardada neste aparelho.'); }
      /* zzz114: escolher já toca, para decidir pelo ouvido */
      if (sl.dataset.sel === 'som_notif') { B7.pref.gravar('som_notif', sl.value); if (B7.Notif && B7.Notif.tocarSom) B7.Notif.tocarSom(false, sl.value); }
    });
    p.querySelectorAll('[data-passo]').forEach(cx => cx.querySelectorAll('button').forEach(b => b.onclick = () => {
      const el = cx.querySelector('b');
      const v = Math.min(20, Math.max(1, (Number(el.textContent) || 7) + Number(b.dataset.d)));
      el.textContent = v; gravarTp('velocidade', v);
    }));
    const FILTROS = ['b7.calendario.v2', 'b7.kanban.filtros', 'b7.video.filtros', 'b7.design.filtros'];
    const limparFiltros = () => { try { FILTROS.forEach(k => sessionStorage.removeItem(k)); } catch (e) {} };
    const lf = p.querySelector('[data-limpar-filtros]');
    if (lf) lf.onclick = () => { limparFiltros(); B7.UI.toast('Filtros limpos.'); };
    const st = p.querySelector('[data-sair-todos]');
    if (st) st.onclick = () => B7.UI.confirmar({ titulo: 'Sair de todos os aparelhos?',
      texto: 'O B7 fecha aqui e em todo celular e computador onde esta conta estiver aberta. Será preciso entrar de novo em cada um.',
      rotulo: 'Sair de todos', perigo: true, aoConfirmar: () => B7.Auth.sair({ todos: true }) });
    const ba = p.querySelector('[data-buscar-atu]');
    if (ba) ba.onclick = async () => {
      const d = p.querySelector('#cfg-atu-d');
      if (d) d.textContent = 'procurando…';
      const r = B7.buscarAtualizacao ? await B7.buscarAtualizacao() : 'erro';
      if (d) d.textContent = r === 'nova' ? (B7.AppNativo && B7.AppNativo.ativo ? 'tem versão nova do app — toque em “Instalar”' : 'tem versão nova — toque em “Atualizar” no canto da tela')
        : r === 'atual' ? 'você já está na versão mais recente'
        : r === 'offline' ? 'sem internet agora' : 'não foi possível conferir agora';
    };
    const bt = p.querySelector('[data-atualizar-todos]');
    if (bt) bt.onclick = () => B7.UI.confirmar({ titulo: 'Atualizar o B7 de todo mundo?',
      texto: 'Quem estiver com o B7 aberto vê uma contagem de 10 segundos e a página recarrega sozinha na versão publicada. ' +
        'O que tem salvamento automático é salvo antes; um formulário pela metade pode perder o que foi digitado. Teleprompter aberto espera fechar.',
      rotulo: 'Atualizar todos', aoConfirmar: async () => {
        const d = p.querySelector('#cfg-todos-d');
        if (d) d.textContent = 'enviando o pedido…';
        const v = B7.versaoPublicada ? await B7.versaoPublicada() : null;
        if (!v) { if (d) d.textContent = 'não consegui ler a versão publicada — confira a internet e tente de novo'; return; }
        try {
          await B7.DB.rpc('sistema_config_definir', { p_chave: 'atualizacao', p_valor: { versao: v } });
          if (d) d.textContent = 'pedido enviado para a v' + v + ' — chega a cada pessoa em até 1 minuto';
          B7.UI.toast('Pedido enviado. Quem está com o B7 aberto atualiza em até 1 minuto.');
          /* se esta tela também está atrás, ela entra na contagem já */
          if (B7.buscarAtualizacao) B7.buscarAtualizacao();
        } catch (e) {
          if (d) d.textContent = 'não foi possível enviar o pedido';
          B7.UI.toast(e.message || 'Não foi possível enviar o pedido.');
        }
      } });
    const bi = p.querySelector('button[data-instalar]');
    if (bi) bi.onclick = async () => {
      const ev = B7.instalacao; if (!ev) return;
      try { ev.prompt(); await ev.userChoice; } catch (e) {}
      B7.instalacao = null;
      const d = p.querySelector('#cfg-inst-d'); if (d) d.textContent = 'se não instalou, use o menu do navegador';
    };
    const bw = p.querySelector('[data-baixar-windows]');
    if (bw) bw.onclick = () => B7.ConviteApp ? B7.ConviteApp.baixarWindows() : (location.href = 'https://github.com/branding7dados-lab/sistema-b7/releases/download/app-desktop/sistema-b7-instalador.exe');
    const bIc = p.querySelector('[data-icone-app]');
    if (bIc) bIc.onclick = () => escolherIconeApp();
    const bAnd = p.querySelector('[data-baixar-android]');
    if (bAnd) bAnd.onclick = () => { location.href = 'https://github.com/branding7dados-lab/sistema-b7/releases/latest/download/sistema-b7.apk'; B7.UI.toast('Baixando o app. Abra o arquivo quando terminar.'); };
    const btWin = p.querySelector('[data-win-atu]');
    if (btWin && window.B7Desktop && window.B7Desktop.procurarAtualizacao) {
      btWin.onclick = () => window.B7Desktop.procurarAtualizacao();
    }
    if (window.B7Desktop && window.B7Desktop.versao) {
      window.B7Desktop.versao().then(v => { const e = p.querySelector('#cfg-win-v'); if (e && v) e.textContent = 'v' + v; }).catch(() => {});
    }
    const la = p.querySelector('[data-limpar-aparelho]');
    if (la) la.onclick = () => B7.UI.confirmar({ titulo: 'Limpar os dados deste aparelho?',
      texto: 'Apaga a memória das telas, os arquivos do B7 guardados aqui e os filtros. Você continua na conta e nada muda no banco. A página recarrega em seguida.',
      rotulo: 'Limpar e recarregar', aoConfirmar: async () => {
        limparFiltros();
        try { if (B7.Memoria && B7.Memoria.limpar) B7.Memoria.limpar(); } catch (e) {}
        try { if (window.caches) { const ks = await caches.keys(); await Promise.all(ks.map(k => caches.delete(k))); } } catch (e) {}
        location.reload();
      } });
    /* ---- zzz136: sessões, uso da IA e configuração da TV ---- */
    const btSe = p.querySelector('[data-sessoes]'); if (btSe) btSe.onclick = () => B7.Sessoes.abrir();
    const btUi = p.querySelector('[data-uso-ia]'); if (btUi) btUi.onclick = () => B7.UsoIA.abrir();
    const btRs = p.querySelector('[data-resumo-semana]'); if (btRs) btRs.onclick = () => B7.ResumoAgencia.abrir();
    const btRd = p.querySelector('[data-redistribuir]'); if (btRd) btRd.onclick = () => B7.Redistribuicao.abrir();
    const btAp = p.querySelector('[data-aparencia]'); if (btAp) btAp.onclick = () => B7.Aparencia.abrir();
    const btAb = p.querySelector('[data-abertura-adm]'); if (btAb) btAb.onclick = () => B7.AberturaAdm.abrir();
    /* zzz163: bolinhas de cor — troca na hora */
    const pintarCores = () => {
      const atual = B7.Aparencia.paletaAtual(), d = p.querySelector('[data-ap-eu-d]');
      p.querySelectorAll('.cfg-cor').forEach(b => { const on = b.dataset.cor === atual; b.classList.toggle('on', on); b.setAttribute('aria-checked', String(on)); });
      if (d) d.textContent = B7.Aparencia.resumoPessoal();
      const pe = p.querySelector('.cfg-cores-pe > :first-child');
      if (pe) pe.outerHTML = B7.Aparencia.pessoal() ? '<button type="button" class="cfg-cor-link" data-cor-equipe>Usar a da equipe</button>' : '<span class="cfg-cor-nota">Igual à da equipe</span>';
      const eq = p.querySelector('[data-cor-equipe]'); if (eq) eq.onclick = () => { B7.Aparencia.escolherRapido('equipe'); pintarCores(); };
    };
    p.querySelectorAll('.cfg-cor').forEach(b => b.onclick = () => { B7.Aparencia.escolherRapido(b.dataset.cor); pintarCores(); });
    if (B7.Aparencia && p.querySelector('.cfg-cores')) pintarCores();

    /* zzz163/zzz240: procurar um ajuste — mostra as linhas que batem, de todas as seções */
    const campoQ = p.querySelector('#cfg-q');
    if (campoQ) {
      const sem = t => String(t || '').toLowerCase().normalize('NFD').replace(/[\u0300-\u036f]/g, '');
      const tela = p.querySelector('.cfg-tela'), nada = p.querySelector('.cfg-nada');
      const procurar = () => {
        const q = sem(campoQ.value.trim());
        tela.classList.toggle('cfg-procurando', !!q);
        let achou = 0;
        p.querySelectorAll('[data-painel]').forEach(pn => {
          let noPainel = 0;
          pn.querySelectorAll('.cfg-g, .cfg-destaque').forEach(g => {
            const tituloBate = q && sem((g.querySelector('.cfg-g-t') || {}).textContent).includes(q);
            let visiveis = 0;
            g.querySelectorAll('.cfg-l').forEach(l => {
              const ok = !q || tituloBate || sem(l.textContent).includes(q) || sem(l.dataset.grupoT).includes(q);
              l.hidden = !ok; const ab = l.nextElementSibling;
              if (ab && ab.classList.contains('cfg-l-abaixo')) ab.hidden = !ok;
              if (l.parentNode.classList.contains('cfg-dest')) l.parentNode.hidden = !ok;
              if (ok) visiveis++;
            });
            /* zzz245: cartão do perfil (sem linhas): vale o texto dele */
            if (!g.querySelector('.cfg-l') && q && sem(g.textContent).includes(q)) visiveis = 1;
            g.hidden = !!q && !visiveis; noPainel += visiveis;
          });
          /* "Mais opções" abre sozinho onde há resultado e fecha de novo sem termo */
          pn.querySelectorAll('.cfg-mais').forEach(m => {
            const tem = !!m.querySelector('.cfg-g:not([hidden])');
            m.hidden = !!q && !tem;
            if (q && tem && !m.open) { m.open = true; m.dataset.buscaAbriu = '1'; }
            else if (!q && m.dataset.buscaAbriu) { m.open = false; delete m.dataset.buscaAbriu; }
          });
          pn.hidden = q ? !noPainel : pn.dataset.painel !== novoId(B7.pref.ler('cfg_aba', '') || abaAtual);
          achou += noPainel;
        });
        if (nada) nada.hidden = !q || !!achou;
        /* grupo fechado da lista abre enquanto há termo */
        p.querySelectorAll('.cfg-nav-lista').forEach(ls => {
          const gb = ls.previousElementSibling && ls.previousElementSibling.querySelector('[data-cfg-grupo]');
          if (q && ls.hidden) { ls.hidden = false; ls.dataset.buscaAbriu = '1'; }
          else if (!q && ls.dataset.buscaAbriu) { ls.hidden = true; delete ls.dataset.buscaAbriu; }
          else return;
          if (gb) gb.setAttribute('aria-expanded', String(!ls.hidden));
        });
        requestAnimationFrame(() => p.querySelectorAll('[data-painel]:not([hidden]) .cfg-seg').forEach(x => moverPilula(x, false)));
      };
      campoQ.addEventListener('input', procurar);
      campoQ.addEventListener('keydown', e => { if (e.key === 'Escape' && campoQ.value) { e.stopPropagation(); campoQ.value = ''; procurar(); } });
    }
    const btSa = p.querySelector('[data-saude]'); if (btSa) btSa.onclick = () => B7.Saude.abrir();
    const btMe = p.querySelector('[data-medico]'); if (btMe) btMe.onclick = () => B7.Medico.abrir();
    const btCo = p.querySelector('[data-comunicado]'); if (btCo) btCo.onclick = () => B7.Comunicado.abrir();
    const btTv = p.querySelector('[data-tv-config]'); if (btTv) btTv.onclick = () => B7.TV.configurar();

    /* ---- zzz130: manutenção e novidades ---- */
    const btMn = p.querySelector('[data-manutencao]');
    if (btMn) { btMn.onclick = () => B7.Manutencao.abrirGerenciar(() => {}); B7.Manutencao.conferir(); }
    const btNv = p.querySelector('[data-novidades]');
    if (btNv) btNv.onclick = () => { B7.Novidades.abrir(); };
    const btNvA = p.querySelector('[data-novidades-adm]');
    if (btNvA) btNvA.onclick = () => B7.Novidades.abrirPublicar(() => { if (location.hash.indexOf('#/config') === 0) abrirConfig(); });

    /* ---- 4.92.0: módulos da agência ---- */
    const caixaMod = p.querySelector('[data-modulos]');
    const ligarModulos = () => caixaMod && caixaMod.querySelectorAll('[data-modulo]').forEach(l => {
      const sw = l.querySelector('.cfg-sw');
      l.onclick = () => alternarModulo(l.dataset.modulo);
      if (sw) sw.onkeydown = e => { if (e.key === ' ' || e.key === 'Enter') { e.preventDefault(); alternarModulo(l.dataset.modulo); } };
    });
    const redesenharModulos = () => { if (caixaMod) { caixaMod.innerHTML = linhasModulos(); ligarModulos(); } };
    async function alternarModulo(id) {
      const P = B7.Perm, mod = P.MODULOS.find(m => m.id === id), x = MODULO_INFO[id] || {};
      if (!mod) return;
      if (P.desligado(id)) {
        try { await P.desligarModulo(id, false); B7.UI.toast(mod.rotulo + ' religado para toda a equipe.'); }
        catch (e) { B7.UI.toast((e && e.message) || 'Não foi possível religar.', { tipo: 'erro' }); }
        return redesenharModulos();
      }
      const m = B7.UI.modal('<h3>Desligar ' + esc(mod.rotulo) + ' para toda a equipe?</h3>' +
        '<p class="sub">Some do menu, da busca, do “Criar” e dos botões de todas as telas, para toda a equipe, você inclusive. ' +
        'Quem abrir o endereço direto vê um aviso. Nada é apagado: religar devolve tudo como estava.</p>' +
        (x.aviso ? '<p class="sub">' + esc(x.aviso) + '</p>' : '') +
        '<label class="rot" for="mod-motivo">MOTIVO <span class="leve">— opcional, a equipe vê no aviso</span></label>' +
        '<input class="campo" id="mod-motivo" maxlength="140" placeholder="Ex.: pausado até dezembro" data-foco>' +
        '<div class="acoes"><button class="b" data-fecha>Cancelar</button><button class="b pri" data-ok>Desligar</button></div>', { extra: 'mod-janela' });
      const ok = m.querySelector('[data-ok]');
      ok.onclick = async () => {
        ok.disabled = true;
        try {
          await P.desligarModulo(id, true, m.querySelector('#mod-motivo').value.trim());
          m.fechar(); B7.UI.toast(mod.rotulo + ' desligado para toda a equipe.'); redesenharModulos();
        } catch (e) { ok.disabled = false; B7.UI.toast((e && e.message) || 'Não foi possível desligar.', { tipo: 'erro' }); }
      };
    }
    ligarModulos();
    /* a lista do aparelho pode estar velha: confere no banco e redesenha */
    if (caixaMod) B7.Perm.sincronizarDesligados().then(redesenharModulos).catch(() => {});

    /* ---- zzz129: liga/desliga de recursos ---- */
    p.querySelectorAll('[data-recurso]').forEach(bt => bt.onclick = () => {
      const R = B7.Recursos, id = bt.dataset.recurso, def = R.LISTA.find(x => x.id === id), atual = R.regra(id);
      const eu = B7.Auth.usuario().id;
      /* "só uma pessoa" que não sou eu: mantém quem estava se nada mudar */
      const modoAtual = atual.modo === 'eu' && atual.pessoa !== eu ? 'outra' : (atual.modo || 'todos');
      const op = (v, t, s) => '<label class="cfg-rec-op"><input type="radio" name="cfg-rec" value="' + v + '"' + (modoAtual === v ? ' checked' : '') + '>' +
        '<span><b>' + t + '</b><small>' + s + '</small></span></label>';
      const m = B7.UI.modal('<h3>' + esc(def.nome) + '</h3><p class="sub">' + esc(def.d) + '. Escolha para quem aparece.</p>' +
        '<div class="cfg-rec-ops" role="radiogroup">' +
          op('todos', 'Todos', 'toda a equipe que já tem acesso à tela') +
          op('eu', 'Só você', 'ninguém mais vê; para testar antes') +
          (modoAtual === 'outra' ? op('outra', 'Só uma pessoa (outro administrador escolheu)', 'fica como está') : '') +
          op('funcoes', 'Administradores e funções', 'administradores sempre; marque quem mais') +
          '<div class="cfg-rec-fs" id="cfg-rec-fs">' + R.FUNCOES.map(f => '<label><input type="checkbox" value="' + f[0] + '"' +
            ((atual.funcoes || []).includes(f[0]) ? ' checked' : '') + '><span>' + f[1] + '</span></label>').join('') + '</div>' +
          op('desligado', 'Desligado', 'ninguém vê, nem você') +
        '</div>' +
        '<div class="acoes"><button type="button" class="b contorno" data-fecha>Cancelar</button><button type="button" class="b pri" id="cfg-rec-ok">Salvar</button></div>');
      const fs = m.querySelector('#cfg-rec-fs');
      const marcar = () => { fs.hidden = m.querySelector('input[name="cfg-rec"]:checked').value !== 'funcoes'; };
      m.querySelectorAll('input[name="cfg-rec"]').forEach(x => x.onchange = marcar); marcar();
      m.querySelectorAll('[data-fecha]').forEach(x => x.onclick = m.fechar);
      const ok = m.querySelector('#cfg-rec-ok');
      ok.onclick = async () => {
        const modo = m.querySelector('input[name="cfg-rec"]:checked').value;
        const regra = modo === 'outra' ? atual : modo === 'eu' ? { modo: 'eu', pessoa: eu }
          : modo === 'funcoes' ? { modo: 'funcoes', funcoes: [...fs.querySelectorAll('input:checked')].map(x => x.value) } : { modo };
        ok.disabled = true; ok.textContent = 'Salvando…';
        try {
          await R.definir(id, regra);
          m.fechar();
          B7.UI.toast('Guardado. A equipe recebe ao reabrir o B7.');
          abrirConfig();
        } catch (e) {
          ok.disabled = false; ok.textContent = 'Salvar';
          B7.UI.toast((e && e.message) || 'Não foi possível salvar.', { tipo: 'erro' });
        }
      };
    });

    /* ---- zzz129: textos padrão ---- */
    const btTextos = p.querySelector('[data-textos]');
    if (btTextos) btTextos.onclick = () => {
      const T = B7.Textos;
      let grupoAtual = '';
      const m = B7.UI.modal('<h3>Textos padrão</h3>' +
        '<p class="sub">As palavras entre chaves, como <code>{titulo}</code>, são trocadas pelo dado de verdade na hora de usar. Campo vazio volta ao padrão do B7.</p>' +
        '<div class="cfg-tx-lista">' + T.LISTA.map(t => {
          const cab = t.grupo !== grupoAtual ? '<h4 class="cfg-tx-g">' + esc(t.grupo) + '</h4>' : ''; grupoAtual = t.grupo;
          return cab + '<div class="cfg-tx" data-tx="' + t.id + '"><label for="cfg-tx-' + t.id + '"><b>' + esc(t.nome) + '</b><small>' + esc(t.onde) + '</small></label>' +
            '<textarea class="campo" id="cfg-tx-' + t.id + '" rows="3" maxlength="' + T.LIMITE + '">' + esc(T.modelo(t.id)) + '</textarea>' +
            '<div class="cfg-tx-pe"><span>' + (t.vars.length ? 'Pode usar: ' + t.vars.map(v => '<code>{' + v + '}</code>').join(' ') : 'Texto fixo, sem palavras entre chaves.') + '</span>' +
            '<button type="button" class="cfg-tx-padrao" data-padrao="' + t.id + '">Voltar ao padrão</button></div>' +
            '<p class="cfg-tx-aviso" hidden></p></div>';
        }).join('') + '</div>' +
        '<div class="acoes"><button type="button" class="b contorno" data-fecha>Cancelar</button><button type="button" class="b pri" id="cfg-tx-ok">Salvar textos</button></div>',
        { larga: true });
      const padraoDe = id => T.LISTA.find(x => x.id === id).padrao;
      /* avisa (sem impedir) quando falta uma palavra que o padrão usa ou sobra uma que não existe */
      const conferir = t => {
        const cx = m.querySelector('[data-tx="' + t.id + '"]'), v = cx.querySelector('textarea').value, av = cx.querySelector('.cfg-tx-aviso');
        const usadas = (v.match(/\{[a-z_]+\}/g) || []).map(x => x.slice(1, -1));
        const sobra = usadas.filter(x => !t.vars.includes(x)), falta = v.trim() ? t.vars.filter(x => !usadas.includes(x)) : [];
        const msg = [sobra.length ? 'Não existe: ' + sobra.map(x => '{' + x + '}').join(', ') + ' — vai aparecer assim mesmo no texto.' : '',
                     falta.length ? 'Sem ' + falta.map(x => '{' + x + '}').join(', ') + ': esse dado não vai aparecer.' : ''].filter(Boolean).join(' ');
        av.textContent = msg; av.hidden = !msg;
      };
      T.LISTA.forEach(t => { const ta = m.querySelector('#cfg-tx-' + t.id); ta.oninput = () => conferir(t); conferir(t); });
      m.querySelectorAll('[data-padrao]').forEach(b => b.onclick = () => {
        const t = T.LISTA.find(x => x.id === b.dataset.padrao); m.querySelector('#cfg-tx-' + t.id).value = padraoDe(t.id); conferir(t);
      });
      m.querySelectorAll('[data-fecha]').forEach(x => x.onclick = m.fechar);
      const ok = m.querySelector('#cfg-tx-ok');
      ok.onclick = async () => {
        const novos = {}; T.LISTA.forEach(t => { novos[t.id] = m.querySelector('#cfg-tx-' + t.id).value; });
        ok.disabled = true; ok.textContent = 'Salvando…';
        try {
          await T.gravar(novos);
          m.fechar();
          B7.UI.toast('Textos guardados. A equipe e o Portal recebem ao reabrir o B7.');
          abrirConfig();
        } catch (e) {
          ok.disabled = false; ok.textContent = 'Salvar textos';
          B7.UI.toast((e && e.message) || 'Não foi possível salvar.', { tipo: 'erro' });
        }
      };
    };

    const cg = p.querySelector('#cfg-google');
    if (cg) (async () => {
      let stG = null;
      try { stG = await B7.DB.statusConexaoCalendario(); } catch (e) {}
      if (!cg.isConnected) return;
      const con = !!(stG && stG.conectado);
      cg.innerHTML = L({ ic: 'google', tom: 'azul', t: 'Google Agenda', botao: true, attrs: ' data-google',
        d: con ? esc(stG.conta_email || 'conta conectada') + (stG.ultima_sincronizacao && B7.UI.quando ? ' · sincronizado ' + esc(B7.UI.quando(stG.ultima_sincronizacao)) : '')
          : stG ? 'nenhuma conta conectada — abrir para conectar' : 'não foi possível verificar agora',
        dir: '<span class="cfg-valor' + (con ? ' ok' : '') + '">' + (con ? 'Conectado' : 'Conectar') + '</span>' });
      cg.querySelector('[data-google]').onclick = () => {
        /* o Calendário abre já com as configurações da conexão na frente */
        try { sessionStorage.setItem('b7.cal.cfg', '1'); } catch (e) {}
        location.hash = '#/calendario';
      };
    })();
    const im = p.querySelector('[data-importar]'); if (im) im.onclick = () => B7.Backup.importar();
  }


  /* ============================ ARQUIVO, LIXEIRA, FIXADOS E ATIVIDADE */
  async function arquivarGravacao(id, arquivar) {
    try {
      await B7.Save.acao(() => B7.DB.arquivar(id, arquivar));
      B7.DB.registrar({ tipo: arquivar ? 'arquivar' : 'restaurar', entidade: 'gravacao', id: id,
        texto: arquivar ? 'Gravação arquivada' : 'Gravação restaurada do arquivo' });
      B7.UI.toast(arquivar ? 'Gravação arquivada' : 'Gravação restaurada', {
        acao: 'Desfazer',
        aoClicar: async () => {
          await B7.Save.acao(() => B7.DB.arquivar(id, !arquivar));
          B7.Rota.recarregar();
        }
      });
      if (location.hash.startsWith('#/gravacao/')) location.hash = '#/';
      else B7.Rota.recarregar();
    } catch (e) {}
  }

  /* excluir agora manda para a lixeira; o registro continua no banco */
  async function paraLixeira(tabela, id, rotulo, jaConfirmado) {
    /* 4.13.1: gravação e roteiro só vão para a lixeira com o nome digitado */
    if (!jaConfirmado && (tabela === 'gravacoes' || tabela === 'roteiros')) {
      const ok = await B7.UI.confirmar({ titulo: 'Mandar para a lixeira?', texto: '“' + rotulo + '” sai da lista. Dá para restaurar pela Lixeira.',
        rotulo: 'Mandar para a lixeira', perigo: true, digitar: rotulo });
      if (!ok) return;
    }
    try {
      await B7.Save.acao(() => B7.DB.paraLixeira(tabela, id));
      B7.DB.registrar({ tipo: 'lixeira', entidade: tabela, id: id, texto: rotulo + ' movido para a lixeira' });
      B7.UI.toast('Movido para a lixeira', {
        acao: 'Desfazer',
        aoClicar: async () => {
          await B7.Save.acao(() => B7.DB.restaurar_(tabela, id), 'Restaurado');
          B7.Rota.recarregar();
        }
      });
      if (location.hash.startsWith('#/gravacao/')) location.hash = '#/';
      else B7.Rota.recarregar();
    } catch (e) {}
  }

  async function abrirLixeira() {
    marcarNav('#/lixeira');
    B7.Rota.titulo(['Lixeira']);
    esqueleto('lista', { n: 5 });
    let dados;
    try { dados = await B7.DB.lixeira(); } catch (e) { return erro(e, 'abrirLixeira'); }
    /* zzz275: demandas apagadas (vídeo, design, produção) — só restaurar; o banco guarda */
    const demandasApagadas = await B7.DB.rpc('demandas_lixeira', {}).catch(() => []) || [];
    const TIPO_DEM = { video: 'Edição de vídeo', design: 'Design', kanban: 'Produção' };

    const itens = []
      .concat(dados.gravacoes.map(g => ({ tabela: 'gravacoes', id: g.id, nome: g.nome,
        tipo: 'Gravação', cliente: g.cliente_nome, quando: g.deleted_at })))
      .concat(dados.roteiros.map(r => ({ tabela: 'roteiros', id: r.id, nome: r.titulo || 'Sem título',
        tipo: 'Roteiro', cliente: '', quando: r.deleted_at })))
      .concat(dados.clientes.map(c => ({ tabela: 'clientes', id: c.id, nome: c.nome,
        tipo: 'Cliente', cliente: '', quando: c.deleted_at })))
      .concat(demandasApagadas.map(d => ({ tabela: 'demanda-' + d.tipo, id: d.id, nome: d.nome || 'Sem título',
        tipo: TIPO_DEM[d.tipo] || 'Demanda', cliente: d.cliente || '', quando: d.quando, soRestaurar: true })))
      .sort((a, b) => String(b.quando).localeCompare(String(a.quando)));

    /* Espectro (quadro Lixeira): rótulo "Só administração" + título 42; o aviso num cartão com ícone;
       a tabela Item · Tipo · Cliente · Excluído · ações. Mesmos data-restaurar / data-apagar. */
    const avArq = n => B7.UI.avatarCliente(n, null, 'pjx-av pjx-tom-' + (B7.UI.tomDoNome ? B7.UI.tomDoNome(n) : 0));
    painel().innerHTML = '<div class="conteudo entra pjx pjx-arq">' +
      '<div class="cab-conteudo pjx-cab"><div class="pjx-tit"><p class="v4-sobre">Só administração · ' + itens.length + (itens.length === 1 ? ' item' : ' itens') + '</p><h1>Lixeira</h1></div></div>' +
      '<div class="pjx-aviso"><svg viewBox="0 0 24 24" aria-hidden="true"><circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 2"/></svg>' +
        '<p>Nada aqui foi apagado do banco. Restaure quando quiser — ou exclua em definitivo, que aí não tem volta.</p></div>' +
      (itens.length ? '<div class="pjx-tabela lx-lista"><div class="pjx-tcab" aria-hidden="true"><span>Item</span><span>Tipo</span><span>Cliente</span><span>Excluído</span><span></span></div>' + itens.map(i =>
        '<div class="pjx-linha lx-item">' +
          '<span class="pjx-cel pjx-nome"><b>' + esc(i.nome) + '</b></span>' +
          '<span class="pjx-cel"><span class="pjx-chip pjx-c-neutro"><i aria-hidden="true"></i>' + esc(i.tipo) + '</span></span>' +
          '<span class="pjx-cel pjx-cli">' + (i.cliente ? avArq(i.cliente) + '<span>' + esc(i.cliente) + '</span>' : '<span class="pjx-data">—</span>') + '</span>' +
          '<span class="pjx-cel pjx-data">' + B7.UI.quando(i.quando) + '</span>' +
          '<span class="pjx-cel pjx-acoes"><button class="b fina contorno" data-restaurar="' + esc(i.tabela) + ':' + esc(i.id) + '">Restaurar</button>' +
          (i.soRestaurar ? '' : '<button class="b fina perigo" data-apagar="' + esc(i.tabela) + ':' + esc(i.id) + '" ' +
            'data-nome="' + esc(i.nome) + '">Excluir</button>') + '</span>' +
        '</div>').join('') + '</div>'
        : estadoB7(IC.gravacoes, 'A lixeira está vazia.',
                   'O que você excluir aparece aqui antes de sumir de vez.')) +
      '</div>';

    ligar();
    painel().querySelectorAll('[data-restaurar]').forEach(b => b.onclick = async () => {
      const [tabela, id] = b.dataset.restaurar.split(':');
      try {
        if (tabela.startsWith('demanda-')) {
          await B7.Save.acao(() => B7.DB.rpc('demandas_restaurar', { p_tipo: tabela.slice(8), p_ids: [id] }), 'Restaurado');
          return abrirLixeira();
        }
        await B7.Save.acao(() => B7.DB.restaurar_(tabela, id), 'Restaurado');
        B7.DB.registrar({ tipo: 'restaurar', entidade: tabela, id: id, texto: 'Restaurado da lixeira' });
        abrirLixeira();
      } catch (e) {}
    });
    painel().querySelectorAll('[data-apagar]').forEach(b => b.onclick = () => {
      const [tabela, id] = b.dataset.apagar.split(':');
      B7.UI.confirmar({
        titulo: 'Excluir permanentemente?',
        texto: '“' + b.dataset.nome + '” será apagado do banco junto com tudo que depende dele. ' +
               'Esta ação não pode ser desfeita.',
        rotulo: 'Excluir para sempre', perigo: true, digitar: b.dataset.nome || 'excluir',
        aoConfirmar: async () => {
          try {
            await B7.Save.acao(() => B7.DB.excluirDefinitivo(tabela, id), 'Excluído permanentemente');
            abrirLixeira();
          } catch (e) {}
        }
      });
    });
  }

  async function abrirArquivados() {
    marcarNav('#/arquivados');
    B7.Rota.titulo(['Arquivados']);
    esqueleto('cards', { n: 4 });
    let gravacoes;
    try { gravacoes = await B7.DB.listarGravacoes(null, { somenteArquivadas: true }); }
    catch (e) { return erro(e, 'abrirArquivados'); }

    /* Espectro (quadro Arquivados): rótulo "Guardados sem prazo" + título 42; tabela Item · Tipo · Cliente ·
       Arquivado em · Restaurar. A linha abre a gravação (data-gravacao); "Restaurar" desarquiva (data-arquivar). */
    const avArq = n => B7.UI.avatarCliente(n, null, 'pjx-av pjx-tom-' + (B7.UI.tomDoNome ? B7.UI.tomDoNome(n) : 0));
    const dCurta = d => { const s = String(d || '').slice(0, 10); return s ? s.slice(8, 10) + '/' + s.slice(5, 7) + (s.slice(0, 4) === String(new Date().getFullYear()) ? '' : '/' + s.slice(2, 4)) : '—'; };
    painel().innerHTML = '<div class="conteudo entra pjx pjx-arq">' +
      '<div class="cab-conteudo pjx-cab"><div class="pjx-tit"><p class="v4-sobre">Guardados sem prazo · ' + gravacoes.length + (gravacoes.length === 1 ? ' item' : ' itens') + '</p><h1>Arquivados</h1></div></div>' +
      (gravacoes.length ? '<div class="pjx-tabela"><div class="pjx-tcab" aria-hidden="true"><span>Item</span><span>Tipo</span><span>Cliente</span><span>Arquivado em</span><span></span></div>' +
        gravacoes.map(g => '<div class="pjx-linha" data-gravacao="' + esc(g.id) + '" tabindex="0" role="link">' +
          '<span class="pjx-cel pjx-nome"><b>' + esc(g.nome) + '</b></span>' +
          '<span class="pjx-cel"><span class="pjx-chip pjx-c-neutro"><i aria-hidden="true"></i>Gravação</span></span>' +
          '<span class="pjx-cel pjx-cli">' + (g.cliente_nome ? avArq(g.cliente_nome) + '<span>' + esc(g.cliente_nome) + '</span>' : '<span class="pjx-data">—</span>') + '</span>' +
          '<span class="pjx-cel pjx-data">' + esc(dCurta(g.archived_at)) + '</span>' +
          '<span class="pjx-cel pjx-acoes"><button class="b fina contorno" data-arquivar="' + esc(g.id) + '" data-arq="1">Restaurar</button></span>' +
        '</div>').join('') + '</div>'
        : estadoB7(IC.gravacoes, 'Nenhuma gravação arquivada.',
                   'Arquive o que já saiu do ar para limpar as listas sem perder nada.')) +
      '</div>';
    ligar();
  }

  /* ------------------------------------------- atividade (timeline) */
  function timeline(lista) {
    if (!lista.length) return '<div class="vazio" style="padding:26px"><b>Nenhuma atividade recente.</b></div>';
    const hora = iso => new Date(iso).toLocaleTimeString('pt-BR', { hour: '2-digit', minute: '2-digit' });
    /* rótulo do que aconteceu, para não depender só da frase gravada */
    const ROTULO = { linha: 'LINHA EDITORIAL', conteudo: 'CONTEÚDO', onboarding: 'ONBOARDING',
                     pilar: 'PILAR', gravacao: 'GRAVAÇÃO', roteiro: 'ROTEIRO', cliente: 'CLIENTE' };
    const destino = a => {
      if (a.entity_type === 'linha' && a.entity_id) return '#/linha/' + a.entity_id;
      if (a.entity_type === 'conteudo' && a.client_id) return '#/cliente/' + a.client_id + '/linhas';
      /* onboarding saiu do produto (02/10): o registro antigo continua no
         histórico com o rótulo, e leva para o cliente */
      if (a.recording_id) return '#/gravacao/' + a.recording_id;
      if (a.client_id) return '#/cliente/' + a.client_id;
      return '';
    };
    return '<div class="linha-tempo">' + lista.map(a => {
      const ir = destino(a);
      return '<div class="tl-item' + (ir ? ' clicavel' : '') + '"' +
        (ir ? ' data-ir="' + esc(ir) + '"' : '') + '><div class="tl-pt"></div>' +
        '<div class="tl-tx"><small>' + hora(a.created_at) + ' · ' + B7.UI.quando(a.created_at) +
        (ROTULO[a.entity_type] ? ' · ' + ROTULO[a.entity_type] : '') + '</small>' +
        '<b>' + esc(a.description || a.action_type) + '</b></div></div>';
    }).join('') + '</div>';
  }

  /* ---- apoio para a Central de Conteúdo ---- */
  function trilhaCliente(cliente, atual) {
    return '<div class="trilha-nav"><button data-ir="#/">Início</button><span>/</span>' +
      '<button data-ir="#/clientes">Clientes</button><span>/</span>' +
      '<button data-ir="#/cliente/' + esc(cliente.id) + '">' + esc(cliente.nome) + '</button>' +
      '<span>/</span><b>' + esc(atual) + '</b></div>';
  }
  function erroConteudo(e, clienteId) {
    console.error(e);
    painel().innerHTML = '<div class="conteudo entra">' + estadoB7(IC.gravacoes,
      'Não foi possível carregar esta área.',
      'Se você acabou de atualizar o sistema, rode o migration_vcontent.sql no Supabase.',
      '<button class="b pri" onclick="location.reload()">Tentar novamente</button>' +
      '<button class="b contorno" onclick="location.hash=\'#/cliente/' + esc(clienteId) + '\'">Voltar ao cliente</button>') +
      '</div>';
  }

  /* ====================================================== interações */
  function marcarNav(rota) {
    document.querySelectorAll('.nav a').forEach(a => a.classList.toggle('on', a.dataset.ir === rota));
    if (B7.moverTrilha) B7.moverTrilha();
    /* sanfona da barra: abre o grupo da tela atual */
    if (B7.Nav && B7.Nav.sincronizar) B7.Nav.sincronizar(false);
    /* o topo acompanha: contexto no celular e a ordem/estilo do "Criar" */
    if (B7.Topo) B7.Topo.contexto();
  }

  function ligar() {
    const p = painel();
    /* dentro do hub do cliente, a gravação sabe voltar para ele */
    const naCli = !!p.querySelector('.cli-shell');
    p.querySelectorAll('[data-gravacao]').forEach(el => {
      const abrir = () => {
        const r = el.dataset.roteiro;
        location.hash = '#/gravacao/' + el.dataset.gravacao + (r ? '?roteiro=' + r : naCli ? '?de=cliente' : '');
      };
      el.onclick = ev => { if (!ev.target.closest('.menu')) abrir(); };
      /* cards focáveis abrem com Enter, como um link */
      if (el.getAttribute('tabindex') === '0') el.onkeydown = ev => { if (ev.key === 'Enter') abrir(); };
    });
    p.querySelectorAll('[data-cliente]').forEach(el => {
      el.onclick = ev => {
        if (ev.target.closest('button')) return;
        location.hash = '#/cliente/' + el.dataset.cliente;
      };
      if (el.classList.contains('cl2-card')) el.onkeydown = ev => { if (ev.key === 'Enter' && ev.target === el) location.hash = '#/cliente/' + el.dataset.cliente; };
    });
    p.querySelectorAll('[data-ir]').forEach(el => el.onclick = () => location.hash = el.dataset.ir);
    /* "Ver todas/todos" da visão geral: vai para a seção, com endereço */
    p.querySelectorAll('[data-aba-cli]').forEach(b => b.onclick = () => {
      const cli = location.hash.split('?')[0].split('/')[2];
      if (cli) location.hash = hrefSecao(cli, b.dataset.abaCli);
    });
    p.querySelectorAll('[data-nova-gravacao]').forEach(b => b.onclick = ev => {
      ev.stopPropagation();
      modalNovaGravacao(b.dataset.novaGravacao || undefined);
    });
    p.querySelectorAll('[data-n7-todos]').forEach(b => b.onclick = () => B7.N7Puxar.todos(() => { esquecerSecoes(); B7.Rota.recarregar(); }));
    p.querySelectorAll('[data-novo-cliente]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); modalNovoCliente();
    });
    p.querySelectorAll('[data-dup]').forEach(b => b.onclick = ev => { ev.stopPropagation(); duplicarGravacao(b.dataset.dup); });
    p.querySelectorAll('[data-excluir]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); excluirGravacao(b.dataset.excluir, b.dataset.nome);
    });
    p.querySelectorAll('[data-arquivar]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); arquivarGravacao(b.dataset.arquivar, b.dataset.arq !== '1');
    });
    p.querySelectorAll('[data-fixar-grav]').forEach(b => b.onclick = async ev => {
      ev.stopPropagation();
      const fixado = b.dataset.fixado === '1';
      try {
        await B7.Save.acao(() => B7.DB.fixar('gravacoes', b.dataset.fixarGrav, !fixado),
          fixado ? 'Removido dos fixados' : 'Adicionado aos fixados');
        B7.Rota.recarregar();
      } catch (e) {}
    });
    p.querySelectorAll('[data-abrir-cli]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); location.hash = '#/cliente/' + b.dataset.abrirCli;
    });
    p.querySelectorAll('[data-editar-cli]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); modalEditarCliente(b.dataset.editarCli);
    });
    p.querySelectorAll('[data-excluir-cli]').forEach(b => b.onclick = ev => {
      ev.stopPropagation(); excluirCliente(b.dataset.excluirCli);
    });
    p.querySelectorAll('[data-desativar-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); if (B7.UI.fecharMenus) B7.UI.fecharMenus(); desativarCliente(b.dataset.desativarCli); });
    p.querySelectorAll('[data-reativar-cli]').forEach(b => b.onclick = ev => { ev.stopPropagation(); if (B7.UI.fecharMenus) B7.UI.fecharMenus(); reativarCliente(b.dataset.reativarCli); });
    p.querySelectorAll('[data-imprimir]').forEach(b => b.onclick = ev => {
      ev.stopPropagation();
      location.hash = '#/gravacao/' + b.dataset.imprimir + '?imprimir=1';
    });
    p.querySelectorAll('[data-fixar]').forEach(b => b.onclick = async ev => {
      ev.stopPropagation();
      const fixado = b.dataset.fixado === '1';
      try {
        await B7.Save.acao(() => B7.DB.fixarCliente(b.dataset.fixar, !fixado),
          fixado ? 'Cliente desafixado' : 'Cliente fixado no topo');
        B7.Rota.recarregar();
      } catch (e) {}
    });
    ligarPrevia(p);
    B7.UI.ligarMenus(p);
    ligarSpotlight(p);
  }


  /* ============================================ upload de logo (reuso)
     Monta a área de logo do modal e devolve um objeto com o estado atual.
     A imagem só sobe para o Storage na hora de salvar — assim, cancelar
     não deixa arquivo perdido no bucket. */
  /* SVG ficou de fora (03/10, segurança): pode carregar script, e o bucket
     de logos é público. O banco também recusa. */
  const TIPOS_OK = ['image/png', 'image/jpeg', 'image/webp'];
  const LIMITE_MB = 2;

  function campoLogo(logoAtual) {
    const semLogo = '<span class="vazia"><svg viewBox="0 0 24 24" fill="none" stroke="currentColor" ' +
      'stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round">' +
      '<rect x="3" y="4" width="18" height="16" rx="2.5"/><circle cx="8.5" cy="9.5" r="1.6"/>' +
      '<path d="M21 16l-5-5-4.5 5-2-2L3 19"/></svg></span>';
    return '<div class="mb"><label class="rot">LOGO DO CLIENTE <span class="leve">— opcional</span></label>' +
      '<div class="upload-logo" id="ul-area">' +
        '<div class="previa" id="ul-previa">' + (logoAtual ? '<img src="' + esc(logoAtual) + '" alt="">' : semLogo) + '</div>' +
        '<div class="txt"><b id="ul-titulo">' + (logoAtual ? 'Logo cadastrada' : (B7.UI.toque() ? 'Toque para escolher uma imagem' : 'Arraste uma imagem ou clique')) + '</b>' +
        '<small>PNG, JPG ou WEBP · até ' + LIMITE_MB + ' MB</small></div>' +
        '<div class="bts">' +
          '<button type="button" class="b" id="ul-trocar">' + (logoAtual ? 'Alterar' : 'Selecionar') + '</button>' +
          '<button type="button" class="b perigo" id="ul-remover" style="' + (logoAtual ? '' : 'display:none') + '">Remover</button>' +
        '</div>' +
        '<input type="file" id="ul-input" accept="image/png,image/jpeg,image/webp" style="display:none">' +
      '</div><div class="envio-estado" id="ul-estado"></div></div>';
  }

  function ligarCampoLogo(m, logoAtual) {
    const area = m.querySelector('#ul-area');
    const input = m.querySelector('#ul-input');
    const previa = m.querySelector('#ul-previa');
    const titulo = m.querySelector('#ul-titulo');
    const remover = m.querySelector('#ul-remover');
    const trocar = m.querySelector('#ul-trocar');
    const estado = m.querySelector('#ul-estado');

    /* arquivo escolhido (ainda não enviado) | remover a logo atual | nada */
    const st = { arquivo: null, removida: false, atual: logoAtual || null };

    const mostrarEstado = (texto, classe) => {
      estado.textContent = texto || '';
      estado.className = 'envio-estado' + (classe ? ' ' + classe : '');
    };

    function aceitar(arquivo) {
      if (!arquivo) return;
      if (!TIPOS_OK.includes(arquivo.type)) {
        B7.UI.toast('Formato de imagem não suportado. Use PNG, JPG, WEBP ou SVG.', { tipo: 'erro' });
        return;
      }
      if (arquivo.size > LIMITE_MB * 1024 * 1024) {
        B7.UI.toast('Essa imagem é muito grande. Escolha um arquivo menor que ' + LIMITE_MB + ' MB.', { tipo: 'erro' });
        return;
      }
      st.arquivo = arquivo; st.removida = false;
      const leitor = new FileReader();
      leitor.onload = () => {
        previa.innerHTML = '<img src="' + leitor.result + '" alt="">';
        titulo.textContent = arquivo.name;
        remover.style.display = '';
        trocar.textContent = 'Alterar';
      };
      leitor.readAsDataURL(arquivo);
      mostrarEstado('');
    }

    trocar.onclick = e => { e.stopPropagation(); input.click(); };
    area.onclick = () => input.click();
    input.onchange = () => { aceitar(input.files[0]); input.value = ''; };
    remover.onclick = e => {
      e.stopPropagation();
      st.arquivo = null; st.removida = !!st.atual; st.atual = null;
      previa.innerHTML = campoLogo(null).match(/<div class="previa"[^>]*>([\s\S]*?)<\/div>/)[1];
      titulo.textContent = B7.UI.toque() ? 'Toque para escolher uma imagem' : 'Arraste uma imagem ou clique';
      remover.style.display = 'none';
      trocar.textContent = 'Selecionar';
      mostrarEstado('');
    };
    ['dragenter', 'dragover'].forEach(ev => area.addEventListener(ev, e => {
      e.preventDefault(); area.classList.add('sobre');
    }));
    ['dragleave', 'drop'].forEach(ev => area.addEventListener(ev, e => {
      e.preventDefault(); area.classList.remove('sobre');
    }));
    area.addEventListener('drop', e => { if (e.dataTransfer.files.length) aceitar(e.dataTransfer.files[0]); });

    /* devolve {logo_url, logo_path} já resolvidos, ou null se nada mudou */
    st.resolver = async function (clienteId, logoPathAntigo) {
      if (st.arquivo) {
        mostrarEstado('Enviando logo…', 'enviando');
        try {
          const enviado = await B7.DB.enviarLogo(st.arquivo, clienteId);
          mostrarEstado('Logo atualizada ✓', 'pronto');
          if (logoPathAntigo) B7.DB.apagarLogo(logoPathAntigo);   // só depois de dar certo
          return { logo_url: enviado.url, logo_path: enviado.path };
        } catch (e) {
          mostrarEstado('Não consegui enviar a imagem. A logo anterior foi mantida.', 'falhou');
          throw e;
        }
      }
      if (st.removida) {
        if (logoPathAntigo) B7.DB.apagarLogo(logoPathAntigo);
        return { logo_url: null, logo_path: null };
      }
      return null;
    };
    return st;
  }

  /* ==================================================== novo cliente */
  function modalNovoCliente(aoCriar) {
    /* 4.88.0: cadastro em etapas (js/cadastro-cliente.js) */
    if (B7.Cadastro) return B7.Cadastro.novo(aoCriar);
    const m = B7.UI.modal(
      '<h3>Novo cliente</h3><div class="sub">Só o nome é obrigatório. Logo e observações você pode ' +
      'adicionar agora ou depois.</div>' +
      '<div class="mb"><label class="rot">NOME DO CLIENTE</label>' +
      '<input class="campo" id="nc-nome" data-foco placeholder="Ex: Mercato Sadia"></div>' +
      campoLogo(null) +
      '<div class="mb"><label class="rot">OBSERVAÇÕES <span class="leve">— opcional</span></label>' +
      '<textarea class="campo" id="nc-obs" rows="2" placeholder="Tom de voz, contato, particularidades…"></textarea></div>' +
      campoContrato('mensal') +
      campoModo('linha') +
      '<div class="acoes"><button class="b" data-fecha>Cancelar</button>' +
      '<button class="b pri" data-ok>Criar cliente</button></div>');

    const logo = ligarCampoLogo(m, null);
    ligarContrato(m);
    const nome = m.querySelector('#nc-nome');
    const botao = m.querySelector('[data-ok]');

    const criar = async () => {
      if (!nome.value.trim()) { nome.classList.add('erro'); nome.focus(); return; }
      botao.disabled = true;
      try {
        /* o cliente entra primeiro; a logo sobe em seguida, numa pasta com
           o id dele — assim o arquivo nasce organizado */
        const c = await B7.Save.acao(
          () => B7.DB.criarCliente(nome.value, m.querySelector('#nc-obs').value), 'Cliente criado');
        let completo = c;
        try {
          const nova = await logo.resolver(c.id, null) || {};
          const modo = lerModo(m);
          if (modo !== 'linha' && 'modo' in c) nova.modo = modo;   /* padrão = só linha editorial */   /* 'modo' só existe depois da migração */
          if (lerContrato(m) === 'avulso' && 'contrato' in c) nova.contrato = 'avulso';
          if (Object.keys(nova).length) {
            await B7.DB.atualizarCliente(c.id, nova);
            completo = Object.assign({}, c, nova);
          }
        } catch (e) {
          B7.UI.toast('Cliente criado, mas a logo não subiu. Tente de novo em “Editar cliente”.', { tipo: 'erro' });
        }
        m.fechar();
        if (aoCriar) aoCriar(completo); else B7.Rota.recarregar();
      } catch (e) {
        botao.disabled = false;
        if (String(e.message || '').includes('duplicate') || e.code === '23505') {
          B7.UI.toast('Já existe um cliente com esse nome', { tipo: 'erro' });
        }
      }
    };
    m.querySelector('[data-ok]').onclick = criar;
    nome.onkeydown = e => { if (e.key === 'Enter') criar(); };
  }


  /* ================================================== editar cliente */
  /* ---- gravação fixa do cliente (zzz206) ---- */
  const DIAS_SEMANA = ['Domingo', 'Segunda', 'Terça', 'Quarta', 'Quinta', 'Sexta', 'Sábado'];
  function blocoGravacaoFixa(f) {
    const on = !!(f && f.ativa), freq = f ? f.freq : 'semanal';
    const hh = t => t ? String(t).slice(0, 5) : '';
    return '<div class="mb gfx" id="gfx">' +
      '<label class="rot">GRAVAÇÃO FIXA <span class="leve">— o sistema cria a gravação sozinho, alguns dias antes</span></label>' +
      '<label class="gfx-liga"><input type="checkbox" id="gfx-ativa"' + (on ? ' checked' : '') + '> Este cliente tem dia fixo de gravar</label>' +
      '<div class="gfx-campos" id="gfx-campos"' + (on ? '' : ' hidden') + '>' +
        '<div class="gfx-linha"><select class="campo fina" id="gfx-freq" aria-label="Frequência">' +
          '<option value="semanal"' + (freq === 'semanal' ? ' selected' : '') + '>Toda semana</option>' +
          '<option value="mensal"' + (freq === 'mensal' ? ' selected' : '') + '>Todo mês</option></select>' +
        '<select class="campo fina" id="gfx-dsem" aria-label="Dia da semana"' + (freq === 'semanal' ? '' : ' hidden') + '>' +
          DIAS_SEMANA.map((n, i) => '<option value="' + i + '"' + ((f && f.dia_semana === i) || (!f && i === 2) ? ' selected' : '') + '>' + n + '</option>').join('') + '</select>' +
        '<label class="gfx-dmes" id="gfx-dmes"' + (freq === 'mensal' ? '' : ' hidden') + '>dia <input class="campo fina" id="gfx-dmes-n" type="number" min="1" max="31" value="' + ((f && f.dia_mes) || 10) + '"></label></div>' +
        '<div class="gfx-linha"><label>das <input class="campo fina" id="gfx-ini" type="time" value="' + hh(f && f.hora_inicio) + '"></label>' +
          '<label>às <input class="campo fina" id="gfx-fim" type="time" value="' + hh(f && f.hora_fim) + '"></label>' +
          '<label>criar com <select class="campo fina" id="gfx-ant">' + [3, 5, 7, 10, 14].map(n => '<option value="' + n + '"' + (((f && f.antecedencia_dias) || 7) === n ? ' selected' : '') + '>' + n + ' dias</option>').join('') + '</select> de antecedência</label></div>' +
        '<small class="leve">Horário é opcional. Se a gravação do dia já existir, nada é criado de novo.</small>' +
      '</div></div>';
  }
  function ligarGravacaoFixa(m) {
    const q = id => m.querySelector('#' + id);
    const ativa = q('gfx-ativa'), campos = q('gfx-campos'), freq = q('gfx-freq');
    const mostrar = () => {
      campos.hidden = !ativa.checked;
      q('gfx-dsem').hidden = freq.value !== 'semanal'; q('gfx-dmes').hidden = freq.value !== 'mensal';
    };
    ativa.onchange = mostrar; freq.onchange = mostrar;
    const inicial = JSON.stringify([ativa.checked, freq.value, q('gfx-dsem').value, q('gfx-dmes-n').value, q('gfx-ini').value, q('gfx-fim').value, q('gfx-ant').value]);
    return () => {
      const valor = { ativa: ativa.checked, freq: freq.value, diaSemana: +q('gfx-dsem').value, diaMes: +q('gfx-dmes-n').value,
        inicio: q('gfx-ini').value || null, fim: q('gfx-fim').value || null, antecedencia: +q('gfx-ant').value };
      const atual = JSON.stringify([ativa.checked, freq.value, q('gfx-dsem').value, q('gfx-dmes-n').value, q('gfx-ini').value, q('gfx-fim').value, q('gfx-ant').value]);
      /* só grava se a pessoa mexeu (ou ligou a primeira vez) */
      return { mudou: atual !== inicial, valor };
    };
  }
  /* 4.88.0: editar o cliente é na aba Cadastro da página dele (js/cadastro-cliente.js) */
  function modalEditarCliente(id) { location.hash = '#/cliente/' + id + '/cadastro'; }
  function resumoGravacaoFixa(f) {
    if (!f || !f.ativa) return 'Sem dia fixo';
    const hh = t => (t ? String(t).slice(0, 5) : '');
    return (f.freq === 'mensal' ? 'Todo mês, dia ' + f.dia_mes : 'Toda ' + String(DIAS_SEMANA[f.dia_semana] || '').toLowerCase()) +
      (f.hora_inicio ? ', das ' + hh(f.hora_inicio) + (f.hora_fim ? ' às ' + hh(f.hora_fim) : '') : '') + ' · criada ' + (f.antecedencia_dias || 7) + ' dias antes';
  }
  async function montarCadastro(el, cliente) {
    const id = cliente.id, podeFixa = !!(B7.Auth && B7.Auth.ehEquipe && B7.Auth.ehEquipe()) && !souParceira();   /* 5.25.0: gravação fixa não é da parceira */
    let fixa = null;
    if (podeFixa) { try { fixa = await B7.DB.gravacaoFixaDoCliente(id); } catch (e) { fixa = null; } }
    if (!el.isConnected) return;
    B7.Cadastro.ficha(el, id, {
      aoMudarCliente: () => { esquecerSecoes(id); B7.Rota.recarregar(); },
      gravacaoFixa: podeFixa ? { atual: fixa, html: blocoGravacaoFixa, ligar: ligarGravacaoFixa, resumo: resumoGravacaoFixa,
        salvar: async valor => {
          await B7.Save.acao(() => B7.DB.salvarGravacaoFixa(id, valor), 'Gravação fixa salva');
          if (valor.ativa) { const n = await B7.DB.gerarGravacoesFixasAgora().catch(() => 0); if (n) B7.UI.toast(n === 1 ? '1 gravação criada.' : n + ' gravações criadas.'); }
          return B7.DB.gravacaoFixaDoCliente(id).catch(() => null);
        } } : null });
  }

  /* ============================================ desativar / reativar (4.43.0)
     Inativo = pausado; Cancelado = contrato encerrado. Nada é apagado:
     o histórico continua no workspace. O cliente sai da lista principal
     (fica em "Inativos") e do dash de Operações, e o portal dele mostra
     "serviço pausado/encerrado" no lugar dos materiais. 5.27.1: e nada
     dele conta como atraso/prazo nas telas e avisos (B7.DB.clientesInativos). */
  async function desativarCliente(id) {
    let c;
    try { c = await B7.DB.cliente(id); } catch (e) { return B7.UI.toast('Não consegui carregar o cliente', { tipo: 'erro' }); }
    const parc = souParceira();   /* 5.25.0: para a agência parceira, sem B7 e sem Operações (módulo não liberado) no texto */
    const m = B7.UI.modal('<h3>Desativar ' + esc(c.nome) + '</h3>' +
      '<div class="sub">Nada é apagado: gravações, roteiros, vídeos e artes continuam no workspace. Dá para reativar quando quiser.</div>' +
      '<div class="dc-ops" role="radiogroup" aria-label="Situação">' +
        '<label class="dc-op"><input type="radio" name="dc" value="pausado" checked><span><b>Inativo</b><small>Parou por um tempo, pode voltar.</small></span></label>' +
        '<label class="dc-op"><input type="radio" name="dc" value="cancelado"><span><b>Contrato cancelado</b><small>Encerrou o contrato com ' + (parc ? 'a agência' : 'a B7') + '.</small></span></label>' +
      '</div>' +
      '<label class="rot" for="dc-nota">MOTIVO <span class="leve">— opcional, só a equipe vê</span></label>' +
      '<input class="campo" id="dc-nota" maxlength="300" placeholder="Ex.: cancelou em novembro, sem verba">' +
      '<ul class="dc-efeitos"><li>Sai da lista de clientes (fica no filtro <b>Inativos</b>)' + (parc ? '' : ' e do dash de <b>Operações</b>') + '.</li>' +
        '<li>Nada dele aparece como atrasado ou vencendo: Painel, Publicações, Panorama, Kanban, Design, Vídeo, TV e avisos.</li>' +
        '<li>No portal do cliente aparece "serviço pausado/encerrado" no lugar dos materiais.</li></ul>' +
      '<div class="acoes"><button class="b" data-fecha>Cancelar</button><button class="b pri perigo" data-ok>Desativar</button></div>', { extra: 'dc-modal' });
    m.querySelector('[data-ok]').onclick = async () => {
      const bt = m.querySelector('[data-ok]'); bt.disabled = true;
      const v = m.querySelector('input[name=dc]:checked').value;
      try {
        await B7.DB.situacaoCliente(id, v, m.querySelector('#dc-nota').value.trim());
        m.fechar(); B7.UI.toast(c.nome + (v === 'cancelado' ? ': contrato cancelado.' : ': cliente inativo.'));
        esquecerSecoes(id); B7.Rota.recarregar();
      } catch (e) { bt.disabled = false; B7.UI.toast('Não foi possível desativar: ' + ((e && e.message) || ''), { tipo: 'erro' }); }
    };
  }
  async function reativarCliente(id) {
    let c;
    try { c = await B7.DB.cliente(id); } catch (e) { return B7.UI.toast('Não consegui carregar o cliente', { tipo: 'erro' }); }
    const sim = await B7.UI.confirmar({ titulo: 'Reativar ' + c.nome + '?', texto: 'Ele volta para a lista de clientes' + (souParceira() ? '' : ' e para Operações') + ', os prazos e atrasos dele voltam a contar, e o portal dele volta a abrir os materiais.', rotulo: 'Reativar' });
    if (!sim) return;
    try { await B7.DB.situacaoCliente(id, 'ativo', null); B7.UI.toast(c.nome + ' reativado.'); esquecerSecoes(id); B7.Rota.recarregar(); }
    catch (e) { B7.UI.toast('Não foi possível reativar: ' + ((e && e.message) || ''), { tipo: 'erro' }); }
  }

  /* ================================================= excluir cliente */
  async function excluirCliente(id) {
    let c;
    try { c = await B7.DB.cliente(id); }
    catch (e) { return B7.UI.toast('Não consegui carregar o cliente', { tipo: 'erro' }); }
    /* zzz225: limite do administrador — excluir cliente pode precisar de um super admin */
    let lim = 'livre';
    /* 5.25.0: o limite do administrador (super admin) é da B7: a parceira nem consulta */
    if (!souParceira()) { try { lim = (await B7.DB.rpc('limite_admin', { p_acao: 'excluir_cliente' })) || 'livre'; } catch (e) { lim = 'livre'; } }
    if (lim === 'bloqueado') return B7.UI.toast('Excluir cliente está liberado só para super admin.', { tipo: 'erro' });
    if (lim === 'aprovacao') {
      const motivo = await B7.UI.perguntar({ titulo: 'Pedir para excluir ' + c.nome + '?', rotulo: 'Excluir cliente precisa da aprovação de um super admin. Conte o motivo (opcional).', confirmar: 'Pedir aprovação' });
      if (motivo === null) return;
      try { await B7.DB.rpc('super_pedir', { p_acao: 'excluir_cliente', p_alvo_tipo: 'cliente', p_alvo_id: c.id, p_alvo_desc: c.nome, p_resumo: 'Excluir o cliente ' + c.nome, p_motivo: motivo || null });
        B7.UI.toast('Pedido enviado. Um super admin aprova e o cliente vai para a lixeira.'); }
      catch (e) { B7.UI.toast((e && e.message) || 'Não foi possível pedir.', { tipo: 'erro' }); }
      return;
    }

    const temConteudo = c.total_gravacoes > 0 || c.total_roteiros > 0;
    const detalhe = temConteudo
      ? 'Este cliente tem <b>' + c.total_gravacoes + ' gravaç' + (c.total_gravacoes === 1 ? 'ão' : 'ões') +
        '</b> e <b>' + c.total_roteiros + ' roteiro' + (c.total_roteiros === 1 ? '' : 's') +
        '</b>. Tudo isso será apagado junto, incluindo as cenas. Não dá para desfazer.'
      : 'Este cliente ainda não tem gravações. Nada além dele será removido.';

    const m = B7.UI.modal(
      '<h3>Excluir ' + esc(c.nome) + '?</h3>' +
      '<div class="sub">' + detalhe + '</div>' +
      (temConteudo ? '<div class="mb"><label class="rot">PARA CONFIRMAR, DIGITE O NOME DO CLIENTE</label>' +
        '<input class="campo" id="xc-nome" data-foco placeholder="' + esc(c.nome) + '"></div>' : '') +
      '<div class="acoes"><button class="b" data-fecha>Cancelar</button>' +
      '<button class="b pri perigo" data-ok' + (temConteudo ? ' disabled' : '') + '>Excluir cliente</button></div>',
      { classe: 'alerta' });

    const botao = m.querySelector('[data-ok]');
    if (temConteudo) {
      const campo = m.querySelector('#xc-nome');
      campo.oninput = () => {
        botao.disabled = campo.value.trim().toLowerCase() !== c.nome.trim().toLowerCase();
      };
    }
    botao.onclick = async () => {
      try {
        if (c.logo_path) B7.DB.apagarLogo(c.logo_path);
        await B7.Save.acao(() => B7.DB.excluirCliente(c.id), 'Cliente excluído');
        m.fechar();
        if (location.hash.startsWith('#/cliente/')) location.hash = '#/clientes';
        else B7.Rota.recarregar();
      } catch (e) {}
    };
  }

  /* =================================================== nova gravação */
  async function modalNovaGravacao(clienteId) {
    if (B7.Perm && B7.Perm.pode && !B7.Perm.pode('gravacao.criar')) {
      return B7.UI.toast('Sua conta não cria gravações. Peça à administração se precisar.', { tipo: 'aviso' });
    }
    let clientes = [];
    try { clientes = await B7.DB.listarClientes(); }
    catch (e) { return B7.UI.toast('Erro ao carregar clientes', { tipo: 'erro' }); }

    const opcoes = clientes.map(c =>
      '<option value="' + esc(c.id) + '"' + (c.id === clienteId ? ' selected' : '') + '>' + esc(c.nome) + '</option>').join('');

    /* zzz36: no padrão novo — cabeçalho com ícone, três blocos ("Para
       quem", "Quando", "Quem grava"), atalhos de mês como escolha
       principal e os botões lado a lado no rodapé. Mesmos ids e regras. */
    const ICG = {
      cam: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="2.5" y="6.5" width="12.5" height="11" rx="3.1"/><path d="M15 10.7l4.8-3a.8.8 0 0 1 1.2.7v7.2a.8.8 0 0 1-1.2.7l-4.8-3z"/></svg>',
      quem: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"><circle cx="12" cy="8" r="3.6"/><path d="M5 19.6a7 7 0 0 1 14 0 .9.9 0 0 1-.9.9H5.9a.9.9 0 0 1-.9-.9z"/></svg>',
      cal: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><rect x="3.5" y="4.5" width="17" height="16" rx="3.6"/><path d="M3.5 9.5h17M8 2.8v3M16 2.8v3"/></svg>',
      cli: '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"><path d="M4 10.8L12 4l8 6.8V18a2.5 2.5 0 0 1-2.5 2.5h-11A2.5 2.5 0 0 1 4 18z"/><path d="M9.8 20.5v-5a1 1 0 0 1 1-1h2.4a1 1 0 0 1 1 1v5"/></svg>'
    };
    const m = B7.UI.modal(
      '<div class="ng-topo"><span class="ng-ic">' + ICG.cam + '</span><div><h3>Nova gravação</h3>' +
      '<div class="sub">Uma sessão de produção para um cliente. Nenhum roteiro é obrigatório.</div></div></div>' +
      '<section class="ng-bloco"><h4>' + ICG.cli + 'Para quem</h4>' +
        '<div class="mb"><div class="ng-rot-linha"><label class="rot" for="ng-cliente">CLIENTE</label>' +
          '<button type="button" class="ng-novo-cli" id="ng-novo-cliente">+ Novo cliente</button></div>' +
          '<select class="campo" id="ng-cliente">' + (clientes.length ? opcoes : '<option value="">— nenhum cliente ainda —</option>') + '</select></div>' +
        '<div class="mb ng-ult"><label class="rot" for="ng-nome">NOME DA GRAVAÇÃO</label>' +
          '<input class="campo" id="ng-nome" data-foco placeholder="Ex.: Conteúdos de Outubro"></div>' +
      '</section>' +
      '<section class="ng-bloco"><h4>' + ICG.cal + 'Quando</h4>' +
        '<div class="mb"><label class="rot">MÊS DE REFERÊNCIA <span class="leve">— obrigatório</span></label>' +
          B7.Gravacao.camposMes(null, null, 'ng') +
          '<div class="gv-ajuda">O mês de produção — pode ser diferente do dia em que a gravação acontece.</div></div>' +
        '<div class="mb ng-ult"><label class="rot">DIA E HORA <span class="leve">— opcional, dá pra marcar depois</span></label>' +
          '<div class="gv-data-hora"><input class="campo" id="ng-data" type="date" aria-label="Data da gravação">' +
          '<input class="campo" id="ng-hora" type="time" aria-label="Horário (opcional)"></div></div>' +
      '</section>' +
      '<section class="ng-bloco"><h4>' + ICG.quem + 'Quem grava</h4>' +
        '<div class="mb ng-ult"><label class="rot" for="ng-vm">RESPONSÁVEL <span class="leve">— opcional</span></label>' +
          '<select class="campo" id="ng-vm"><option value="">Sem responsável</option></select></div>' +
      '</section>' +
      '<div class="acoes ng-acoes"><button class="b" data-fecha>Cancelar</button>' +
      '<button class="b pri" data-ok>Criar gravação</button></div>', { extra: 'ng-modal' });

    /* o atalho de mês escolhido fica marcado (e desmarca ao mexer nos selects) */
    const marcarAtalho = () => {
      const mm = m.querySelector('#ng-mes').value, aa = m.querySelector('#ng-ano').value;
      m.querySelectorAll('.gv-mes-atalhos .gv-chip').forEach(c => c.classList.toggle('on', c.dataset.m === mm && c.dataset.a === aa));
    };
    m.querySelector('#ng-mes').addEventListener('change', marcarAtalho);
    m.querySelector('#ng-ano').addEventListener('change', marcarAtalho);

    /* mês de referência: a data sugere (se a pessoa ainda não escolheu
       o mês à mão); escolher o mês nunca é desfeito pela data */
    let mesManual = false;
    const selMes = m.querySelector('#ng-mes'), selAno = m.querySelector('#ng-ano');
    selMes.onchange = selAno.onchange = () => { mesManual = true; selMes.classList.remove('erro'); };
    m.querySelector('#ng-data').onchange = e => {
      const v = e.target.value; if (!v || mesManual) return;
      selMes.value = String(+v.slice(5, 7));
      if (![...selAno.options].some(o => o.value === v.slice(0, 4))) selAno.insertAdjacentHTML('beforeend', '<option>' + v.slice(0, 4) + '</option>');
      selAno.value = v.slice(0, 4);
    };
    B7.DB.listarVideomakers().then(vms => {
      const s = m.querySelector('#ng-vm'); if (!s) return;
      s.insertAdjacentHTML('beforeend', (vms || []).map(v => '<option value="' + esc(v.id) + '">' + esc(v.nome) + '</option>').join(''));
    }).catch(() => {});

    m.querySelector('#ng-novo-cliente').onclick = () => {
      modalNovoCliente(c => {
        const sel = m.querySelector('#ng-cliente');
        sel.innerHTML += '<option value="' + esc(c.id) + '" selected>' + esc(c.nome) + '</option>';
        sel.value = c.id;
        m.querySelector('#ng-nome').focus();
      });
    };

    const criar = async () => {
      const sel = m.querySelector('#ng-cliente');
      const nome = m.querySelector('#ng-nome');
      if (!sel.value) { B7.UI.toast('Crie um cliente primeiro', { tipo: 'erro' }); return; }
      if (!nome.value.trim()) { nome.classList.add('erro'); nome.focus(); return; }
      if (!selMes.value) { selMes.classList.add('erro'); selMes.focus(); B7.UI.toast('Escolha o mês de referência', { tipo: 'erro' }); return; }
      const data = m.querySelector('#ng-data').value, hora = m.querySelector('#ng-hora').value;
      try {
        /* a gravação nasce sozinha (sem roteiro nenhum); a data, se houver,
           entra pela regra canônica (ocorrência + histórico) */
        const g = await B7.Save.acao(() => B7.DB.criarGravacao({
          client_id: sel.value,
          nome: nome.value.trim(),
          competencia_ano: +selAno.value, competencia_mes: +selMes.value,
          videomaker_id: m.querySelector('#ng-vm').value || null,
          status: 'Rascunho',
          situacao: 'Pendente'
        }), 'Gravação criada');
        if (data) { try { const rAg = await B7.DB.gravacaoAgendar(g.id, data, hora || null, null); if (B7.Gravacao && B7.Gravacao.googleAposAgendar) await B7.Gravacao.googleAposAgendar(rAg, { nome: g.nome, cliente_nome: (sel.options[sel.selectedIndex] || {}).text || '' }, data, hora || null, null); } catch (e) { B7.UI.toast('Gravação criada, mas a data não foi salva: ' + (e.message || ''), { tipo: 'erro' }); } }
        B7.DB.registrar({ tipo: 'criar', entidade: 'gravacao', id: g.id, cliente: sel.value,
          gravacao: g.id, texto: 'Nova gravação: ' + g.nome });
        m.fechar();
        location.hash = '#/gravacao/' + g.id;
      } catch (e) {}
    };
    m.querySelector('[data-ok]').onclick = criar;
    m.querySelector('#ng-nome').onkeydown = e => { if (e.key === 'Enter') criar(); };
  }

  /* ============================================ duplicar / excluir */
  async function duplicarGravacao(id) {
    let g;
    try { g = await B7.DB.gravacao(id); } catch (e) { return; }
    const clientes = await B7.DB.listarClientes();
    const m = B7.UI.modal(
      '<h3>Duplicar gravação</h3><div class="sub">Copia nome, observações, roteiros e cenas para uma ' +
      'gravação nova, com identificadores próprios. A data vem em branco de propósito, para não ' +
      'carregar sem querer a data antiga.</div>' +
      '<div class="mb"><label class="rot">CLIENTE</label><select class="campo" id="dg-cliente">' +
      clientes.map(c => '<option value="' + esc(c.id) + '"' + (c.id === g.client_id ? ' selected' : '') + '>' +
        esc(c.nome) + '</option>').join('') + '</select></div>' +
      '<div class="mb"><label class="rot">NOME</label>' +
      '<input class="campo" id="dg-nome" data-foco value="' + esc(g.nome + ' (cópia)') + '"></div>' +
      '<div class="mb"><label class="rot">MÊS DE REFERÊNCIA</label>' + B7.Gravacao.camposMes(g.competencia_ano, g.competencia_mes, 'dg') + '</div>' +
      '<div class="mb"><label class="rot">DATA <span class="leve">— opcional</span></label>' +
      '<input class="campo" id="dg-data" type="date"></div>' +
      '<div class="acoes"><button class="b" data-fecha>Cancelar</button>' +
      '<button class="b pri" data-ok>Duplicar</button></div>');

    m.querySelector('[data-ok]').onclick = async () => {
      try {
        const nova = await B7.Save.acao(() => B7.DB.duplicarGravacao(id, {
          client_id: m.querySelector('#dg-cliente').value,
          nome: m.querySelector('#dg-nome').value.trim() || g.nome,
          data_gravacao: null, situacao: 'Pendente',
          competencia_ano: +m.querySelector('#dg-ano').value || null, competencia_mes: +m.querySelector('#dg-mes').value || null,
          local: g.local, responsavel: g.responsavel, videomaker: g.videomaker,
          observacoes: g.observacoes, status: 'Rascunho'
        }), 'Gravação duplicada');
        const dataDup = m.querySelector('#dg-data').value;
        if (dataDup) { try { await B7.DB.gravacaoAgendar(nova.id, dataDup); } catch (e) {} }
        m.fechar();
        location.hash = '#/gravacao/' + nova.id;
      } catch (e) {}
    };
  }

  /* vai para a lixeira, não para o vazio */
  function excluirGravacao(id, nome) {
    paraLixeira('gravacoes', id, nome || 'Gravação');
  }

  /* ============================================== busca global */
  const buscar = B7.UI.debounce(async function (termo, caixa) {
    if (!termo.trim()) { caixa.classList.remove('aberto'); return; }
    try {
      const r = await B7.DB.buscar(termo);
      let html = '';
      if (r.clientes.length) {
        html += '<div class="grupo">CLIENTES</div>' + r.clientes.map(c =>
          '<div class="res" data-ir="#/cliente/' + esc(c.id) + '">' +
          B7.UI.avatarCliente(c.nome, c.logo_url, 'p') + '<div><b>' + esc(c.nome) + '</b><small>' +
          c.total_gravacoes + ' gravaç' + (c.total_gravacoes === 1 ? 'ão' : 'ões') + ' · ' +
          c.total_roteiros + ' roteiro' + (c.total_roteiros === 1 ? '' : 's') + '</small></div></div>').join('');
      }
      if (r.gravacoes.length) {
        html += '<div class="grupo">GRAVAÇÕES</div>' + r.gravacoes.map(g =>
          '<div class="res" data-ir="#/gravacao/' + esc(g.id) + '"><div class="mini">' + IC.gravacoes +
          '</div><div><b>' + esc(g.nome) + '</b><small>' + esc(g.cliente_nome) +
          (g.competencia_ano && B7.Gravacao ? ' · ' + esc(B7.Gravacao.mesRef(g.competencia_ano, g.competencia_mes)) : '') +
          (g.data_gravacao ? ' · ' + B7.UI.dataBR(g.data_gravacao) : '') + '</small></div></div>').join('');
      }
      if ((r.itensGravacao || []).length) {
        html += '<div class="grupo">ITENS DE GRAVAÇÃO</div>' + r.itensGravacao.map(i =>
          '<div class="res" data-ir="#/gravacao/' + esc(i.gravacao_id) + '"><div class="mini">' + IC.gravacoes +
          '</div><div><b>' + esc(i.titulo || 'Sem título') + '</b><small>' + (i.tipo === 'referencia' ? 'Trend' : 'Avulso') +
          ' · ' + esc(i.gravacao.nome) + '</small></div></div>').join('');
      }
      if (r.roteiros.length) {
        html += '<div class="grupo">ROTEIROS</div>' + r.roteiros.map(t =>
          '<div class="res" data-ir="#/gravacao/' + esc(t.recording_session_id || (t.client_id ? 'banco-' + t.client_id : 'banco-geral')) + '?roteiro=' + esc(t.id) +
          '"><div class="mini">' + IC.roteiros + '</div><div><b>' + esc(t.titulo || 'Sem título') +
          '</b><small>abrir na gravação</small></div></div>').join('');
      }
      if ((r.linhas || []).length) {
        html += '<div class="grupo">LINHAS EDITORIAIS</div>' + r.linhas.map(l =>
          '<div class="res" data-ir="#/linha/' + esc(l.id) + '"><div class="mini">' + IC.roteiros +
          '</div><div><b>' + esc(l.nome || 'Linha editorial') + '</b><small>' + esc(l.cliente_nome) +
          ' · ' + l.total_conteudos + ' conteúdo' + (l.total_conteudos === 1 ? '' : 's') +
          '</small></div></div>').join('');
      }
      if ((r.conteudos || []).length) {
        html += '<div class="grupo">CONTEÚDOS</div>' + r.conteudos.map(c =>
          '<div class="res" data-ir="#/linha/' + esc(c.linha_id) + '/criativos">' +
          '<div class="mini">' + IC.roteiros + '</div><div><b>' + esc(c.titulo || 'Sem título') +
          '</b><small>' + esc(c.tipo) + ' · abrir na linha editorial</small></div></div>').join('');
      }
      if ((r.ideias || []).length) {
        html += '<div class="grupo">IDEIAS</div>' + r.ideias.map(i =>
          '<div class="res" data-ir="#/cliente/' + esc(i.client_id) + '/ideias">' +
          '<div class="mini">' + IC.roteiros + '</div><div><b>' + esc(i.titulo || 'Sem título') +
          '</b><small>' + esc(i.status) + '</small></div></div>').join('');
      }
      if ((r.cenas || []).length) {
        html += '<div class="grupo">NO TEXTO DAS CENAS</div>' + r.cenas.map(c =>
          '<div class="res" data-ir="#/gravacao/' + esc(c.roteiro.recording_session_id || (c.roteiro.client_id ? 'banco-' + c.roteiro.client_id : 'banco-geral')) +
          '?roteiro=' + esc(c.roteiro.id) + '"><div class="mini">' + IC.roteiros +
          '</div><div><b>' + esc(String(c.texto || '').slice(0, 60)) + '…</b><small>' +
          esc(c.roteiro.titulo || 'Sem título') + (c.funcao ? ' · ' + esc(c.funcao) : '') +
          '</small></div></div>').join('');
      }
      caixa.innerHTML = html || '<div class="nada">Nada encontrado para “' + esc(termo) + '”</div>';
      caixa.classList.add('aberto');
      caixa.querySelectorAll('[data-ir]').forEach(el => el.onclick = () => {
        caixa.classList.remove('aberto');
        const campo = document.getElementById('campo-busca'); if (campo) campo.value = '';
        location.hash = el.dataset.ir;
      });
    } catch (e) { console.error(e); }
  }, 240);

  /* ------------------------------------------- diagnóstico do acesso */
  async function desenharAcesso() {
    const alvo = document.getElementById('cfg-acesso');
    if (!alvo) return;

    const passo = (ok, titulo, detalhe, comando) =>
      '<div class="cfg-linha"><b>' + (ok ? '✓' : '○') + ' ' + esc(titulo) + '</b>' +
      '<span>' + esc(detalhe) + '</span></div>' +
      (comando ? '<div class="cfg-comando">' + esc(comando) + '</div>' : '');

    /* 1. as tabelas de identidade existem? */
    let migrou = true;
    try { await B7.DB.minhaSessao(); } catch (e) { migrou = false; }

    /* 2. a função responde? o ping devolve 200 e conta o que falta */
    let ping = null, publicada = false;
    try {
      ping = await B7.DB.chamarAuth({ acao: 'ping' });
      publicada = true;
    } catch (e) {
      /* se veio mensagem da própria função, ela está publicada — o que
         falhou foi outra coisa */
      publicada = !(e && e.rede);
    }

    if (!publicada) {
      alvo.innerHTML =
        passo(migrou, 'Migrations de identidade',
          migrou ? 'tabelas de perfis encontradas' : 'rode migration_auth.sql no SQL Editor') +
        passo(false, 'Função de acesso publicada', 'a função b7-auth não respondeu') +
        '<p class="cfg-passos">No painel do Supabase: <b>Edge Functions → Functions → ' +
        'Deploy a new function → Via Editor</b>, com o nome exato <code>b7-auth</code>, ' +
        'colando o conteúdo de <code>supabase/functions/b7-auth/index.ts</code>. ' +
        'Criar o secret não publica a função — são passos separados.</p>' +
        '<p class="cfg-passos">O sistema continua aberto até o corte do RLS, ' +
        'então nada foi perdido.</p>';
      return;
    }

    const temAdmin = ping && ping.admin_existe;
    const temToken = ping && ping.bootstrap_disponivel;

    alvo.innerHTML =
      passo(migrou, 'Migrations de identidade',
        migrou ? 'tabelas de perfis encontradas' : 'rode migration_auth.sql no SQL Editor') +
      passo(true, 'Função de acesso publicada', 'b7-auth respondeu') +
      passo(temAdmin, 'Conta de administrador',
        temAdmin ? 'existe um administrador ativo'
                 : (temToken ? 'o token de bootstrap está pronto — falta criar a conta'
                             : 'crie o secret B7_BOOTSTRAP_TOKEN antes')) +
      passo(false, 'Sessão ativa', 'ninguém está autenticado neste navegador') +
      (temAdmin
        ? '<p class="cfg-passos">Está tudo pronto: use <b>Entrar</b>, no topo da tela.</p>'
        : '<p class="cfg-passos">Abra a função <code>b7-auth</code> no painel, vá na aba de ' +
          'teste e envie a chamada de bootstrap descrita no BOOTSTRAP.md.</p>');
  }

  /* ------------------------------------------- estado real do banco */
  async function desenharBanco() {
    const alvo = document.getElementById('cfg-banco');
    if (!alvo) return;
    const r = await B7.DB.verificarBanco();
    const hora = new Date(r.em).toLocaleTimeString('pt-BR',
      { hour: '2-digit', minute: '2-digit', second: '2-digit' });
    /* uma linha só: estado + tempo de resposta + hora; tocar verifica de novo */
    alvo.innerHTML =
      '<button type="button" class="cfg-l cfg-banco-l" data-verificar-banco aria-label="Verificar o banco de novo">' +
        '<span class="cfg-ic cfg-tom-verde">' + svgF('banco') + '</span>' +
        '<span class="cfg-l-tx"><b>Banco de dados</b><small>' +
          (r.ok ? 'Respondendo · ' + r.ms + ' ms' : 'Sem resposta') + ' · ' + hora + '</small></span>' +
        '<span class="cfg-valor ' + (r.ok ? 'ok' : 'erro') + '"><span class="cfg-ponto ' + (r.ok ? 'ok' : 'erro') + '"></span>' +
          (r.ok ? 'Online' : 'Fora') + '</span>' +
        '<span class="cfg-refazer">Verificar</span>' +
      '</button>' +
      (r.ok ? '' : '<div class="cfg-l cfg-l-detalhe"><small>' + esc(r.erro) + '</small></div>');
    const b = alvo.querySelector('[data-verificar-banco]');
    if (b) b.onclick = () => {
      const s = b.querySelector('small'); if (s) s.textContent = 'verificando…';
      const pt = b.querySelector('.cfg-ponto'); if (pt) pt.className = 'cfg-ponto pulsa';
      desenharBanco();
    };
  }

  const ehAdmin = () => !!(B7.Auth && B7.Auth.ehAdmin());

  /* Quem chega numa rota administrativa sem ser admin vê isto — sem
     detalhe do que existe do outro lado. */
  /* 4.92.0: Configurações → Módulos da agência — onde cada módulo aparece e o que muda ao desligar */
  const MODULO_INFO = {
    clientes: { ic: 'usuarios', tom: 'rosa', d: 'carteira de clientes e projetos avulsos', aviso: 'Clientes é a base de muitas telas: desligado, a carteira e os projetos avulsos somem, mas a página de cada cliente continua abrindo pelas outras telas.' },
    linhas: { ic: 'letra', d: 'linhas editoriais do mês' },
    roteiros: { ic: 'letra', tom: 'azul', d: 'roteiros e mural de trends' },
    gravacoes: { ic: 'camera', tom: 'laranja', d: 'sessões de gravação' },
    video: { ic: 'play', tom: 'violeta', d: 'edição de vídeo' },
    legendas: { ic: 'letra', tom: 'azul', d: 'consertar legendas com IA' },
    design: { ic: 'tema', tom: 'rosa', d: 'fila de peças de design' },
    publicacoes: { ic: 'sino', tom: 'laranja', d: 'o que sai hoje em todos os clientes' },
    aprovacoes: { ic: 'acesso', tom: 'verde', d: 'o que está com o cliente para aprovar (o Portal do cliente não muda)' },
    semanas: { ic: 'versao', d: 'relatórios de 7 dias' },
    kanban: { ic: 'filtro', tom: 'azul', d: 'quadro de demandas avulsas' },
    calendario: { ic: 'casa', tom: 'verde', d: 'calendário da produção e Google Agenda' },
    oportunidades: { ic: 'raio', tom: 'laranja', d: 'datas comemorativas por cliente' },
    whatsapp: { ic: 'rede', tom: 'verde', d: 'Central de Conversas e botões “Enviar no WhatsApp”',
      aviso: 'O Otto continua nos grupos: ele tem o próprio liga/desliga em Configurações → WhatsApp. Os avisos no celular de “cliente esperando resposta” param.' },
    lixeira: { ic: 'lixo', tom: 'vermelho', d: 'o que foi excluído, para restaurar' },
    equipe: { ic: 'usuarios', tom: 'violeta', d: 'agenda e recado fixo da equipe' },
    operacoes: { ic: 'filtro', tom: 'violeta', d: 'grade do mês por cliente e serviço' },
    site: { ic: 'rede', tom: 'azul', d: 'painel do site da agência' }
  };

  function semPermissao(rota) {
    marcarNav('#/');
    if (moduloDesligado(rota)) return;
    /* A mensagem muda com o papel: dizer "é do administrador" para um
       coordenador é verdade, mas para um cliente soa como se ele tivesse
       errado o caminho de uma área que existe para ele. */
    const papel = (B7.Auth && B7.Auth.papel()) || null;
    const titulo = papel === 'cliente'
      ? 'Esta área não faz parte do seu acompanhamento.'
      : 'Esta área é do administrador.';
    const texto = papel === 'cliente'
      ? 'Aqui você acompanha e aprova os materiais da sua empresa. ' +
        'O resto é a operação interna da Branding7.'
      : 'Sua conta não tem acesso a esta parte do sistema.';
    /* zzz216: num módulo, a equipe pode pedir acesso à administração */
    const pedir = B7.PedidoAcesso ? B7.PedidoAcesso.botaoSemAcesso(rota) : '';
    painel().innerHTML = '<div class="conteudo entra">' +
      estadoB7(IC.roteiros || '', pedir ? 'Você ainda não tem acesso a esta tela.' : titulo,
        pedir ? 'Se precisar dela no seu trabalho, peça à administração. Você recebe um aviso com a resposta.' : texto,
        pedir + '<button class="b' + (pedir ? '' : ' pri') + '" onclick="location.hash=\'#/\'">Voltar ao início</button>') +
    '</div>';
    if (pedir) B7.PedidoAcesso.ligarSemAcesso(painel());
  }

  /* 4.92.0: a tela de um módulo desligado para a agência — para todo mundo, administrador inclusive.
     Diz o que é, quem desligou, quando e por quê; o administrador religa daqui mesmo. */
  function moduloDesligado(rota) {
    const P = B7.Perm, A = B7.Auth;
    if (!P || !P.desligado || (A && A.ehCliente && A.ehCliente())) return false;
    const id = P.moduloDaRota(rota);
    if (!id || !P.desligado(id)) return false;
    const info = P.desligados()[id] || {}, mod = P.MODULOS.find(m => m.id === id) || { rotulo: id };
    const quando = info.em ? new Date(info.em).toLocaleDateString('pt-BR', { day: '2-digit', month: '2-digit' }) : '';
    const quem = [info.por_nome ? 'Desligado por ' + info.por_nome : 'Desligado', quando ? 'em ' + quando : ''].filter(Boolean).join(' ');
    const religa = !!(A && A.ehAdmin && A.ehAdmin() && !(A.ehFinanceiro && A.ehFinanceiro()));
    painel().innerHTML = '<div class="conteudo entra">' +
      estadoB7(IC.roteiros || '', mod.rotulo + ' está desligado na agência.',
        (info.motivo ? '“' + info.motivo + '”. ' : '') + quem + '. Nada foi apagado: quando religar, volta tudo como estava.',
        (religa ? '<button class="b pri" data-religar>Religar ' + esc(mod.rotulo) + '</button>' : '') +
        '<button class="b' + (religa ? '' : ' pri') + '" onclick="location.hash=\'#/\'">Voltar ao início</button>') +
      '</div>';
    const bt = painel().querySelector('[data-religar]');
    if (bt) bt.onclick = async () => {
      bt.disabled = true;
      try { await P.desligarModulo(id, false); B7.UI.toast(mod.rotulo + ' religado para toda a equipe.'); B7.Rota.ir(); }
      catch (e) { bt.disabled = false; B7.UI.toast((e && e.message) || 'Não foi possível religar.', { tipo: 'erro' }); }
    };
    return true;
  }

  return { abrir, marcarNav, semPermissao, abrirClientes, abrirCliente, abrirGravacoes, abrirRoteiros, abrirConfig,
           trilhaCliente, erroConteudo, shellCliente, ligarShellCliente,
           prepararSecaoCliente, pintarSecaoCliente, esquecerSecoes, secaoVigente: seq => seq === trocaSeq,
           abrirLixeira, abrirArquivados, arquivarGravacao, paraLixeira,
           modalNovaGravacao, modalNovoCliente, modalEditarCliente, excluirCliente,
           cad: { campoLogo, ligarCampoLogo, campoContrato, ligarContrato, lerContrato, campoModo, lerModo, rotulosModo },
           buscar, duplicarGravacao, excluirGravacao, IC,
           get ultima() { return ultimaGravacao; } };
})();
