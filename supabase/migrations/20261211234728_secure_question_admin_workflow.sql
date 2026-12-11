create table if not exists private.question_admins (
 user_id uuid primary key references auth.users(id) on delete cascade,
 created_at timestamptz not null default now(),
 granted_by uuid references auth.users(id)
);
revoke all on private.question_admins from public,anon,authenticated;
create or replace function private.is_question_admin()
returns boolean language sql stable security definer set search_path=''
as $$ select exists(select 1 from private.question_admins where user_id=auth.uid()); $$;
revoke all on function private.is_question_admin() from public,anon;
grant execute on function private.is_question_admin() to authenticated;

create or replace function private.get_question_admin_data()
returns jsonb language plpgsql security definer set search_path=''
as $$
declare v jsonb;
begin
 if not private.is_question_admin() then raise exception 'Question administrator access required' using errcode='42501'; end if;
 select jsonb_build_object(
 'categories',coalesce((select jsonb_agg(jsonb_build_object('id',id,'title_fa',title_fa,'slug',slug) order by sort_order,title_fa) from public.question_categories where is_active),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',id,'publisher',publisher,'domain',domain,'trust_level',trust_level,'is_active',is_active) order by publisher) from public.knowledge_sources where is_active),'[]'::jsonb),
 'questions',coalesce((select jsonb_agg(jsonb_build_object(
 'id',q.id,'prompt_fa',q.prompt_fa,'explanation_fa',q.explanation_fa,'category_id',q.category_id,'category_title',c.title_fa,
 'difficulty',q.difficulty,'status',q.status,'content_version',q.content_version,'created_at',q.created_at,
 'options',coalesce((select jsonb_agg(jsonb_build_object('id',o.id,'option_key',o.option_key,'text_fa',o.text_fa,'is_correct',o.is_correct) order by o.option_key) from public.question_options o where o.question_id=q.id),'[]'::jsonb),
 'sources',coalesce((select jsonb_agg(jsonb_build_object('id',s.id,'knowledge_source_id',s.knowledge_source_id,'publisher',k.publisher,'source_url',s.source_url,'supporting_excerpt',s.supporting_excerpt,'supports_answer',s.supports_answer) order by k.publisher) from public.question_sources s join public.knowledge_sources k on k.id=s.knowledge_source_id where s.question_id=q.id),'[]'::jsonb)
 ) order by q.created_at desc) from public.questions q join public.question_categories c on c.id=q.category_id),'[]'::jsonb)
 ) into v;
 return v;
end $$;

create or replace function private.save_question_draft(p_question jsonb)
returns uuid language plpgsql security definer set search_path=''
as $$
declare v_id uuid; v_item jsonb; v_n int:=0; v_correct int;
begin
 if not private.is_question_admin() then raise exception 'Question administrator access required' using errcode='42501'; end if;
 if jsonb_typeof(p_question->'options')<>'array' or jsonb_array_length(p_question->'options')<>4 then raise exception 'Exactly four options are required' using errcode='23514'; end if;
 if jsonb_typeof(p_question->'sources')<>'array' or jsonb_array_length(p_question->'sources')<1 then raise exception 'At least one evidence source is required' using errcode='23514'; end if;
 select count(*) into v_correct from jsonb_array_elements(p_question->'options') x where coalesce((x->>'is_correct')::boolean,false);
 if v_correct<>1 then raise exception 'Exactly one option must be correct' using errcode='23514'; end if;
 if nullif(p_question->>'id','') is not null then
  v_id:=(p_question->>'id')::uuid;
  if not exists(select 1 from public.questions where id=v_id and status in ('draft','review')) then raise exception 'Only draft or review questions can be edited' using errcode='55000'; end if;
  update public.questions set category_id=(p_question->>'category_id')::uuid,prompt_fa=btrim(p_question->>'prompt_fa'),
   explanation_fa=btrim(p_question->>'explanation_fa'),difficulty=(p_question->>'difficulty')::smallint,status='draft',
   reviewed_at=null,reviewed_by=null,review_notes=null,updated_at=now() where id=v_id;
  delete from public.question_options where question_id=v_id;
  delete from public.question_sources where question_id=v_id;
 else
  insert into public.questions(category_id,prompt_fa,explanation_fa,difficulty,status)
  values((p_question->>'category_id')::uuid,btrim(p_question->>'prompt_fa'),btrim(p_question->>'explanation_fa'),(p_question->>'difficulty')::smallint,'draft') returning id into v_id;
 end if;
 for v_item in select value from jsonb_array_elements(p_question->'options') loop
  v_n:=v_n+1;
  insert into public.question_options(question_id,option_key,text_fa,is_correct)
  values(v_id,v_n,btrim(v_item->>'text_fa'),coalesce((v_item->>'is_correct')::boolean,false));
 end loop;
 for v_item in select value from jsonb_array_elements(p_question->'sources') loop
  insert into public.question_sources(question_id,knowledge_source_id,source_url,supporting_excerpt,supports_answer,checked_at)
  values(v_id,(v_item->>'knowledge_source_id')::uuid,btrim(v_item->>'source_url'),btrim(v_item->>'supporting_excerpt'),coalesce((v_item->>'supports_answer')::boolean,true),now());
 end loop;
 return v_id;
end $$;

create or replace function private.set_question_admin_status(p_question_id uuid,p_status text,p_review_notes text default null)
returns text language plpgsql security definer set search_path=''
as $$
begin
 if not private.is_question_admin() then raise exception 'Question administrator access required' using errcode='42501'; end if;
 if p_status not in ('review','published','retired') then raise exception 'Unsupported question status' using errcode='22023'; end if;
 if p_status='published' then
  update public.questions set status='published',reviewed_at=now(),reviewed_by=auth.uid()::text,
   review_notes=nullif(btrim(p_review_notes),''),published_at=coalesce(published_at,now()),updated_at=now()
   where id=p_question_id and status in ('draft','review');
 elsif p_status='review' then
  update public.questions set status='review',updated_at=now() where id=p_question_id and status='draft';
 else
  update public.questions set status='retired',updated_at=now() where id=p_question_id and status='published';
 end if;
 if not found then raise exception 'Question not found or transition is not allowed' using errcode='55000'; end if;
 return p_status;
end $$;

create or replace function public.get_question_admin_data() returns jsonb language sql security invoker set search_path=''
as $$ select private.get_question_admin_data(); $$;
create or replace function public.save_question_draft(p_question jsonb) returns uuid language sql security invoker set search_path=''
as $$ select private.save_question_draft(p_question); $$;
create or replace function public.set_question_admin_status(p_question_id uuid,p_status text,p_review_notes text default null) returns text language sql security invoker set search_path=''
as $$ select private.set_question_admin_status(p_question_id,p_status,p_review_notes); $$;

revoke all on function private.get_question_admin_data() from public,anon;
revoke all on function private.save_question_draft(jsonb) from public,anon;
revoke all on function private.set_question_admin_status(uuid,text,text) from public,anon;
grant execute on function private.get_question_admin_data() to authenticated;
grant execute on function private.save_question_draft(jsonb) to authenticated;
grant execute on function private.set_question_admin_status(uuid,text,text) to authenticated;
revoke all on function public.get_question_admin_data() from public,anon;
revoke all on function public.save_question_draft(jsonb) from public,anon;
revoke all on function public.set_question_admin_status(uuid,text,text) from public,anon;
grant execute on function public.get_question_admin_data() to authenticated;
grant execute on function public.save_question_draft(jsonb) to authenticated;
grant execute on function public.set_question_admin_status(uuid,text,text) to authenticated;
