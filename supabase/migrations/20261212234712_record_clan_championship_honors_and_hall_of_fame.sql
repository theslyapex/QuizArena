create or replace function private.award_clan_championship_prizes(p_championship_id uuid)
returns void language plpgsql security definer set search_path=''
as $function$
declare
 v_ch private.clan_championships%rowtype;
 v_rec record;
 v_coins bigint;
 v_gems bigint;
 v_placement integer;
 v_inserted integer;
begin
 perform pg_advisory_xact_lock(hashtextextended('clan-cup-awards:'||p_championship_id::text,0));
 select * into v_ch from private.clan_championships where id=p_championship_id for update;
 if not found or v_ch.champion_clan_id is null or v_ch.runner_up_clan_id is null then
  raise exception 'Championship champion and runner-up must be finalized before awards';
 end if;

 insert into private.clan_championship_honors(championship_id,clan_id,placement)
 values(p_championship_id,v_ch.champion_clan_id,1)
 on conflict(championship_id,clan_id) do nothing;
 insert into private.clan_championship_honors(championship_id,clan_id,placement)
 values(p_championship_id,v_ch.runner_up_clan_id,2)
 on conflict(championship_id,clan_id) do nothing;

 for v_rec in
  select cm.user_id,cm.clan_id,
   case when cm.clan_id=v_ch.champion_clan_id then 1 else 2 end as placement
  from private.clan_members cm
  where cm.left_at is null and cm.clan_id in (v_ch.champion_clan_id,v_ch.runner_up_clan_id)
 loop
  v_placement:=v_rec.placement;
  v_coins:=case when v_placement=1 then 500 else 200 end;
  v_gems:=case when v_placement=1 then 1 else 0 end;
  insert into public.wallets(user_id,coins,gems) values(v_rec.user_id,0,0)
   on conflict(user_id) do nothing;
  insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
  values(v_rec.user_id,'coins',v_coins,'clan_championship_reward','clan_championship',p_championship_id,
   'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':coins',
   jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
  on conflict(idempotency_key) do nothing;
  get diagnostics v_inserted = row_count;
  if v_inserted=1 then
   update public.wallets set coins=coins+v_coins,updated_at=now() where user_id=v_rec.user_id;
  end if;
  if v_gems>0 then
   insert into public.wallet_transactions(user_id,currency,amount,reason,reference_type,reference_id,idempotency_key,metadata)
   values(v_rec.user_id,'gems',v_gems,'clan_championship_reward','clan_championship',p_championship_id,
    'clan-cup:'||p_championship_id::text||':'||v_rec.user_id::text||':gems',
    jsonb_build_object('placement',v_placement,'clan_id',v_rec.clan_id))
   on conflict(idempotency_key) do nothing;
   get diagnostics v_inserted = row_count;
   if v_inserted=1 then
    update public.wallets set gems=gems+v_gems,updated_at=now() where user_id=v_rec.user_id;
   end if;
  end if;
  if v_inserted=1 then
   insert into public.notifications(user_id,notification_type,title_fa,body_fa,payload)
   values(v_rec.user_id,'clan_championship_prize',
    case when v_placement=1 then 'قهرمان جام کلن‌ها شدی!' else 'نایب‌قهرمان جام کلن‌ها شدی!' end,
    case when v_placement=1 then '۵۰۰ سکه و ۱ الماس به پاداش قهرمانی تو اضافه شد.' else '۲۰۰ سکه به پاداش نایب‌قهرمانی تو اضافه شد.' end,
    jsonb_build_object('championship_id',p_championship_id,'placement',v_placement));
  end if;
 end loop;
end
$function$;
revoke all on function private.award_clan_championship_prizes(uuid) from public,anon,authenticated;

create or replace function private.get_clan_hall_of_fame()
returns jsonb language plpgsql security definer set search_path=''
as $function$
declare
 v_user uuid:=auth.uid();
 v_my_clan uuid;
 v_records jsonb;
 v_rankings jsonb;
 v_summary jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select cm.clan_id into v_my_clan
 from private.clan_members cm
 where cm.user_id=v_user and cm.left_at is null
 limit 1;

 select coalesce(jsonb_agg(jsonb_build_object(
   'championship_id',h.championship_id,'championship_title',c.title_fa,
   'championship_key',c.championship_key,'clan_id',h.clan_id,
   'clan_name',cl.name,'clan_tag',cl.tag,'placement',h.placement,
   'awarded_at',h.awarded_at,'is_my_clan',h.clan_id=v_my_clan
  ) order by h.awarded_at desc,h.placement asc),'[]'::jsonb)
 into v_records
 from private.clan_championship_honors h
 join private.clan_championships c on c.id=h.championship_id
 join private.clans cl on cl.id=h.clan_id;

 select coalesce(jsonb_agg(jsonb_build_object(
   'clan_id',r.clan_id,'clan_name',r.clan_name,'clan_tag',r.clan_tag,
   'championships_won',r.championships_won,'runner_up_count',r.runner_up_count,
   'total_points',r.total_points,'total_awards',r.total_awards,
   'latest_award',r.latest_award,'is_my_clan',r.clan_id=v_my_clan
  ) order by r.championships_won desc,r.total_points desc,r.runner_up_count desc,r.latest_award asc),'[]'::jsonb)
 into v_rankings
 from (
  select h.clan_id,cl.name as clan_name,cl.tag as clan_tag,
   count(*) filter(where h.placement=1)::integer as championships_won,
   count(*) filter(where h.placement=2)::integer as runner_up_count,
   (count(*) filter(where h.placement=1)*3+count(*) filter(where h.placement=2))::integer as total_points,
   count(*)::integer as total_awards,max(h.awarded_at) as latest_award
  from private.clan_championship_honors h
  join private.clans cl on cl.id=h.clan_id
  group by h.clan_id,cl.name,cl.tag
 ) r;

 select jsonb_build_object(
  'completed_championships',(select count(*) from private.clan_championships where status='completed'),
  'honor_records',(select count(*) from private.clan_championship_honors),
  'champion_clans',(select count(distinct clan_id) from private.clan_championship_honors where placement=1),
  'my_clan_honors',(select count(*) from private.clan_championship_honors where clan_id=v_my_clan),
  'my_clan_championships',(select count(*) from private.clan_championship_honors where clan_id=v_my_clan and placement=1),
  'my_clan_runner_ups',(select count(*) from private.clan_championship_honors where clan_id=v_my_clan and placement=2)
 ) into v_summary;

 return jsonb_build_object('my_clan_id',v_my_clan,'summary',v_summary,'rankings',v_rankings,'records',v_records);
end
$function$;
revoke all on function private.get_clan_hall_of_fame() from public,anon,authenticated;

create or replace function public.get_clan_hall_of_fame()
returns jsonb language sql security definer set search_path=''
as $function$ select private.get_clan_hall_of_fame(); $function$;
revoke all on function public.get_clan_hall_of_fame() from public,anon;
grant execute on function public.get_clan_hall_of_fame() to authenticated;
