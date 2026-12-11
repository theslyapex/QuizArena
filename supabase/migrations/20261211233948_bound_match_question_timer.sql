-- Keep duel question duration within a safe bounded range.
do $$
begin
 if not exists(select 1 from pg_constraint where conname='matches_per_question_seconds_check' and conrelid='public.matches'::regclass) then
  alter table public.matches add constraint matches_per_question_seconds_check check(per_question_seconds between 5 and 60);
 end if;
end $$;