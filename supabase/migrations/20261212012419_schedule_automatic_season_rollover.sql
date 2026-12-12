create extension if not exists pg_cron;
select cron.schedule(
  'quiz-arena-season-rollover',
  '*/5 * * * *',
  'select private.ensure_current_season();'
);
