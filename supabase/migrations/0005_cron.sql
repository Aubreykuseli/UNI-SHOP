-- Housekeeping. Requires the pg_cron extension (Database > Extensions).
do $$
begin
  if exists (select 1 from pg_extension where extname = 'pg_cron') then
    perform cron.schedule(
      'cleanup-auth-codes',
      '17 3 * * *',
      $job$ delete from public.auth_codes where created_at < now() - interval '1 day' $job$
    );
  end if;
end $$;
