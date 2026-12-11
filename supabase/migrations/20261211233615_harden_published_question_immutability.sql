-- Strengthen the publication guard and preserve source/option evidence.
CREATE OR REPLACE FUNCTION private.guard_published_question_options()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_question_id uuid;
begin
  if tg_op='DELETE' then v_question_id:=old.question_id; else v_question_id:=new.question_id; end if;
  if exists(select 1 from public.questions q where q.id=v_question_id and q.status='published') then
    raise exception 'Options of a published question are immutable; create a new question version' using errcode='55000';
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_published_question_sources()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_question_id uuid;
begin
  if tg_op='DELETE' then v_question_id:=old.question_id; else v_question_id:=old.question_id; end if;
  if tg_op in ('UPDATE','DELETE') and exists(
    select 1 from public.questions q where q.id=v_question_id and q.status='published'
  ) then
    raise exception 'Evidence attached to a published question is immutable' using errcode='55000';
  end if;
  if tg_op='DELETE' then return old; else return new; end if;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_question_publication()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_option_count integer; v_correct_count integer; v_primary_source_count integer;
begin
  if tg_op='UPDATE' and old.status='published' and (
    new.prompt_fa is distinct from old.prompt_fa or
    new.explanation_fa is distinct from old.explanation_fa or
    new.category_id is distinct from old.category_id or
    new.difficulty is distinct from old.difficulty or
    new.content_version is distinct from old.content_version
  ) then
    raise exception 'Published question content is immutable; create a new version instead' using errcode='55000';
  end if;
  if new.status='published' then
    if new.reviewed_at is null or nullif(btrim(new.reviewed_by),'') is null then
      raise exception 'A published question requires editorial review metadata' using errcode='23514';
    end if;
    if char_length(btrim(new.explanation_fa))<20 then
      raise exception 'A published question requires a useful explanation' using errcode='23514';
    end if;
    select count(*),count(*) filter(where is_correct)
      into v_option_count,v_correct_count
    from public.question_options where question_id=new.id;
    if v_option_count<>4 or v_correct_count<>1 then
      raise exception 'A published question must have exactly four options and exactly one correct answer' using errcode='23514';
    end if;
    select count(*) into v_primary_source_count
    from public.question_sources qs
    join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
    where qs.question_id=new.id and qs.supports_answer=true
      and ks.trust_level='primary' and ks.is_active=true;
    if v_primary_source_count<1 then
      raise exception 'A published question requires at least one approved primary source supporting its answer' using errcode='23514';
    end if;
  end if;
  return new;
end;
$function$;
drop trigger if exists questions_publication_guard on public.questions;
create trigger questions_publication_guard before insert or update on public.questions for each row execute function private.guard_question_publication();
drop trigger if exists question_options_publication_guard on public.question_options;
create trigger question_options_publication_guard before insert or update or delete on public.question_options for each row execute function private.guard_published_question_options();
drop trigger if exists question_sources_publication_guard on public.question_sources;
create trigger question_sources_publication_guard before update or delete on public.question_sources for each row execute function private.guard_published_question_sources();
