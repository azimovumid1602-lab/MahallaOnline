-- Mahalla Online: 0002 MVP upgrade
-- Supabase Dashboard -> SQL Editor ichida BUTUN faylni bir marta ishga tushiring.

-- 1) Xarita uchun koordinatalar va "hal qilingan vaqt"
alter table public.problems add column if not exists lat double precision;
alter table public.problems add column if not exists lng double precision;
alter table public.problems add column if not exists resolved_at timestamptz;
alter table public.problems drop constraint if exists problems_latlng_check;
alter table public.problems add constraint problems_latlng_check
  check ((lat is null and lng is null) or (lat between -90 and 90 and lng between -180 and 180));

update public.problems set resolved_at = updated_at where status = 'hal_qilindi' and resolved_at is null;

create or replace function public.track_resolved() returns trigger
language plpgsql set search_path = public as $$
begin
  if new.status = 'hal_qilindi' and old.status is distinct from 'hal_qilindi' then
    new.resolved_at := now();
  elsif new.status <> 'hal_qilindi' then
    new.resolved_at := null;
  end if;
  new.updated_at := now();
  return new;
end; $$;
drop trigger if exists problems_track_resolved on public.problems;
create trigger problems_track_resolved before update on public.problems
  for each row execute function public.track_resolved();

-- 2) Spamdan himoya: bir foydalanuvchi sutkada 10 tadan ko'p muammo yubora olmaydi
create or replace function public.limit_problem_rate() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if (select count(*) from public.problems
      where user_id = new.user_id and created_at > now() - interval '24 hours') >= 10 then
    raise exception 'Sutkalik limit (10 ta muammo) tugadi';
  end if;
  return new;
end; $$;
drop trigger if exists problems_rate_limit on public.problems;
create trigger problems_rate_limit before insert on public.problems
  for each row execute function public.limit_problem_rate();

-- 3) Maxfiylik: profillardagi telefon va manzil endi hammaga ochiq EMAS
drop policy if exists "profiles readable" on public.profiles;
revoke select on public.profiles from anon;
create policy "profiles own or admin read" on public.profiles for select to authenticated
  using (auth.uid() = id or public.has_role(auth.uid(), 'admin'));

-- 4) Bosh sahifa va admin statistikasi (profillarni ochmasdan, faqat raqamlar)
create or replace function public.public_stats() returns json
language sql stable security definer set search_path = public as $$
  select json_build_object(
    'solved', (select count(*) from public.problems where status = 'hal_qilindi'),
    'total_problems', (select count(*) from public.problems),
    'members', (select count(*) from public.profiles),
    'new_ann', (select count(*) from public.announcements where created_at > now() - interval '30 days'),
    'avg_resolve_hours', (select round((avg(extract(epoch from (resolved_at - created_at)) / 3600))::numeric, 1)
                          from public.problems where status = 'hal_qilindi' and resolved_at is not null)
  )
$$;
grant execute on function public.public_stats() to anon, authenticated;

-- 5) Ovoz berishni mustahkamlash: variant shu so'rovnomaga tegishli va so'rovnoma faol bo'lishi shart
drop policy if exists "vote insert" on public.poll_votes;
create policy "vote insert" on public.poll_votes for insert to authenticated
  with check (
    auth.uid() = user_id
    and exists (
      select 1 from public.poll_options o join public.polls p on p.id = o.poll_id
      where o.id = poll_votes.option_id and o.poll_id = poll_votes.poll_id and p.active
    )
  );

-- 6) Telegram bildirishnoma: yangi muammo kelganda botdan xabar
create extension if not exists pg_net with schema extensions;

create table if not exists public.app_secrets (key text primary key, value text not null);
alter table public.app_secrets enable row level security;
revoke all on public.app_secrets from anon, authenticated;   -- faqat server/trigger o'qiydi

create or replace function public.notify_telegram_new_problem() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare
  tok text; chat text; site text; msg text;
begin
  select value into tok  from public.app_secrets where key = 'telegram_bot_token';
  select value into chat from public.app_secrets where key = 'telegram_chat_id';
  select value into site from public.app_secrets where key = 'site_url';
  if tok is null or chat is null then return new; end if;
  msg := E'🆕 Yangi muammo\n' || new.title || E'\n' ||
         'Turkum: ' || new.category || E'\n' ||
         case when new.address <> '' then 'Manzil: ' || new.address || E'\n' else '' end ||
         'Muallif: ' || new.author_name ||
         case when site is not null then E'\n' || site || '/muammolar/' || new.id else '' end;
  begin
    perform net.http_post(
      url := 'https://api.telegram.org/bot' || tok || '/sendMessage',
      body := jsonb_build_object('chat_id', chat, 'text', msg),
      headers := jsonb_build_object('Content-Type', 'application/json')
    );
  exception when others then
    null;  -- Telegram ishlamasa ham muammo saqlanaversin
  end;
  return new;
end; $$;
drop trigger if exists problems_notify_telegram on public.problems;
create trigger problems_notify_telegram after insert on public.problems
  for each row execute function public.notify_telegram_new_problem();

-- 7) Telegram kalitlarini shu yerda KIRITING (bir marta, qiymatlarni o'zingiznikiga almashtiring):
-- insert into public.app_secrets (key, value) values
--   ('telegram_bot_token', '123456:ABC...'),
--   ('telegram_chat_id',   '123456789'),
--   ('site_url',           'https://sizning-saytingiz.uz')
-- on conflict (key) do update set value = excluded.value;
