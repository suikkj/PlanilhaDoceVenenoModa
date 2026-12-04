-- Move o job do pg_cron para o projeto novo da Vercel.
-- Sem isso a sincronização de produtos, a recuperação de pedidos perdidos e a
-- recriação de webhooks continuam indo para o endereço antigo (silenciosamente).
select cron.unschedule('nuvemshop-sync');

select cron.schedule('nuvemshop-sync', '*/2 * * * *', $$
  select net.http_post(
    url := 'https://planilhadocevenenomoda.vercel.app/api/cron/nuvemshop',
    headers := jsonb_build_object(
      'Authorization', 'Bearer ' || (select secret from public.cron_config where id = 1),
      'Content-Type', 'application/json'),
    body := '{}'::jsonb, timeout_milliseconds := 30000)
$$);
