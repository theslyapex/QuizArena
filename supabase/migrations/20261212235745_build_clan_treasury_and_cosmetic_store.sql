alter table private.clans add column if not exists treasury_points bigint not null default 0 check (treasury_points >= 0);
update private.clans c set treasury_points=coalesce((select sum(e.points) from private.clan_reputation_events e where e.clan_id=c.id),0) where c.treasury_points=0;
create table if not exists private.clan_store_items (item_key text primary key,title text not null,description text not null,slot text not null check(slot in ('banner','flag','member_frame','entrance')),rarity text not null check(rarity in ('rare','epic','legendary')),price_points integer not null check(price_points>0),visual_key text not null,is_active boolean not null default true,sort_order integer not null default 0);
create table if not exists private.clan_cosmetic_inventory (clan_id uuid not null references private.clans(id) on delete cascade,item_key text not null references private.clan_store_items(item_key),purchased_by uuid not null,purchased_at timestamptz not null default now(),primary key(clan_id,item_key));
create table if not exists private.clan_cosmetic_loadout (clan_id uuid primary key references private.clans(id) on delete cascade,banner_key text,flag_key text,member_frame_key text,entrance_key text,updated_at timestamptz not null default now());
alter table private.clan_store_items enable row level security;
alter table private.clan_cosmetic_inventory enable row level security;
alter table private.clan_cosmetic_loadout enable row level security;
revoke all on private.clan_store_items,private.clan_cosmetic_inventory,private.clan_cosmetic_loadout from public,anon,authenticated;
insert into private.clan_store_items(item_key,title,description,slot,rarity,price_points,visual_key,sort_order) values
('banner_crimson_dynasty','پرچم سرخ سلسله','بنر سلطنتی با ترکیب سرخ و طلایی برای صفحه کلن.','banner','rare',80,'crimson',1),
('banner_void_empire','امپراتوری خلأ','بنر تاریک با جلوه بنفش و خطوط انرژی.','banner','epic',180,'void',2),
('banner_celestial_reign','فرمانروایی آسمانی','بنر درخشان ویژه کلن‌های سطح بالا.','banner','legendary',400,'celestial',3),
('flag_royal_lion','درفش شیر شاهی','پرچم اختصاصی با نشان شیر و تاج.','flag','rare',65,'lion',4),
('flag_phoenix','ققنوس جاودان','پرچم آتشین برای کلن‌های پیروز.','flag','epic',150,'phoenix',5),
('frame_clan_sigil','قاب نشان کلن','قاب اختصاصی نشان کلن برای کارت اعضا.','member_frame','rare',100,'sigil',6),
('frame_clan_sovereign','قاب فرمانروایی','قاب ممتاز برای هویت اعضای کلن.','member_frame','legendary',350,'sovereign',7),
('entrance_united','ورود متحد','جلوه ورود هماهنگ اعضای کلن به لابی مسابقه.','entrance','epic',220,'united',8)
on conflict(item_key) do update set title=excluded.title,description=excluded.description,slot=excluded.slot,rarity=excluded.rarity,price_points=excluded.price_points,visual_key=excluded.visual_key,is_active=true,sort_order=excluded.sort_order;
create or replace function private.credit_clan_treasury_from_reputation() returns trigger language plpgsql security definer set search_path='' as $$ begin update private.clans set treasury_points=treasury_points+greatest(new.points,0),updated_at=now() where id=new.clan_id; return new; end $$;
drop trigger if exists clan_reputation_treasury_credit on private.clan_reputation_events;
create trigger clan_reputation_treasury_credit after insert on private.clan_reputation_events for each row execute function private.credit_clan_treasury_from_reputation();
revoke all on function private.credit_clan_treasury_from_reputation() from public,anon,authenticated;
create or replace function private.get_clan_store() returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_balance bigint; v_items jsonb;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select cm.clan_id into v_clan from private.clan_members cm where cm.user_id=v_user and cm.left_at is null limit 1;
 if v_clan is null then return jsonb_build_object('clan_id',null,'balance',0,'items','[]'::jsonb); end if;
 select treasury_points into v_balance from private.clans where id=v_clan;
 select coalesce(jsonb_agg(jsonb_build_object('item_key',i.item_key,'title',i.title,'description',i.description,'slot',i.slot,'rarity',i.rarity,'price_points',i.price_points,'visual_key',i.visual_key,'owned',exists(select 1 from private.clan_cosmetic_inventory x where x.clan_id=v_clan and x.item_key=i.item_key),'equipped',case i.slot when 'banner' then l.banner_key=i.item_key when 'flag' then l.flag_key=i.item_key when 'member_frame' then l.member_frame_key=i.item_key when 'entrance' then l.entrance_key=i.item_key else false end) order by i.sort_order),'[]'::jsonb) into v_items from private.clan_store_items i left join private.clan_cosmetic_loadout l on l.clan_id=v_clan where i.is_active;
 return jsonb_build_object('clan_id',v_clan,'balance',coalesce(v_balance,0),'items',v_items);
end $$;
create or replace function private.purchase_clan_store_item(p_item_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_owner uuid; v_role text; v_item private.clan_store_items%rowtype; v_balance bigint;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select c.id,c.owner_user_id,cm.role into v_clan,v_owner,v_role from private.clan_members cm join private.clans c on c.id=cm.clan_id where cm.user_id=v_user and cm.left_at is null for update of c;
 if v_clan is null then raise exception 'No active clan'; end if;
 if v_owner<>v_user and coalesce(v_role,'') not in ('owner','leader','officer') then raise exception 'Only clan leaders and officers can spend treasury points'; end if;
 select * into v_item from private.clan_store_items where item_key=p_item_key and is_active for update;
 if not found then raise exception 'Store item unavailable'; end if;
 perform pg_advisory_xact_lock(hashtextextended(v_clan::text||':'||p_item_key,0));
 if exists(select 1 from private.clan_cosmetic_inventory where clan_id=v_clan and item_key=p_item_key) then return jsonb_build_object('status','owned','balance',(select treasury_points from private.clans where id=v_clan)); end if;
 select treasury_points into v_balance from private.clans where id=v_clan for update;
 if v_balance<v_item.price_points then raise exception 'Insufficient clan treasury points'; end if;
 update private.clans set treasury_points=treasury_points-v_item.price_points,updated_at=now() where id=v_clan returning treasury_points into v_balance;
 insert into private.clan_cosmetic_inventory(clan_id,item_key,purchased_by) values(v_clan,p_item_key,v_user);
 return jsonb_build_object('status','purchased','balance',v_balance,'item_key',p_item_key);
end $$;
create or replace function private.equip_clan_store_item(p_item_key text) returns jsonb language plpgsql security definer set search_path='' as $$
declare v_user uuid:=auth.uid(); v_clan uuid; v_owner uuid; v_role text; v_item private.clan_store_items%rowtype;
begin
 if v_user is null then raise exception 'Authentication required' using errcode='28000'; end if;
 select c.id,c.owner_user_id,cm.role into v_clan,v_owner,v_role from private.clan_members cm join private.clans c on c.id=cm.clan_id where cm.user_id=v_user and cm.left_at is null;
 if v_clan is null then raise exception 'No active clan'; end if;
 if v_owner<>v_user and coalesce(v_role,'') not in ('owner','leader','officer') then raise exception 'Only clan leaders and officers can equip clan items'; end if;
 select i.* into v_item from private.clan_store_items i join private.clan_cosmetic_inventory x on x.item_key=i.item_key and x.clan_id=v_clan where i.item_key=p_item_key and i.is_active;
 if not found then raise exception 'Clan does not own this item'; end if;
 insert into private.clan_cosmetic_loadout(clan_id) values(v_clan) on conflict(clan_id) do nothing;
 update private.clan_cosmetic_loadout set banner_key=case when v_item.slot='banner' then p_item_key else banner_key end,flag_key=case when v_item.slot='flag' then p_item_key else flag_key end,member_frame_key=case when v_item.slot='member_frame' then p_item_key else member_frame_key end,entrance_key=case when v_item.slot='entrance' then p_item_key else entrance_key end,updated_at=now() where clan_id=v_clan;
 return jsonb_build_object('status','equipped','item_key',p_item_key);
end $$;
create or replace function public.get_clan_store() returns jsonb language sql security definer set search_path='' as $$ select private.get_clan_store(); $$;
create or replace function public.purchase_clan_store_item(p_item_key text) returns jsonb language sql security definer set search_path='' as $$ select private.purchase_clan_store_item(p_item_key); $$;
create or replace function public.equip_clan_store_item(p_item_key text) returns jsonb language sql security definer set search_path='' as $$ select private.equip_clan_store_item(p_item_key); $$;
revoke all on function private.get_clan_store() from public,anon,authenticated;
revoke all on function private.purchase_clan_store_item(text) from public,anon,authenticated;
revoke all on function private.equip_clan_store_item(text) from public,anon,authenticated;
revoke all on function public.get_clan_store() from public,anon;
revoke all on function public.purchase_clan_store_item(text) from public,anon;
revoke all on function public.equip_clan_store_item(text) from public,anon;
grant execute on function public.get_clan_store() to authenticated;
grant execute on function public.purchase_clan_store_item(text) to authenticated;
grant execute on function public.equip_clan_store_item(text) to authenticated;