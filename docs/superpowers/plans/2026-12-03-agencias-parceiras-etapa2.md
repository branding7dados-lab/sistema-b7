# Agências parceiras — Etapa 2 (cadastro da agência, login, convite e menu da parceira): plano de implementação

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:**
- A B7 cadastra uma agência parceira e o primeiro administrador dela, escolhe os módulos e os recursos dela e pode suspendê-la.
- O usuário da parceira entra no sistema, vê só o menu liberado e convida a própria equipe.
- Nada de outra agência aparece para ninguém, nem nas telas nem no `b7-auth`.
- Ainda **nenhum módulo de trabalho** fica liberado para parceira. Clientes, Linha editorial e Roteiros são as etapas 3 a 5.

**Architecture:**
- **Banco:** RPCs de agência só para o administrador pleno da B7. O `sistema_config` e as RPCs de inicialização passam a ser liberados para a parceira por uma lista fechada. `modulos_efetivos`, `tem_acesso_modulo` e `nivel_modulo` passam a cruzar com `agencias.modulos`. O aplicador de migrações passa a rodar a verificação de vazamento **dentro da mesma transação** da migração.
- **`b7-auth`:** fica ciente da agência. Cria contas na agência de quem convida e recusa qualquer ação sobre conta de outra agência. Os poderes de superadministrador e os limites ficam só na B7. Para a parceira, as ações que hoje pedem aprovação são diretas, porque a aprovação fica com ela (decisão do Yury).
- **Front:** uma seção nova "Agências parceiras" em Configurações → Administração. O menu e as configurações da parceira escondem tudo o que é exclusivo da B7.

**Tech Stack:** Postgres (Supabase), SQL/PLpgSQL, Deno edge function, JS puro (sem build), Playwright com mock, Postgres 16 local.

**Spec:** `docs/superpowers/specs/2026-12-01-agencias-parceiras-design.md`, seções 5.5 e 5.8 e decisões 1 a 4. Base pronta (etapa 1): `supabase/sql/zzz396`–`zzz401` e `supabase/sql/AGENCIAS.md`.

## Global Constraints

- B7 = `00000000-0000-0000-0000-0000000000b7`.
- **A B7 nunca vê dados de parceira.** Nem administrador nem superadministrador, nem o `entrar_como`. A tela "Agências parceiras" mostra só totais.
- As aprovações ficam com a parceira: para usuário de parceira, as ações de pessoas e acessos não passam por `limites_admin` nem `super_aprovacoes`.
- A IA continua recusada para parceira nesta etapa, porque a `b7-ia` já recusa. O contador de uso por agência fica para a etapa da IA.
- Toda migração nova segue `supabase/sql/AGENCIAS.md`. Tabela nova ganha a `agencia_camada`. Função nova `security definer` executável por `authenticated` ganha a linha de guarda ou entra em `agencias_funcoes_sem_guarda` com o motivo.
- A partir da zzz402, **migração nova não tem `begin;`/`commit;` próprios**. O aplicador envolve cada uma numa transação junto com a verificação.
- Mensagem de recusa: `Recurso não liberado para a sua agência.`, com 403 na edge e 42501 no SQL.
- Publicação:
  - VERSAO em `js/auth.js` = CACHE em `sw.js`;
  - entrada em `js/novidades.js` só para quem é da B7 (rota `config`);
  - PR com o SQL explicado;
  - ensaio no banco real antes;
  - merge só com o "pode aplicar" do Yury.

## Review Focus

1. **Usuário B7 perdendo algo** (menu, configuração, superadministrador, convite de cliente) porque a regra de parceira pegou a B7. Esperado: B7 idêntica. Testado nas tarefas 3, 4 e 5.
2. **Parceira travando na abertura**: alguma RPC ou chave de inicialização recusada faz o app deslogar ou ficar em branco. Esperado: o app abre com o menu vazio e Configurações → Você. Testado nas tarefas 2 e 5.
3. **`b7-auth` atravessando agência** por um caminho não coberto, por exemplo `cliente_convidar` com um `client_id` da B7, ou `alterar_conta` com o id de um usuário B7. Esperado: 403 `agencia`. Testado na tarefa 4.
4. **Migração com vazamento sendo gravada antes da verificação.** Esperado: o aplicador desfaz tudo. Testado na tarefa 1.
5. **Agência suspensa** com sessão aberta. Esperado: as sessões caem e o login é recusado. Testado nas tarefas 2 e 4.

---

### Task 1: Aplicador com verificação na mesma transação

**Files:**
- Modify: `.github/publicar/aplicar-sql.sh`
- Modify: `testes/sql/aplicar.sh`
- Modify: `supabase/sql/AGENCIAS.md`

**Interfaces:**
- Produces:
  - para arquivos `zzz402` em diante, o aplicador envia `begin; <arquivo>; select public.agencias_exigir_isolamento(); commit;` numa única consulta;
  - um arquivo que contenha `begin;`/`commit;`/`rollback;` próprios, sozinhos na linha e sem diferenciar maiúsculas, é recusado antes de rodar;
  - para `zzz401` e anteriores, nada muda.
- `public.agencias_exigir_isolamento()` é criada na tarefa 2. Até ela existir, o aplicador só roda a verificação se a função existir (`to_regprocedure`).

- [ ] **Step 1: Teste** em `testes/sql/aplicar.sh`.
  - Uma `zzz902_teste_vaza.sql` cria a tabela `vazou(client_id uuid)` com grant e sem camada, num banco com as zzz396 a zzz401 e a função de exigência. Ela é recusada, e a tabela **não existe** depois.
  - Uma migração limpa é aplicada e registrada.
  - Uma migração com `COMMIT;` é recusada sem rodar.
- [ ] **Step 2:** `bash testes/sql/aplicar.sh`. Esperado: FAIL.
- [ ] **Step 3:** Implementar no `aplicar-sql.sh` e documentar a regra em `AGENCIAS.md`.
- [ ] **Step 4:** `bash testes/sql/aplicar.sh` e `bash testes/sql/agencias.sh`. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 2: Banco da etapa 2 (zzz402)

**Files:**
- Create: `supabase/sql/zzz402_agencias_etapa2.sql`
- Test: `testes/sql/agencias-etapa2.test.sql`, que o `agencias.sh` já pega pelo padrão

**Interfaces:**
- Produces:
  - **`public.agencias_exigir_isolamento() returns void`**, `security invoker`, revogada de todos menos postgres. Chama `agencias_verificar()` e faz `raise exception 'vazamento: %'` com os nomes, se vier `erro`.
  - **`public.agencias_listar()`**, só para administrador pleno da B7; os demais recebem 42501. Devolve uma linha por agência, sem a B7: `id`, `nome`, `ativa`, `modulos`, `recursos`, `criada_em`, `usuarios int`, `clientes int`, `conteudos int`. São só contagens.
  - **`public.agencia_salvar(p_id uuid, p_nome text, p_modulos text[], p_recursos jsonb, p_ativa boolean) returns uuid`**, só para administrador pleno da B7.
    - Cria quando `p_id` é nulo; senão atualiza.
    - Nunca aceita o id da B7.
    - Os módulos são validados contra a lista de `zzz393` (`c_modulos`), com nome entre 1 e 80 letras.
  - **`public.minha_agencia_info() returns jsonb`**, para qualquer usuário autenticado: `{id, nome, parceira boolean, modulos text[], recursos jsonb, ativa boolean}` da própria agência. Vai sem guarda e entra em `agencias_funcoes_sem_guarda` com o motivo "só a própria agência".
  - **`modulos_efetivos(uuid)`, `tem_acesso_modulo(text)` e `nivel_modulo(text)`** passam a cruzar com `agencia_tem_modulo(<módulo>)`. Recriar a partir da definição em produção, como na zzz394. Para a B7 o resultado é idêntico.
  - **`sistema_config`:** a `agencia_camada` dessa tabela passa a ser `using (not (select sou_parceira()) or chave = any (array['aparencia','modulos_desligados','recursos','ia','novidades','novidades_ocultas','atualizacao']))`, só leitura. A escrita continua fechada para parceira.
  - **RPCs de inicialização liberadas para parceira:** tirar a linha de guarda pela regex do cabeçalho da `zzz399` e registrar cada uma em `agencias_funcoes_sem_guarda` com o motivo.
    - `sistema_avisos()`: sem dado de cliente. Confirmar lendo a definição em produção.
    - `textos_padrao()`: textos globais.
    - `minhas_acoes()`: só a própria pessoa.
    - Antes de tirar a guarda de qualquer uma, conferir no corpo em produção (sem imprimir o corpo) que ela não lê tabela de cliente. Se ler, ela fica com a guarda, e o front trata a recusa (tarefa 5).
  - **`perfis`:** gatilho `before insert` que recusa `agencia_id` de agência com `ativa = false`.
- Consumes: os helpers da zzz396 e da zzz397; `agencias_verificar()` da zzz401.

- [ ] **Step 1: Teste.**
  - Administrador pleno B7: lista e salva; o administrador de parceira, o coordenador B7 e o portal recebem 42501.
  - Salvar com o id da B7 e salvar com módulo desconhecido são recusados.
  - `minha_agencia_info()` devolve a própria agência para a B7 e para a parceira.
  - Para a parceira: `modulos_efetivos` fica vazio com `modulos = {}` e passa a ter `clientes` quando o módulo é liberado.
  - Para a B7, os mesmos resultados de antes.
  - A parceira lê as chaves liberadas de `sistema_config` e não lê `limites_admin` nem `recado`.
  - `sistema_avisos()`, `textos_padrao()` e `minhas_acoes()` funcionam para a parceira.
  - Perfil novo em agência inativa é recusado.
  - `agencias_verificar()` continua ok.
- [ ] **Step 2:** `bash testes/sql/agencias.sh`. Esperado: FAIL.
- [ ] **Step 3:** Escrever a zzz402 sem `begin;`/`commit;` (tarefa 1). Incluir a zzz402 no `ensaio-agencias.sh`.
- [ ] **Step 4:** `bash testes/sql/agencias.sh` e `bash testes/sql/aplicar.sh`. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 3: Regras de agência puras para o `b7-auth`

**Files:**
- Modify: `supabase/functions/_shared/agencia.ts`
- Test: `testes/agencia-funcoes.test.mjs`

**Interfaces:**
- Produces, como funções puras exportadas:
  - `mesmaAgencia(a: string|null, b: string|null): boolean`: falso se qualquer uma for nula.
  - `ehB7(agenciaId: string|null): boolean`.
  - `recusaCruzada(autorAg: string|null, alvoAg: string|null): Response|null`: 403 `{ok:false, categoria:'agencia', erro:'Recurso não liberado para a sua agência.'}` se não for a mesma agência.
  - `limiteParaAgencia(autorAg: string|null, limite: 'livre'|'aprovacao'|'bloqueado'): 'livre'|'aprovacao'|'bloqueado'`: para parceira devolve sempre `'livre'`; para a B7 devolve o limite recebido.

- [ ] **Step 1: Teste** das quatro funções, com B7, parceira, nulo e parceira A × parceira B.
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar o teste e `npm test`. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 4: `b7-auth` ciente da agência

**Files:**
- Modify: `supabase/functions/b7-auth/index.ts`
- Test: `testes/b7-auth-agencia.test.mjs`. Rodar o handler com um cliente Supabase falso, se o arquivo permitir importar o handler. Se não permitir, extrair as decisões para `_shared/agencia.ts` (tarefa 3) e testar o caminho de cada ação com um falso mínimo. Explicar no relatório o que ficou sem teste automático.

**Interfaces:**
- Consumes: a tarefa 3; `agenciaDe()` existente.
- Produces, por ação. `autorAg` = agência do autor e `alvoAg` = agência do alvo, as duas lidas com o service role.
  - **`login`, `ponte`, `login_2fa*`:** depois de identificar a pessoa, agência com `ativa = false` faz o login ser recusado com `categoria:'agencia_suspensa'` e a mensagem `Esta agência está suspensa. Fale com a B7.`.
  - **`criar_usuario` e `cliente_convidar`:** a conta nova recebe `agencia_id = autorAg`. Em `cliente_convidar`, o cliente precisa ser da `autorAg`; se não for, `recusaCruzada`.
  - **`alterar_conta`, `redefinir_senha`, `excluir_conta`, `entrar_como`, `avatar_de`, `seg_resetar`, `cliente_nova_senha`, `cliente_remover`:** `recusaCruzada(autorAg, alvoAg)` antes de qualquer mudança.
  - **`listar_usuarios`:** filtra `perfis` por `agencia_id = autorAg`, e os vínculos e exceções só desses perfis.
  - **`excluir_conta`:** a contagem de "último administrador ativo" passa a ser por agência.
  - **`super_*` e `recuperar_admin`:** recusados para parceira. Os alvos de `super_derrubar_todos` passam a ser só os perfis da B7.
  - **Limites:** `limiteParaAgencia(autorAg, limiteDe(...))`, então parceira nunca vai para `pedirAprovacao`.
  - **Nova ação `agencia_primeiro_admin`**, só para administrador pleno da B7: `{agencia_id, nome, username}`. A agência precisa existir, não ser a B7 e estar ativa. Cria a conta com `papel:'admin'`, `eh_admin:true` e `agencia_id` = a escolhida, e devolve o usuário e a senha provisória, como `criar_usuario` já faz.
  - **Nova ação `agencia_derrubar`**, só para administrador pleno da B7: `{agencia_id}`. Encerra as sessões de todos os perfis dessa agência. É chamada pelo front ao suspender.

- [ ] **Step 1: Teste**, um caso por item acima, mais:
  - o usuário B7 continua passando em todas as ações (Review Focus 1);
  - `cliente_convidar` com um `client_id` da B7 chamado por parceira recebe 403 (Review Focus 3).
- [ ] **Step 2:** Rodar. Esperado: FAIL.
- [ ] **Step 3:** Implementar com o menor diff possível, no estilo do arquivo.
- [ ] **Step 4:** Rodar o teste e `npm test`. Esperado: PASS.
- [ ] **Step 5: Commit.**

### Task 5: Front: tela "Agências parceiras", menu e configurações da parceira

**Files:**
- Create: `js/agencias.js`, registrado no `index.html` e na `CASCA` do `sw.js`
- Create: `styles/espectro/agencias.css`, registrado no `index.html` e no `sw.js`
- Modify: `js/dashboard.js`, com uma entrada nova em `SECOES` no bloco `adm`, id `agencias`
- Modify: `js/permissoes.js`, `js/auth.js`, `js/topo.js`, `js/database.js`
- Test: `testes/agencias-tela.test.mjs` (Playwright com mock, no molde de `testes/cadastro.test.mjs`), adicionado ao `npm test`

**Interfaces:**
- Consumes: as RPCs da tarefa 2 e as ações `agencia_primeiro_admin` e `agencia_derrubar` da tarefa 4.
- Produces:
  - `B7.DB.agenciasListar()`, `B7.DB.agenciaSalvar(d)` e `B7.DB.minhaAgencia()`, nos padrões de `database.js`.
  - `B7.Auth.agencia()`, que devolve o `minha_agencia_info()` carregado na abertura junto com `minhaSessao()`, e `B7.Auth.ehParceira()`.
  - `B7.Perm.modulosEfetivos()` cruza com `B7.Auth.agencia().modulos` quando é parceira. O administrador da parceira deixa de "ver tudo".
  - Escondidos para parceira:
    - o menu e o item "Super admin" (`topo.js:436`);
    - as seções de Configurações exclusivas da B7: `sis-equipe`, `saude`, `pacotes`, todas as `super-*`, Núcleo 7, WhatsApp e Financeiro.
    - Continuam: Você, Pessoas e Funções (equipe dela).
  - **Seção "Agências parceiras"**, visível só para administrador pleno da B7, isto é, quando `podeConfig` existente for verdadeiro e não for parceira:
    - **Lista** com nome, situação (Ativa ou Suspensa), módulos liberados e os totais (usuários, clientes, conteúdos).
    - **Botão "Nova agência"** abre uma janela com nome, módulos (caixas de marcar dos 18, todas desmarcadas por padrão) e o primeiro administrador (nome e usuário).
      - Ao salvar, chama `agenciaSalvar` e depois `agencia_primeiro_admin`.
      - Mostra o usuário e a senha provisória uma vez, com o botão "Copiar".
    - **Editar** abre os módulos e o nome.
    - **Suspender e Reativar**: suspender pede confirmação, chama `agenciaSalvar({ativa:false})` e depois `agencia_derrubar`.
    - **Visual Espectro:** regras com `html[data-identidade="espectro"]`, seguindo `componentes.css`.
- Versão: VERSAO e CACHE, mais uma entrada em `js/novidades.js` com rota `config` e só para administrador: "Agências parceiras: cadastre uma agência que usa o sistema com a marca de vocês, sem ver os seus clientes".

- [ ] **Step 1: Teste.**
  - Administrador pleno B7: a seção aparece; cria uma agência com 0 módulos; a senha provisória aparece uma vez; os totais aparecem; suspender pede confirmação e chama as duas coisas.
  - Coordenador B7: não vê a seção.
  - **Abertura como administrador de parceira** (mock de `minha_agencia_info` com `parceira:true, modulos:[]`): o app abre sem erro de JS, o menu sem módulos de trabalho, sem "Super admin" e sem as seções exclusivas da B7; Configurações → Você abre (Review Focus 2).
  - A mesma parceira com `modulos:['clientes']`: aparece Clientes no menu.
  - Usuário B7 comum: o menu é idêntico ao de antes (lista de itens comparada com a de antes da mudança, Review Focus 1).
- [ ] **Step 2:** `cd testes && node agencias-tela.test.mjs`. Esperado: FAIL.
- [ ] **Step 3:** Implementar.
- [ ] **Step 4:** Rodar o teste e `cd testes && npm test`. Esperado: PASS. Rodar também `testes/qa/espectro-print.mjs` da seção, para print.
- [ ] **Step 5: Commit.**

### Task 6: Publicar com aprovação

- [ ] **Step 1:** Rodar tudo: `bash testes/sql/agencias.sh`, `bash testes/sql/aplicar.sh`, `bash testes/sql/modulos.sh` e `cd testes && npm test`.
- [ ] **Step 2:** Ensaio no banco real com o OK do Yury: `ensaio-agencias.yml` com `ref` igual ao ramo. Conferir:
  - a `zzz402` aplica;
  - a verificação dá ok;
  - as 3 RPCs de inicialização saíram da guarda, ou não, e por quê.
- [ ] **Step 3:** PR com o SQL explicado, o resultado do ensaio e o roteiro de conferência: criar uma agência de teste, entrar com o administrador dela, ver o menu vazio, convidar uma pessoa, suspender e ver a sessão cair. Ao final, excluir a agência de teste ou deixá-la suspensa, conforme o Yury preferir.
- [ ] **Step 4:** Merge após o "pode aplicar". Acompanhar `sql`, `funcoes` e `Site`.
