create table if not exists private.match_powerup_uses (
 match_id uuid not null references public.matches(id) on delete cascade,
 user_id uuid not null references auth.users(id) on delete cascade,
 question_id uuid not null references public.questions(id) on delete cascade,
 item_key text not null,
 removed_option_ids uuid[] not null default '{}'::uuid[],
 skipped boolean not null default false,
 created_at timestamptz not null default clock_timestamp(),
 primary key(match_id,user_id,question_id,item_key)
);
alter table private.match_powerup_uses enable row level security;
revoke all on private.match_powerup_uses from public,anon,authenticated;
update private.game_shop_items set effect_payload=jsonb_set(coalesce(effect_payload,'{}'::jsonb),'{allowed_modes}','["free_practice","duel"]'::jsonb,true)
where item_key in ('remove_two_options','question_hint','skip_question');

create or replace function private.guard_match_powerup_answer()
returns trigger language plpgsql security definer set search_path=''
as $fn$
begin
 if exists(select 1 from private.match_powerup_uses u where u.match_id=new.match_id and u.user_id=new.user_id and u.question_id=new.question_id and new.selected_option_id=any(u.removed_option_ids)) then
  raise exception 'This option was removed by your power-up' using errcode='22023';
 end if;
 return new;
end;
$fn$;
drop trigger if exists guard_match_powerup_answer on public.match_answers;
create trigger guard_match_powerup_answer before insert on public.match_answers for each row execute function private.guard_match_powerup_answer();

create or replace function private.use_match_powerup(p_match_id uuid,p_question_id uuid,p_item_key text)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare
 v_user uuid:=auth.uid();
 v_match public.matches%rowtype;
 v_item private.game_shop_items%rowtype;
 v_position integer;
 v_question_start timestamptz;
 v_now timestamptz:=clock_timestamp();
 v_elapsed_ms integer;
 v_removed uuid[]:='{}'::uuid[];
 v_qty integer;
 v_remove_count integer:=0;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if p_item_key not in ('remove_two_options','question_hint','skip_question') then raise exception 'Unsupported match power-up' using errcode='22023'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_user::text||':'||p_match_id::text||':'||p_question_id::text,0));
 select * into v_match from public.matches where id=p_match_id and mode='duel' for update;
 if not found then raise exception 'Power-ups are available only in online 1v1 duels' using errcode='22023'; end if;
 if v_match.status='countdown' and v_match.starts_at<=v_now then
  update public.matches set status='in_progress' where id=p_match_id;
  v_match.status:='in_progress';
 end if;
 if v_match.status<>'in_progress' then raise exception 'Match is not in progress' using errcode='55000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_user) then raise exception 'You are not a participant' using errcode='42501'; end if;
 v_position:=floor(extract(epoch from (v_now-v_match.starts_at))/v_match.per_question_seconds)::integer+1;
 if v_position<1 or v_position>v_match.question_count or not exists(select 1 from public.match_questions where match_id=p_match_id and question_id=p_question_id and position=v_position) then
  raise exception 'This is not the active question' using errcode='22023';
 end if;
 if exists(select 1 from public.match_answers where match_id=p_match_id and user_id=v_user and question_id=p_question_id) then raise exception 'Question already answered' using errcode='55000'; end if;
 select * into v_item from private.game_shop_items where item_key=p_item_key and is_active and item_type='consumable' for share;
 if not found or not (v_item.effect_payload->'allowed_modes' ? 'duel') then raise exception 'Item not allowed in this mode' using errcode='22023'; end if;
 if exists(select 1 from private.match_powerup_uses where match_id=p_match_id and user_id=v_user and question_id=p_question_id and item_key=p_item_key) then raise exception 'This power-up was already used for this question' using errcode='23505'; end if;
 v_question_start:=v_match.starts_at+((v_position-1)*v_match.per_question_seconds)*interval '1 second';
 v_elapsed_ms:=greatest(0,floor(extract(epoch from (v_now-v_question_start))*1000)::integer);
 if v_elapsed_ms>=v_match.per_question_seconds*1000 then raise exception 'Question time has expired' using errcode='57014'; end if;
 if p_item_key='remove_two_options' then v_remove_count:=2; elsif p_item_key='question_hint' then v_remove_count:=1; end if;
 if v_remove_count>0 then
  select coalesce(array_agg(id),'{}'::uuid[]) into v_removed from (
   select o.id from public.question_options o
   where o.question_id=p_question_id and not o.is_correct
    and not exists(select 1 from private.match_powerup_uses u where u.match_id=p_match_id and u.user_id=v_user and u.question_id=p_question_id and o.id=any(u.removed_option_ids))
   order by random() limit v_remove_count
  ) x;
  if cardinality(v_removed)<>v_remove_count then raise exception 'Not enough incorrect options remain' using errcode='22023'; end if;
 end if;
 update public.inventory set quantity=quantity-1 where user_id=v_user and item_key=p_item_key and quantity>0 returning quantity into v_qty;
 if not found then raise exception 'Item quantity is zero' using errcode='22003'; end if;
 delete from public.inventory where user_id=v_user and item_key=p_item_key and quantity<=0;
 if p_item_key='skip_question' then
  insert into public.match_answers(match_id,user_id,question_id,selected_option_id,is_correct,response_time_ms) values(p_match_id,v_user,p_question_id,null,false,v_elapsed_ms);
  update public.match_players set response_time_ms=response_time_ms+v_elapsed_ms where match_id=p_match_id and user_id=v_user;
 end if;
 insert into private.match_powerup_uses(match_id,user_id,question_id,item_key,removed_option_ids,skipped) values(p_match_id,v_user,p_question_id,p_item_key,v_removed,p_item_key='skip_question');
 return jsonb_build_object('success',true,'item_key',p_item_key,'removed_option_ids',to_jsonb(v_removed),'skipped',p_item_key='skip_question','quantity_remaining',v_qty);
end;
$fn$;

create or replace function private.get_my_match_powerup_state(p_match_id uuid,p_question_id uuid)
returns jsonb language plpgsql security definer set search_path=''
as $fn$
declare v_user uuid:=auth.uid();
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 if not exists(select 1 from public.match_players where match_id=p_match_id and user_id=v_user) then raise exception 'You are not a participant' using errcode='42501'; end if;
 return jsonb_build_object(
  'removed_option_ids',coalesce((select jsonb_agg(distinct id::text) from private.match_powerup_uses u cross join lateral unnest(u.removed_option_ids) id where u.match_id=p_match_id and u.user_id=v_user and u.question_id=p_question_id),'[]'::jsonb),
  'skipped',exists(select 1 from private.match_powerup_uses where match_id=p_match_id and user_id=v_user and question_id=p_question_id and skipped),
  'used_item_keys',coalesce((select jsonb_agg(item_key) from private.match_powerup_uses where match_id=p_match_id and user_id=v_user and question_id=p_question_id),'[]'::jsonb),
  'inventory',coalesce((select jsonb_object_agg(item_key,quantity) from public.inventory where user_id=v_user and item_key in ('remove_two_options','question_hint','skip_question')),'{}'::jsonb)
 );
end;
$fn$;

create or replace function public.use_match_powerup(p_match_id uuid,p_question_id uuid,p_item_key text)
returns jsonb language sql security definer set search_path=''
as $fn$ select private.use_match_powerup(p_match_id,p_question_id,p_item_key); $fn$;
create or replace function public.get_my_match_powerup_state(p_match_id uuid,p_question_id uuid)
returns jsonb language sql security definer set search_path=''
as $fn$ select private.get_my_match_powerup_state(p_match_id,p_question_id); $fn$;
revoke all on function private.use_match_powerup(uuid,uuid,text) from public,anon,authenticated;
revoke all on function private.get_my_match_powerup_state(uuid,uuid) from public,anon,authenticated;
revoke all on function private.guard_match_powerup_answer() from public,anon,authenticated;
revoke all on function public.use_match_powerup(uuid,uuid,text) from public,anon;
revoke all on function public.get_my_match_powerup_state(uuid,uuid) from public,anon;
grant execute on function public.use_match_powerup(uuid,uuid,text) to authenticated;
grant execute on function public.get_my_match_powerup_state(uuid,uuid) to authenticated;
drop function if exists private.test_powerup_ddl();