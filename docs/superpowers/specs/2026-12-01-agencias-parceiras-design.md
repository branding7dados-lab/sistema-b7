# Agências parceiras — vender o Sistema B7 sem expor os clientes da B7

Data: 01/12/2026 · Status: respostas do Yury incorporadas — aguardando aprovação do documento

## 1. Intenção

A B7 vai começar a comercializar o próprio sistema para outras agências: 3 a 5 no começo.

A agência compradora, chamada aqui de **agência parceira**, usa o mesmo sistema, no mesmo endereço e no mesmo banco. Ela cadastra a equipe dela e os clientes dela, cria linhas editoriais e roteiros, e pode dar acesso ao portal para os clientes dela, do mesmo jeito que a B7 faz hoje.

Ela **nunca** enxerga nada da B7: clientes, conteúdos, roteiros, equipe, conversas, financeiro, configurações.

A equipe B7 decide, para cada parceira, quais módulos e recursos ela tem, inclusive a IA.

Nas palavras do Yury: "a única coisa que eu não quero que ela tenha acesso é o nosso banco de dados […] aos nossos clientes que a gente tem hoje".

## 2. Objetivos, fora de escopo e o que seria fracasso

**Objetivos**
- A B7 cadastra uma agência parceira e o primeiro usuário (administrador) dela.
- A parceira cadastra a própria equipe e os próprios clientes, e dá acesso ao portal para esses clientes.
- Primeira entrega: os módulos **Clientes**, **Linha editorial** e **Roteiros** funcionando para a parceira, isolados.
- A B7 liga e desliga módulos e recursos por parceira. Módulo desligado some da tela e é **bloqueado no banco**, não só escondido.

**Fora de escopo agora**
- Cópia separada do sistema por agência. Foi descartada pelo Yury: mesmo sistema, mesmo banco.
- Cobrança e mensalidade dentro do sistema.
- Marca própria da parceira. O sistema continua com a marca de vocês.
- Os demais módulos para parceiras: Gravações, Edição de vídeo, Design, Produção (kanban), WhatsApp, Financeiro, Operações, Site, Oportunidades, Trends, Calendário, Publicações, Aprovações. Ficam **fechados** para parceira até serem blindados um a um.

**Fracasso, mesmo que "funcione"**
- Qualquer dado da B7 aparecer para uma parceira, por tela, consulta direta à API, tempo real, arquivo no Storage ou IA.
- Uma parceira ver dados de outra parceira.
- A experiência de quem já usa o sistema mudar: equipe B7 ou clientes da B7 no portal.

## 3. Restrições do projeto

- Produção real, banco único (`rartcafydsaocdzshqcx`). Migrações `supabase/sql/zzzNNN_*.sql` são aplicadas sozinhas no merge (`.github/workflows/sql.yml`). Não existe banco de testes.
- O acesso hoje é decidido por funções sem contexto de linha: `sou_equipe()`, `sou_equipe_interna()`, `sou_admin()`, `sou_admin_pleno()` e `meu_papel()`, todas sobre `perfis.papel`. "Equipe" significa "equipe B7 vê tudo".
- Números do inventário:

  | Item | Quantidade |
  |---|---|
  | Tabelas | ~136 |
  | `create policy` | ~197 |
  | Views | 26 (algumas sem `security_invoker`) |
  | Funções `public.*` | ~408 (boa parte `security definer`) |
  | Edge functions | 13 |
  | Políticas no Storage | algumas |

- O repositório já usa políticas `as restrictive` (`migration_acoes.sql`). O padrão é conhecido.
- Mudanças de acesso a dados exigem explicar o SQL ao Yury e esperar confirmação antes de aplicar.

## 4. Caminhos considerados

| Caminho | Como seria | Por que ficou de fora / foi escolhido |
|---|---|---|
| A. Uma cópia do sistema por agência | Projeto Supabase e endereço próprios | Isolamento total, mas descartado pelo Yury: quer o mesmo sistema |
| B. Reescrever as ~197 políticas, uma a uma, com o filtro de agência | Cada política existente ganha "e o cliente é da minha agência" | Muito trabalho, e uma política esquecida vaza dado |
| **C. Escolhido: "dono" no cliente + uma camada restritiva por cima + parceira fechada por padrão** | As políticas existentes não mudam. Cada tabela ganha **uma** política `as restrictive`, que o Postgres soma com "E" a todas as outras, com o filtro de agência. Para a parceira, tudo começa fechado e só abre o que foi liberado e testado | Pouca mudança em código existente. Para a equipe B7 e o portal o resultado é idêntico ao de hoje. Esquecer algo **bloqueia** em vez de vazar |

## 5. Como funciona (decidido)

### 5.1 Dono dos dados
- Tabela nova **`agencias`** com:
  - `id`, `nome`, `ativa`, `criada_em`;
  - `modulos text[]` (os mesmos ids de `B7.Perm.MODULOS`);
  - `recursos jsonb` (por exemplo `{"ia": true}`).
- A **B7 é uma linha dessa tabela**, com id fixo.
- `perfis.agencia_id` e `clientes.agencia_id` passam a ser obrigatórios e apontam para `agencias`. Tudo o que já existe é preenchido com a B7.
- Cliente novo herda a agência de quem cria. Usuário convidado herda a agência de quem convida. Isso é garantido no banco (gatilho), não na tela.
- Helpers `security definer`:
  - `minha_agencia()`;
  - `sou_parceira()` (= `minha_agencia() <> B7`);
  - `agencia_tem_modulo(text)`;
  - `cliente_da_minha_agencia(uuid)`.

### 5.2 A camada restritiva (o coração)
- **Toda tabela com dado de cliente** ganha uma política `as restrictive`:
  - se a tabela tem `client_id`: `using/with check (cliente_da_minha_agencia(client_id))`;
  - se não tem, chega ao cliente pelo pai (slides → conteúdos, cenas → roteiros, ...).
- Para usuários do portal (papel `cliente`) a regra devolve verdadeiro: o portal já é limitado pelas políticas de hoje. Mesmo assim, nenhum cliente de portal é de outra agência.
- Isso vale para **todas** as tabelas, não só para os três módulos. A equipe B7 também passa a ver só os clientes da B7, então os clientes das parceiras não aparecem nas telas da B7.
- **Tabelas sem cliente** (configurações, financeiro, WhatsApp, pacotes, notificações, ...) ganham `as restrictive using (not sou_parceira())`. Fechadas para parceira.
- `perfis`: cada um vê só os perfis da própria agência.

### 5.3 Parceira fechada por padrão
- Para a parceira, uma tabela de módulo só abre se o módulo estiver em `agencias.modulos` **e** a tabela estiver na lista revisada daquele módulo.
- Uma tabela que ninguém revisou fica fechada para parceira.

### 5.4 O que fura a camada restritiva, e como fica
1. **Views.** Uma view sem `security_invoker` roda como dono e ignora as políticas. Toda view passa a `security_invoker = on`. Onde não puder, a view filtra por `cliente_da_minha_agencia`. Ver o risco 5 na seção 7.
2. **Funções `security definer`** (RPCs). Também ignoram as políticas.
   - Toda RPC chamável por `authenticated` ganha, no começo, a guarda `exige_acesso(modulo)`: parceira só passa se o módulo estiver liberado.
   - As RPCs dos três módulos liberados também filtram por agência no corpo.
   - Ordem do trabalho: primeiro **bloquear parceira em todas**, de forma mecânica. Depois revisar e liberar as dos três módulos.
3. **Edge functions** com `service_role` (`b7-ia`, `n7-*`, `wa-*`, `site-*`, ...).
   - Bloqueiam parceira, com exceção da `b7-ia`.
   - A `b7-ia` confere o recurso `ia` da agência e, quando recebe `client_id`, se o cliente é da agência de quem pediu.
4. **Storage.** As políticas dos buckets com arquivo de cliente (logos, arquivos de design, ...) recebem o mesmo filtro. Buckets fora dos três módulos ficam fechados para parceira.
5. **Tempo real.** Respeita RLS (`postgres_changes`). Não precisa de nada além da camada restritiva.
6. **`sou_admin_pleno()`** (configurações do sistema inteiro) passa a ser falso para parceira. O administrador da parceira administra só a própria agência.

### 5.5 Telas
- **B7 → nova tela "Agências parceiras"** (só administrador pleno da B7):
  - criar agência;
  - criar o primeiro usuário administrador dela;
  - marcar módulos e recursos;
  - suspender (`ativa = false` bloqueia o login de todos os usuários dela).
- **Parceira:**
  - o menu mostra só os módulos liberados, reaproveitando a lógica de `B7.Perm` e dos "módulos desligados" (zzz393), agora por agência;
  - o administrador da parceira convida a equipe e cria acessos de portal para os clientes dela, pelas mesmas telas de hoje;
  - opções da B7 que não fazem sentido para parceira (integração Núcleo 7, WhatsApp, Financeiro, configurações do sistema) não aparecem.
- **Roteiros sem o módulo Gravações:** a parceira usa o **banco de roteiros** do cliente (`#/gravacao/banco-<cliente>/roteiros`) e o vínculo roteiro ↔ criativo da Linha editorial. A agenda de gravações fica fechada.

### 5.6 Prova de que não vaza
- Uma migração de verificação roda no próprio banco de produção **dentro de uma transação que sempre é desfeita**. Ela:
  - cria uma agência de teste, um usuário dela, um cliente dela e dados nos três módulos;
  - finge ser esse usuário (`set local role authenticated` + `request.jwt.claims`);
  - confere que **zero** linhas da B7 aparecem em cada tabela, view e RPC liberada;
  - confere que as não liberadas dão erro ou vêm vazias;
  - faz o mesmo fingindo ser um usuário B7 e confere que nada da parceira aparece.
- Se algo vazar, a migração falha, o workflow `sql` fica vermelho e o site **não publica**.
- Essa verificação roda a cada migração nova daqui para frente.
- Mais os testes de tela (Playwright com mock) para menu, tela de Agências e convite.

### 5.7 Ordem de entrega
1. **Base:**
   - `agencias`, colunas, helpers;
   - camada restritiva em todas as tabelas;
   - parceira fechada em tudo: tabelas, views, RPCs, edge functions, Storage;
   - verificação de vazamento.
   - Para a B7 nada muda: ela é a única agência.
2. **Tela "Agências parceiras"** e o login, o convite e o menu da parceira.
3. Liberar **Clientes**, com o portal dos clientes dela.
4. Liberar **Linha editorial**.
5. Liberar **Roteiros** (banco de roteiros).
6. Cada liberação estende a verificação de vazamento.

## 5.8 Decisões tomadas por mim (Claude), para o Yury conferir
- **`sistema_config` continua global.** A parceira lê só as chaves de aparência e de segurança (política de 2FA). As chaves da B7 (textos internos, `limites_admin`, integrações) ficam fechadas por uma lista de chaves permitidas.
- **Módulos da parceira.** O que a parceira vê é `agencias.modulos` **menos** o que a B7 desligou no sistema inteiro: um módulo desligado globalmente some para todos.
- **Gatilhos que escrevem em módulos fechados** (ex.: `conteudos.status` → `status_itens`) continuam rodando. As linhas nascem com o `client_id` da parceira e ficam invisíveis para ela, porque o módulo está fechado, e para a B7, por causa da camada restritiva. As telas da B7 não mudam.
- **Agência de um usuário novo.** Contas são criadas pela edge function `b7-auth` com `service_role`, então um gatilho não sabe quem convidou. A `b7-auth`:
  - descobre a agência de quem está convidando a partir do perfil dessa pessoa, no servidor;
  - ou, no caso do primeiro administrador de uma parceira, usa a agência escolhida pelo administrador pleno da B7.
  
  Em seguida grava `agencia_id` no perfil novo. O banco só confere: perfil sem agência é recusado.
- **`b7-auth` é atualizada, não bloqueada.** A parceira precisa dela para login, convite e acesso ao portal. As ações `listar_usuarios`, `alterar_conta` e `entrar_como` recusam cruzar agências.
- **Aprovação antes do merge.** Cada PR que muda acesso a dados traz o SQL explicado em português na descrição. O merge (que aplica no banco) só acontece depois do "pode aplicar" do Yury naquele PR.

## 6. Decisões do Yury (01/12/2026)
1. **A B7 nunca vê os dados de uma parceira.**
   - A camada restritiva não tem exceção para a B7: nem administrador pleno, nem superadministrador.
   - O `entrar_como` da `b7-auth` recusa entrar em conta de outra agência.
   - A tela "Agências parceiras" mostra só números de uso: quantos clientes, usuários e conteúdos. Esses números são contados por uma RPC que devolve apenas totais.
2. **As aprovações ficam dentro da parceira.**
   - O administrador da parceira aprova os pedidos da própria agência: criar conta, mudar acesso, apagar cliente.
   - Nada vai para os superadministradores da B7.
   - `perfis.superadmin`, `limites_admin`, `super_aprovacoes` e `super_derrubar_todos` passam a valer por agência. Os poderes dos superadministradores da B7 alcançam só a B7.
3. **IA: usa as chaves da B7, com contador de uso por agência e sem limite na primeira versão.**
   - A `b7-ia` grava o uso com `agencia_id`.
   - A tela "Agências parceiras" mostra o consumo do mês.
   - As tabelas de memória e contexto da IA recebem a camada restritiva, como qualquer dado de cliente.
4. **Marca:** continua "Sistema B7". É a leitura do Claude e não foi contestada.

## 7. Riscos

1. **Volume de funções `security definer`.** O bloqueio mecânico é seguro, mas pode quebrar alguma tela da B7 se uma guarda for colocada errada. A verificação também roda fingindo ser usuário B7 para pegar isso.
2. **Desempenho.** A política restritiva chama `cliente_da_minha_agencia()` por linha. Mitigação: helpers `stable` com `(select ...)` em cache e índice em `clientes(agencia_id)`. Medir nas listas grandes (Produção com ~300 cartões).
3. **Schema fora do controle de versão.** Parte do banco pode ter sido criada à mão. A base precisa de uma introspecção (listar todas as tabelas, views, políticas e funções reais) antes de escrever as políticas, e não confiar só em `supabase/sql/`.
4. **Usuário em duas agências.** Não é suportado: um perfil pertence a uma agência só.
5. **Views com `security_invoker` mudam de comportamento** para quem dependia delas como dono, por exemplo views que juntam tabelas que o usuário não lê direto. Cada uma deve ser conferida com usuário B7, cliente de portal e parceira.

## 8. O que fica para quem for construir

- Nomes exatos de funções e políticas, e a ordem das migrações dentro de cada fase.
- A lista de tabelas de cada módulo, a partir da introspecção.
- Como fingir usuário na verificação, dentro das possibilidades do `aplicar-sql.sh`.
- O desenho da tela "Agências parceiras", dentro do visual Espectro.
