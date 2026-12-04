# Migração do Vercel — o que quebra e em que ordem fazer

Movido de `planilhadocevenenomoda.vercel.app` (conta antiga, pausada) para `doce-veneno-estoque`
(time `johnuntilthenprojects`). Criado em 04/12/2026; desde 04/12 responde em `planilhadocevenenomoda.vercel.app`, o mesmo domínio do projeto antigo.

## 1. O que NÃO depende do domínio (não precisa mexer)

| Peça | Por quê |
|---|---|
| **Supabase** (banco, storage, fotos) | credenciais em env; o domínio do Vercel não entra na conta |
| **Token da Nuvemshop** (`NUVEMSHOP_TOKEN`) | chamadas de saída para `api.nuvemshop.com.br` |
| **Fotos dos produtos** | a Nuvemshop baixa de URLs públicas do **Supabase**, não do Vercel |
| **Chaves VAPID da Web Push** | ficam na tabela `push_config` do banco, não no env |
| **Senhas dos usuários** | hash no banco |
| **Link do produto na loja** | aponta para `www.docevenenomoda.com.br` (domínio real da loja) |

## 2. O que QUEBRA se não fizer (silenciosamente)

| # | Peça | Onde está | Se ficar errado |
|---|---|---|---|
| 1 | **`APP_URL`** | env do Vercel; default no `server.js:20` | webhooks, links de "esqueci a senha" e assunto da push apontam para o projeto pausado |
| 2 | **Job do pg_cron** | `supabase/migrations/20261028030000_nuvemshop_auto.sql:29` | a sincronização automática de 2 em 2 min **para** — e ninguém percebe |
| 3 | **Webhooks registrados na Nuvemshop** | dentro da loja | pedidos pagos deixam de chegar |
| 4 | **`JWT_SECRET`** | env | se **mudar**, a chave do webhook (`HMAC(JWT_SECRET,'nuvemshop-webhook')`) muda → **todos os webhooks passam a 401** e todos os usuários são deslogados |

O item 4 é o mais traiçoeiro: **copiar o mesmo `JWT_SECRET`**, não gerar outro.

## 3. Variáveis de ambiente do projeto novo

| Variável | Observação |
|---|---|
| `SUPABASE_URL` | igual à antiga |
| `SUPABASE_SERVICE_KEY` | igual à antiga (service role) |
| `JWT_SECRET` | **copiar idêntico** — não gerar |
| `ADMIN_EMAILS` | lista separada por vírgula |
| `ADMIN_EMAIL` | usado em alguns avisos |
| `APP_URL` | **novo** domínio, ex. `https://planilhadocevenenomoda.vercel.app` |
| `EMAIL_SERVICE`, `EMAIL_USER`, `EMAIL_PASS` | iguais (senha de app do Gmail) |
| `NUVEMSHOP_TOKEN`, `NUVEMSHOP_STORE_ID` | iguais |
| `CRON_SECRET` | usado pelo cron de backup da Vercel (`/api/cron/backup`) |

`PORT` e `NODE_ENV` são automáticos. VAPID não vai no env.

## 4. Ordem de execução (não inverter)

1. **Copiar as envs** no projeto novo, com `APP_URL` já no domínio novo.
2. **Deploy de produção** e testar: `/` (HTML), `/js/app.js` (cache HIT), `/api/pecas` (401 sem token).
3. **Conferir o cron da Vercel**: `vercel crons ls` deve listar `/api/cron/backup`.
4. **Atualizar o pg_cron no Supabase** (SQL abaixo) e rodar o job uma vez à mão.
5. **Conferir os webhooks** na Nuvemshop: devem existir 4 (ou os `EVENTS` do código) apontando para o host novo.
6. **Só então** remover/desligar o projeto antigo.

## 5. pg_cron — NENHUMA mudança necessária

O job chama `https://planilhadocevenenomoda.vercel.app/api/cron/nuvemshop`. Como o **domínio foi
movido** para o projeto novo (em vez de trocado por outro), o mesmo endereço já aponta para o
projeto certo — o `cron_config.secret` também é o mesmo, porque o banco não mudou.

Verificado em 04/12/2026: `POST /api/cron/nuvemshop` no domínio novo, com o segredo do banco,
responde `200 {"webhooks":"ok","webhooksRemovidos":0,"erros":[]}`.

O SQL equivalente ficou registrado em `supabase/migrations/20261204190000_cron_dominio_novo.sql` só
como documentação; não precisa rodar.

Depois, no app, abrir a aba Nuvemshop e rodar "Sincronizar" uma vez — o próprio cron
`/api/cron/nuvemshop` recria os webhooks que faltarem e **remove os de `*.vercel.app` de outro host**
(limpeza adicionada no `nuvemshop.js`, só afeta `.vercel.app`, nunca domínio próprio).

## 6. Rollback

O projeto antigo continua existindo. Se o novo falhar: reaponte o `APP_URL` e o pg_cron para o
domínio antigo (se ele ainda estiver pausado, é preciso reativar) e os webhooks voltam no próximo ciclo
de 2 min.

## 7. Checklist final

- [ ] `JWT_SECRET` copiado (não regenerado)
- [ ] `APP_URL` = host novo
- [ ] 10 envs criadas no projeto novo
- [ ] deploy de produção OK
- [ ] `/api/pecas` responde 401 (e não 500)
- [ ] pg_cron com a URL nova (`select * from cron.job`)
- [ ] execução manual do cron devolve `webhooks: ok` ou `recriados`
- [ ] webhooks na Nuvemshop só com o host novo
- [ ] um pedido de teste pago aparece no site
- [ ] troca de estoque de uma peça sobe para a loja em até 2 min
