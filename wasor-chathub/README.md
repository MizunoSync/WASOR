# WASOR ChatHub v6 — Cloudflare (projeto de migração)

Refatoração do arquivo original. Interface Luau, abas de chat, respostas, menções, stickers, tema, diretório, histórico, cache local e ação de moderação de mensagens foram reaproveitados. Não há credencial antiga do Supabase. Não há execução de comandos recebidos do backend. O painel de ações remotas fica indisponível. Localização de jogadores, teleporte entre servidores e histórico de execução/jogos de terceiros não são coletados. O histórico registra participação e, quando autorizado, jogo e executor. 

## Privacidade e diretório · v6.6

O aceite atualizado habilita presença, nome e executor. Hide name usa o apelido de convidado e Hide executor omite o executor. As duas opções estão disponíveis antes de entrar e em Chat. O jogo é compartilhado por padrão após o novo aceite. Hide game interrompe o compartilhamento do jogo independentemente das outras duas opções. Desconectar não apaga registros anteriores. A presença expira em até cinco minutos.

O Worker valida o consentimento v1 e registra mudanças em user_history.event. A migração 0005_activity.sql acrescenta um índice de consulta. History apresenta até 50 eventos por página. Live stats conta cada ID presente uma vez e inclui os dados locais do próprio jogador. Recent stats considera a entrada mais recente de cada ID na página. Os percentuais de executores usam apenas os nomes conhecidos. Os detalhes históricos ausentes não são inferidos.

## Estrutura
- ChatHub_WASOR_v6.lua: cliente integrado à estrutura existente _G.WASOR.
- src/worker.js: API HTTPS, WebSocket hibernável, Durable Object e operações D1.
- migrations/0001_init.sql: banco persistente.
- wrangler.toml: configuração da infraestrutura.
- scripts/provision.mjs: geração offline de credenciais individuais.
- test/backend.test.mjs: testes locais com SQLite e mocks do runtime.

## Instalação atual

[Verificar versão publicada](https://wasor-chathub.wasor-network-07c0bf.workers.dev/health). O domínio e o D1 de produção já estão configurados. O Worker usa o Durable Object Hub e Workers AI com Llama Guard 3. O envio falha se o classificador não aprovar explicitamente. Há um limite adicional de 500 avaliações por dia UTC. Confira o consumo no painel da conta. Não habilite ALLOW_UNMODERATED_TEST em produção.



Os IDs negativos pertencem ao ChatHub. Eles aparecem no diretório e na presença, sem vínculo com personagens. O módulo de tags só associa IDs positivos e nomes correspondentes. Um convidado não herda a conta de administração do PC. A credencial pessoal do fluxo antigo não é lida pelo novo módulo.

O cliente carregado pelos dois loaders está em CompatibleScripts/Chathub.lua. Mantenha ChatHub_WASOR_v6.lua idêntico. O loader GitHub requer o cliente na mesma revisão do projeto.

## Diretório administrativo



Para gerar a versão local execute node wasor-chathub/scripts/build-local.mjs na raiz. A versão de teste usa a mesma infraestrutura de produção. A pasta WASOR_Private não deve ser distribuída.

## Dados migrados

O D1 recebeu 629 perfis com ID válido. Apenas a conta administradora foi habilitada. Há 122 mensagens em salas reservadas com prefixo legacy, inacessíveis pelo chat público. Os 5.161 registros sem ID continuam no backup completo do esquema public. Não atribua IDs fictícios nem confirme identidades apenas pelo nome. Preserve mensagens legacy nas rotinas de retenção.

A tabela legacy_archive guarda blocos do ZIP original criptografado. Guarde uma cópia segura de archive.key e migration.json fora deste computador. Não publique WASOR-Private. Para recuperar o ZIP use Python com cryptography e scripts/recover.py. Ele espera o JSON de uma consulta D1 autorizada com SELECT part,payload FROM legacy_archive ORDER BY part. Aceita uma lista de linhas ou a saída JSON do Wrangler.

## Sessões e operação

O cliente salva uma solicitação pendente antes do primeiro POST /auth/enroll e reutiliza o mesmo request_id após falhas. O backend gera o material de sessão com uma chave aleatória privada do Durable Object e HMAC-SHA256. O D1 guarda hashes. O acesso dura uma hora e a renovação dura 90 dias desde a última rotação. A verificação ocorre nos contatos normais, com cinco minutos de antecedência. POST /auth/refresh exige refresh_token e request_id. A transação condicional troca os hashes e invalida o acesso anterior. Repetir a mesma operação recupera a resposta enquanto aquela geração estiver vigente. Outra operação com a credencial antiga falha. Não registre os corpos das chamadas.

WASOR_Private/chat-guest-v1.json e o arquivo .backup são privados e legíveis por outros scripts do mesmo ambiente. Não compartilhe a pasta. O cliente tenta restaurar o backup, mantém a identidade durante indisponibilidade e interrompe a conexão após recusa definitiva. Se os dois arquivos estiverem corrompidos, restaure uma cópia confiável. Sem armazenamento local funciona apenas na sessão atual. Perder todas as cópias impede recuperar a identidade anônima. Na primeira abertura simultânea em processos distintos não há trava de arquivo entre runtimes.

A rota /ws usa uma primeira mensagem de autenticação. /rpc recebe Bearer individual. As leituras podem passar para HTTPS após uma queda. Um envio sem confirmação não é repetido automaticamente. O cliente usa cursores de mensagens e alterações de presença. Há limites por IP, por conta e por operação. O cadastro permite cinco tentativas por IP por hora. Isso reduz abuso, mas redes compartilhadas podem atingir o limite e múltiplos IPs podem contorná-lo.

As funções de administração dependem de users.role no D1. O cadastro público cria exclusivamente membros. Para suspender uma identidade, defina users.consent=0 e credentials.revoked=1 para o ID interno correto na administração privada do D1. A próxima operação autenticada revalida o acesso. A ferramenta provision.mjs permanece só para manutenção do fluxo legado.

## Manutenção e validação

No diretório wasor-chathub execute npm run check com Node 24. Na raiz rode node tests/overlay.mjs com luau-web disponível. A migração 0003_sessions.sql foi aplicada diretamente pela API ao banco existente. Não recrie o banco nem troque o nome da instância wasor-v1. Antes de outro deploy exporte D1 e salve o Worker e os bindings. Para reverter, restaure a versão anterior do Worker e os módulos anteriores juntos. Mantenha a tabela adicional para preservar as sessões.

A produção respondeu a cadastro com consentimento, repetição, duas rotações concorrentes, rejeição do acesso antigo, reconexão WebSocket, presença e consultas HTTP. O convidado sintético foi desativado. Não houve publicação de mensagens de teste. A simulação Luau cobre a queda de socket e o fallback HTTP. Falta validar no runtime real a abertura por consentimento, o envio moderado, o retorno com o mesmo nome após trocar de servidor e a renovação depois de uma hora. Publicar o Worker não publica arquivos do GitHub.
## Diretório antigo

Aplique 0006_archive.sql antes de atualizar o Worker. A consulta Legacy users exige papel administrativo ou uma autorização de leitura em archive_readers para a identidade interna da sessão. O servidor verifica a permissão em cada página de 50 nomes. A renovação mantém a identidade. Uma nova instalação exige nova autorização. Nunca atribua permissão por nome de exibição. A sessão local é individual e deve permanecer privada.

## Perfis públicos · v6.7

Aplique 0007_public_profiles.sql antes da publicação. public_profiles registra um perfil por ID Roblox público. profile_sessions liga várias identidades internas ao mesmo perfil. A criação de uma sessão mantém um user_id próprio para o controle de acesso. A API consulta o par ID e nome na primeira associação. Isso não comprova posse da conta. Nunca use profile_id como permissão, prova de autoria ou chave de acesso.

Em modo oculto o cliente omite o ID Roblox e o servidor usa um identificador de convidado para aquela sessão. Uma instalação nova precisa de autorização separada para consultar o arquivo administrativo. Sessões antigas, mensagens e eventos preservam os IDs de origem. O diretório e os gráficos usam o perfil público para agrupar as entradas visíveis.
