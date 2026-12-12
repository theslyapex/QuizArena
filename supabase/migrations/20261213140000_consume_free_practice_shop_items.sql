update private.game_shop_items set is_active=false where item_key='show_explanation';

create or replace function private.get_my_game_item_inventory()
returns jsonb language sql stable security definer set search_path=''
as $$
 select jsonb_build_object('items',coalesce(jsonb_object_agg(i.item_key,i.quantity),'{}'::jsonb))
 from public.inventory i where i.user_id=auth.uid()
$$;

create or replace function private.use_free_practice_item(
 p_session_id uuid,p_question_id uuid,p_item_key text
) returns jsonb language plpgsql security definer set search_path=''
as $$
declare
 v_user uuid:=auth.uid();
 v_item private.game_shop_items%rowtype;
 v_session_status text;
 v_snapshot jsonb;
 v_options jsonb;
 v_remove_ids jsonb;
 v_remove_count integer;
 v_remaining integer;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select * into v_item from private.game_shop_items
  where item_key=p_item_key and is_active for share;
 if not found or v_item.item_type<>'consumable' then
  raise exception 'Item not available' using errcode='P0002';
 end if;
 if not (v_item.effect_payload->'allowed_modes' ? 'free_practice') then
  raise exception 'Item not allowed in this mode' using errcode='22023';
 end if;
 select s.status,sq.question_snapshot into v_session_status,v_snapshot
 from private.free_practice_sessions s
 join private.free_practice_session_questions sq on sq.session_id=s.id
 where s.id=p_session_id and s.user_id=v_user and sq.question_id=p_question_id
 for update of s,sq;
 if not found then raise exception 'Question not found in active session' using errcode='P0002'; end if;
 if v_session_status<>'in_progress' then raise exception 'Practice session is not active' using errcode='55000'; end if;
 if exists(select 1 from private.free_practice_answers a where a.session_id=p_session_id and a.question_id=p_question_id) then
  raise exception 'Question already answered' using errcode='55000';
 end if;
 if p_item_key in ('remove_two_options','question_hint') then
  v_options:=v_snapshot->'options';
  v_remove_count:=case when p_item_key='remove_two_options' then 2 else 1 end;
  select coalesce(jsonb_agg(x.id),'[]'::jsonb) into v_remove_ids
  from (
   select opt->>'id' as id
   from jsonb_array_elements(v_options) opt
   where coalesce((opt->>'is_correct')::boolean,false)=false
   order by random() limit v_remove_count
  ) x;
  if jsonb_array_length(v_remove_ids)<>v_remove_count then
   raise exception 'Not enough incorrect options' using errcode='22023';
  end if;
 elsif p_item_key<>'skip_question' then
  raise exception 'Unsupported item effect' using errcode='22023';
 end if;

 update public.inventory set quantity=quantity-1
 where user_id=v_user and item_key=p_item_key and quantity>0
 returning quantity into v_remaining;
 if not found then raise exception 'Item quantity is zero' using errcode='22003'; end if;
 delete from public.inventory where user_id=v_user and item_key=p_item_key and quantity<=0;

 return jsonb_build_object('success',true,'item_key',p_item_key,
  'effect',v_item.effect_payload->>'effect',
  'removed_option_ids',coalesce(v_remove_ids,'[]'::jsonb),
  'quantity_remaining',v_remaining);
end;
$$;

create or replace function public.get_my_game_item_inventory()
returns jsonb language sql security definer set search_path=''
as $$ select private.get_my_game_item_inventory(); $$;

create or replace function public.use_free_practice_item(
 p_session_id uuid,p_question_id uuid,p_item_key text
) returns jsonb language sql security definer set search_path=''
as $$ select private.use_free_practice_item(p_session_id,p_question_id,p_item_key); $$;

revoke all on function private.get_my_game_item_inventory() from public,anon,authenticated;
revoke all on function private.use_free_practice_item(uuid,uuid,text) from public,anon,authenticated;
revoke all on function public.get_my_game_item_inventory() from public,anon;
revoke all on function public.use_free_practice_item(uuid,uuid,text) from public,anon;
grant execute on function public.get_my_game_item_inventory() to authenticated;
grant execute on function public.use_free_practice_item(uuid,uuid,text) to authenticated;
