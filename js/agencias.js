/* =====================================================================
   AGÊNCIAS PARCEIRAS (5.24.0) — Configurações → Administração → Agências parceiras

   Só o administrador pleno da B7 vê esta seção (js/dashboard.js decide; o
   banco confere de novo em agencias_listar/agencia_salvar, zzz402).
     • lista: nome, situação, módulos liberados e os totais;
     • Nova agência: nome, módulos (todos desmarcados) e o primeiro
       administrador — agencia_salvar e depois b7-auth agencia_primeiro_admin;
       a senha provisória aparece uma vez (B7.Usuarios.mostrarSenha);
     • Editar: nome e módulos;
     • Suspender: agencia_salvar(ativa=false) e depois agencia_derrubar;
       Reativar: agencia_salvar(ativa=true) e depois agencia_religar;
       Encerrar sessões (só na suspensa): agencia_derrubar de novo.
   O agencia_salvar regrava nome e módulos: quem só muda a situação manda
   os dois como estão.
   ===================================================================== */
window.B7 = window.B7 || {};

B7.Agencias = (function () {
  const esc = s => B7.UI.esc(s);
  const MODULOS = () => (B7.Perm && B7.Perm.MODULOS) || [];
  const rotulo = id => (MODULOS().find(m => m.id === id) || { rotulo: id }).rotulo;
  const conta = (n, um, varios) => (Number(n) || 0) + ' ' + ((Number(n) || 0) === 1 ? um : varios);

  function linhaHTML(a) {
    const mods = (a.modulos || []).map(rotulo);
    return '<article class="ag-l' + (a.ativa ? '' : ' suspensa') + '" data-ag="' + esc(a.id) + '">' +
      '<div class="ag-l-cab"><span class="avatar sm" aria-hidden="true">' + esc(B7.UI.iniciais(a.nome)) + '</span>' +
        '<b class="ag-nome">' + esc(a.nome) + '</b>' +
        '<span class="chip-status ' + (a.ativa ? 'pronto' : 'ag-suspensa') + '">' + (a.ativa ? 'Ativa' : 'Suspensa') + '</span></div>' +
      '<p class="ag-mods">' + (mods.length ? esc(mods.join(', ')) : '<i>Nenhum módulo liberado</i>') + '</p>' +
      '<p class="ag-totais"><span>' + conta(a.usuarios, 'usuário', 'usuários') + '</span><span>' + conta(a.clientes, 'cliente', 'clientes') +
        '</span><span>' + conta(a.conteudos, 'conteúdo', 'conteúdos') + '</span></p>' +
      '<div class="ag-acoes"><button type="button" class="b fina contorno" data-ag-editar>Editar</button>' +
        /* sem ninguém (o primeiro administrador falhou): dá para criar daqui */
        (a.ativa && !(Number(a.usuarios) > 0) ? '<button type="button" class="b fina pri" data-ag-admin>Criar administrador</button>' : '') +
        (a.ativa ? '<button type="button" class="b fina perigo" data-ag-suspender>Suspender</button>'
          : '<button type="button" class="b fina contorno" data-ag-reativar>Reativar</button>' +
            /* suspensa: derrubar de novo (idempotente) quem ainda ficou com sessão */
            '<button type="button" class="b fina contorno" data-ag-encerrar>Encerrar sessões</button>') + '</div>' +
    '</article>';
  }

  async function montar(alvo) {
    if (!alvo) return;
    alvo.innerHTML = B7.UI.skeleton('lista', { n: 3 });
    let lista;
    try { lista = await B7.DB.agenciasListar(); }
    catch (e) { if (alvo.isConnected) alvo.innerHTML = '<p class="cfg-g-nota">Não foi possível carregar as agências. ' + esc((e && e.message) || '') + '</p>'; return; }
    if (!alvo.isConnected) return;
    alvo.innerHTML = '<section class="ag">' +
      '<div class="ag-topo"><p>Cada agência usa o sistema com os clientes dela. Ela não vê nada da B7.</p>' +
        '<button type="button" class="b pri" data-ag-nova>Nova agência</button></div>' +
      '<div class="ag-lista" data-ag-lista>' + (lista.length ? lista.map(linhaHTML).join('')
        : '<p class="ag-vazio">Nenhuma agência cadastrada ainda.</p>') + '</div></section>';
    const recarregar = () => montar(alvo);
    alvo.querySelector('[data-ag-nova]').onclick = () => janela(null, recarregar);
    lista.forEach(a => {
      const el = alvo.querySelector('[data-ag="' + a.id + '"]');
      if (!el) return;
      el.querySelector('[data-ag-editar]').onclick = () => janela(a, recarregar);
      const adm = el.querySelector('[data-ag-admin]'); if (adm) adm.onclick = () => janelaAdmin(a, recarregar);
      const sus = el.querySelector('[data-ag-suspender]'); if (sus) sus.onclick = () => situacao(a, false, recarregar);
      const rea = el.querySelector('[data-ag-reativar]'); if (rea) rea.onclick = () => situacao(a, true, recarregar);
      const enc = el.querySelector('[data-ag-encerrar]'); if (enc) enc.onclick = () => encerrar(a, enc);
    });
  }

  const camposAdmin = () => '<div class="ag-adm">' +
    '<div><label class="rot" for="ag-adm-nome">Nome</label><input class="campo" id="ag-adm-nome" maxlength="80" autocomplete="off"></div>' +
    '<div><label class="rot" for="ag-adm-usuario">Usuário</label><input class="campo" id="ag-adm-usuario" maxlength="32" autocomplete="off" placeholder="ex.: ana.agencia"></div></div>';
  /* confere nome e usuário do administrador; devolve os campos com problema */
  function faltaAdmin(m) {
    const nome = m.querySelector('#ag-adm-nome'), usu = m.querySelector('#ag-adm-usuario'), falta = [];
    if (!nome.value.trim()) falta.push(nome);
    if (!/^[a-zA-Z0-9._-]{3,32}$/.test(usu.value.trim())) falta.push(usu);
    return falta;
  }
  const msgFalta = (m, falta) => falta.length === 1 && falta[0] === m.querySelector('#ag-adm-usuario')
    ? 'O usuário precisa ter de 3 a 32 letras, números, ponto, hífen ou _.' : 'Preencha os campos marcados.';
  async function criarAdmin(m, agenciaId) {
    const r = await B7.DB.chamarAuth({ acao: 'agencia_primeiro_admin', agencia_id: agenciaId,
      nome: m.querySelector('#ag-adm-nome').value.trim(), username: m.querySelector('#ag-adm-usuario').value.trim() });
    return r;
  }
  const senhaUmaVez = (r, titulo) => { if (B7.Usuarios && B7.Usuarios.mostrarSenha) B7.Usuarios.mostrarSenha(r.username, r.senha, titulo, r.nome); };

  /* agência sem ninguém: cria o administrador */
  function janelaAdmin(a, depois) {
    const m = B7.UI.modal('<h3>Criar administrador</h3>' +
      '<p class="ag-aviso">A primeira conta de "' + esc(a.nome) + '". Ela cadastra o resto da equipe.</p>' + camposAdmin() +
      '<p class="ajuda erro-txt" data-ag-erro></p>' +
      '<div class="acoes"><button type="button" class="b" data-fecha>Cancelar</button>' +
      '<button type="button" class="b pri" data-ag-salvar>Criar administrador</button></div>', { extra: 'ag-janela' });
    const erro = m.querySelector('[data-ag-erro]'), bt = m.querySelector('[data-ag-salvar]');
    bt.onclick = async () => {
      erro.textContent = '';
      m.querySelectorAll('.campo.erro').forEach(c => c.classList.remove('erro'));
      const falta = faltaAdmin(m);
      if (falta.length) { falta.forEach(c => c.classList.add('erro')); erro.textContent = msgFalta(m, falta); falta[0].focus(); return; }
      bt.disabled = true; bt.textContent = 'Criando…';
      try {
        const r = await criarAdmin(m, a.id);
        m.fechar(); depois(); senhaUmaVez(r, 'Administrador criado');
      } catch (e) {
        erro.textContent = (e && e.message) || 'Não foi possível criar.';
        bt.disabled = false; bt.textContent = 'Criar administrador';
      }
    };
  }

  /* Nova agência (a = null) ou Editar */
  function janela(a, depois) {
    const nova = !a;
    const marcados = (a && a.modulos) || [];
    const m = B7.UI.modal('<h3>' + (nova ? 'Nova agência' : 'Editar agência') + '</h3>' +
      '<label class="rot" for="ag-nome">Nome da agência</label>' +
      '<input class="campo" id="ag-nome" maxlength="80" autocomplete="off" data-foco value="' + esc((a && a.nome) || '') + '">' +
      '<span class="rot">Módulos liberados</span>' +
      '<div class="ag-mods-grade">' + MODULOS().map(md => '<label class="ag-mod"><input type="checkbox" data-ag-mod="' + esc(md.id) + '"' +
        (marcados.includes(md.id) ? ' checked' : '') + '><span>' + esc(md.rotulo) + '</span></label>').join('') + '</div>' +
      '<p class="ag-aviso" data-ag-etapas>Liberação por etapas: os módulos marcados já aparecem para a agência, mas ainda não funcionam para ela. Clientes, Linha editorial e Roteiros chegam nas próximas etapas.</p>' +
      (nova ? '<span class="rot">Primeiro administrador</span>' + camposAdmin()
        : '<p class="ag-aviso">As mudanças de módulos valem quando a equipe da agência abrir o sistema de novo.</p>') +
      '<p class="ajuda erro-txt" data-ag-erro></p>' +
      '<div class="acoes"><button type="button" class="b" data-fecha>Cancelar</button>' +
      '<button type="button" class="b pri" data-ag-salvar>' + (nova ? 'Criar agência' : 'Salvar') + '</button></div>',
      { extra: 'ag-janela' });
    const erro = m.querySelector('[data-ag-erro]'), bt = m.querySelector('[data-ag-salvar]');
    const campo = id => m.querySelector('#' + id);
    /* se o administrador falhar depois de a agência ser criada, o segundo clique não cria outra */
    let criadaId = null;
    bt.onclick = async () => {
      erro.textContent = '';
      m.querySelectorAll('.campo.erro').forEach(c => c.classList.remove('erro'));
      const nome = campo('ag-nome').value.trim();
      const modulos = [...m.querySelectorAll('[data-ag-mod]:checked')].map(c => c.dataset.agMod);
      const falta = (nome ? [] : [campo('ag-nome')]).concat(nova ? faltaAdmin(m) : []);
      if (falta.length) {
        falta.forEach(c => c.classList.add('erro'));
        erro.textContent = msgFalta(m, falta);
        falta[0].focus();
        return;
      }
      bt.disabled = true; bt.textContent = 'Salvando…';
      try {
        if (!nova) {
          await B7.DB.agenciaSalvar({ id: a.id, nome, modulos });
          m.fechar(); B7.UI.toast('Agência salva.'); depois();
          return;
        }
        criadaId = await B7.DB.agenciaSalvar({ id: criadaId, nome, modulos, ativa: true });
        const r = await criarAdmin(m, criadaId);
        m.fechar(); depois(); senhaUmaVez(r, 'Agência criada');
      } catch (e) {
        erro.textContent = (criadaId ? 'A agência foi criada, mas o administrador não. ' : '') + ((e && e.message) || 'Não foi possível salvar.');
        bt.disabled = false; bt.textContent = criadaId ? 'Criar o administrador' : (nova ? 'Criar agência' : 'Salvar');
        if (criadaId) depois();
      }
    };
  }

  /* Suspender (ativa = false) ou Reativar */
  async function situacao(a, ativa, depois) {
    const sim = await B7.UI.confirmar(ativa
      ? { titulo: 'Reativar "' + a.nome + '"?', texto: 'As contas da agência voltam a entrar no sistema.', rotulo: 'Reativar' }
      : { titulo: 'Suspender "' + a.nome + '"?', texto: 'Ninguém da agência consegue entrar, e quem está no sistema sai agora. Nada é apagado: reativar devolve o acesso.', rotulo: 'Suspender', perigo: true });
    if (!sim) return;
    try { await B7.DB.agenciaSalvar({ id: a.id, nome: a.nome, modulos: a.modulos || [], ativa }); }
    catch (e) { B7.UI.toast((e && e.message) || 'Não foi possível concluir. Tente de novo.', { tipo: 'erro' }); return; }
    await contas(a, ativa);
    depois();
  }
  /* a situação já mudou no banco; aqui as contas acompanham (pode repetir) */
  async function contas(a, ativa) {
    try {
      await B7.DB.chamarAuth({ acao: ativa ? 'agencia_religar' : 'agencia_derrubar', agencia_id: a.id });
      B7.UI.toast(ativa ? 'Agência reativada.' : 'Agência suspensa. As contas dela saíram do sistema.');
    } catch (e) {
      B7.UI.toast((ativa ? 'A agência foi reativada, mas as contas não foram liberadas. ' : 'A agência foi suspensa, mas as contas não saíram todas. ') + ((e && e.message) || ''),
        { tipo: 'erro', tempo: 12000, acao: 'Tentar de novo', aoClicar: () => contas(a, ativa) });
    }
  }

  /* agência suspensa: encerra de novo as sessões das contas dela (agencia_derrubar pode repetir) */
  async function encerrar(a, bt) {
    bt.disabled = true;
    try {
      await B7.DB.chamarAuth({ acao: 'agencia_derrubar', agencia_id: a.id });
      B7.UI.toast('Sessões da agência encerradas.');
    } catch (e) {
      B7.UI.toast('Não foi possível encerrar as sessões. ' + ((e && e.message) || ''), { tipo: 'erro' });
    }
    bt.disabled = false;
  }

  return { montar };
})();
