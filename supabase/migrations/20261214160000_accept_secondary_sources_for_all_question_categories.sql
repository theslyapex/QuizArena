-- Treat every active, curated secondary source as valid evidence for every
-- question category. Wikipedia (fa.wikipedia.org) remains classified as
-- secondary; it is not relabeled as a primary source.
--
-- Publication still requires:
--   * an active source attached to the question,
--   * supports_answer = true,
--   * editorial review metadata,
--   * a useful explanation,
--   * exactly four options and exactly one correct answer.
--
-- Apply the same source policy to all gameplay question-selection paths so
-- published questions remain available in duels and clan challenges.

do $migration$
declare
  r record;
  v_definition text;
  v_updated integer := 0;
begin
  for r in
    select p.oid
    from pg_proc p
    join pg_namespace n on n.oid = p.pronamespace
    where p.prokind = 'f'
      and n.nspname in ('public', 'private')
      and pg_get_functiondef(p.oid) like '%ks.trust_level=''primary''%'
  loop
    v_definition := pg_get_functiondef(r.oid);
    v_definition := replace(
      v_definition,
      'ks.trust_level=''primary''',
      'ks.trust_level in (''primary'',''secondary'')'
    );
    execute v_definition;
    v_updated := v_updated + 1;
  end loop;

  if v_updated <> 5 then
    raise exception 'Expected to update 5 source-policy functions, updated %', v_updated;
  end if;
end
$migration$;
