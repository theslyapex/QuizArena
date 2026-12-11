-- Persist publication timestamp and lock all content/evidence after first publication.
alter table public.questions add column if not exists published_at timestamptz;
update public.questions set published_at=coalesce(reviewed_at,created_at)
where status='published' and published_at is null;
CREATE OR REPLACE FUNCTION private.guard_knowledge_source_deactivation()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
begin
  if old.is_active=true and new.is_active=false and exists(
    select 1 from public.question_sources qs
    join public.questions q on q.id=qs.question_id
    where qs.knowledge_source_id=old.id and q.published_at is not null
  ) then
    raise exception 'A source referenced by published questions cannot be deactivated'
      using errcode='55000';
  end if;
  return new;
end;
$function$;

CREATE OR REPLACE FUNCTION private.guard_published_question_options()
 RETURNS trigger
 LANGUAGE plpgsql
 SET search_path TO ''
AS $function$
declare v_question_id uuid;
begin
  if tg_op='DELETE' then v_question_id:=old.question_id; else v_question_id:=new.question_id; end if;
  if exists(select 1 from public.questions q where q.id=v_question_id and q.published_at is not null) then
    raise exception 'Options of a published question are immutable; create a new question version'
      using errcode='55000';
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
  v_question_id:=old.question_id;
  if tg_op in ('UPDATE','DELETE') and exists(
    select 1 from public.questions q where q.id=v_question_id and q.published_at is not null
  ) then
    raise exception 'Evidence attached to a published question is immutable'
      using errcode='55000';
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
  if tg_op='UPDATE' and old.published_at is not null and (
    new.prompt_fa is distinct from old.prompt_fa or
    new.explanation_fa is distinct from old.explanation_fa or
    new.category_id is distinct from old.category_id or
    new.difficulty is distinct from old.difficulty or
    new.content_version is distinct from old.content_version or
    new.published_at is distinct from old.published_at
  ) then
    raise exception 'A question that has been published is immutable; create a new question version'
      using errcode='55000';
  end if;
  if tg_op='UPDATE' and old.published_at is not null and new.status='draft' then
    raise exception 'A published question cannot return to draft' using errcode='55000';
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
      raise exception 'A published question must have exactly four options and exactly one correct answer'
        using errcode='23514';
    end if;
    select count(*) into v_primary_source_count
    from public.question_sources qs
    join public.knowledge_sources ks on ks.id=qs.knowledge_source_id
    where qs.question_id=new.id and qs.supports_answer=true
      and ks.trust_level='primary' and ks.is_active=true;
    if v_primary_source_count<1 then
      raise exception 'A published question requires at least one approved primary source supporting its answer'
        using errcode='23514';
    end if;
    new.published_at:=coalesce(new.published_at,clock_timestamp());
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
drop trigger if exists knowledge_source_deactivation_guard on public.knowledge_sources;
create trigger knowledge_source_deactivation_guard before update of is_active on public.knowledge_sources for each row execute function private.guard_knowledge_source_deactivation();
revoke all on function private.guard_question_publication() from public,anon,authenticated;
revoke all on function private.guard_published_question_options() from public,anon,authenticated;
revoke all on function private.guard_published_question_sources() from public,anon,authenticated;
revoke all on function private.guard_knowledge_source_deactivation() from public,anon,authenticated;
