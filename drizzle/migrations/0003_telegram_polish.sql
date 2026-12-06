-- Mahalla Online: 0003 Telegram bildirishnomalarini yaxshilash
-- 0002 ishga tushirilgandan KEYIN, Supabase SQL Editor'da butun faylni bir marta ishga tushiring.

create or replace function public.tg_escape(t text) returns text
language sql immutable as $$
  select replace(replace(replace(coalesce(t, ''), '&', '&amp;'), '<', '&lt;'), '>', '&gt;')
$$;

-- Umumiy yuboruvchi: HTML xabar + "Ochish" tugmasi (faqat https havola bo'lsa)
create or replace function public.tg_send(msg text, link text default null) returns void
language plpgsql security definer set search_path = public, extensions as $$
declare tok text; chat text; payload jsonb;
begin
  select value into tok  from public.app_secrets where key = 'telegram_bot_token';
  select value into chat from public.app_secrets where key = 'telegram_chat_id';
  if tok is null or chat is null then return; end if;
  payload := jsonb_build_object('chat_id', chat, 'text', msg, 'parse_mode', 'HTML', 'disable_web_page_preview', true);
  if link is not null and link like 'https://%' then
    payload := payload || jsonb_build_object('reply_markup', jsonb_build_object('inline_keyboard',
      jsonb_build_array(jsonb_build_array(jsonb_build_object('text', '🔎 Ochish', 'url', link)))));
  end if;
  begin
    perform net.http_post(
      url := 'https://api.telegram.org/bot' || tok || '/sendMessage',
      body := payload,
      headers := jsonb_build_object('Content-Type', 'application/json')
    );
  exception when others then
    null;  -- Telegram ishlamasa ham sayt ishlayveradi
  end;
end; $$;
-- Hech kim (saytdan) bu funksiyani chaqirib spam yubora olmasin
revoke all on function public.tg_send(text, text) from public, anon, authenticated;

-- Yangi muammo
create or replace function public.notify_telegram_new_problem() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare site text; cat text; msg text;
begin
  select value into site from public.app_secrets where key = 'site_url';
  cat := case new.category
    when 'yol' then '🛣 Yo''l' when 'suv' then '💧 Suv' when 'elektr' then '⚡ Elektr'
    when 'gaz' then '🔥 Gaz' when 'chiqindi' then '🗑 Chiqindi' when 'yoritish' then '💡 Yoritish'
    else '📌 Boshqa' end;
  msg := '🆕 <b>Yangi muammo</b>' || E'\n\n'
      || '<b>' || public.tg_escape(new.title) || '</b>' || E'\n'
      || 'Turkum: ' || cat || E'\n'
      || case when new.address <> '' then '🏠 ' || public.tg_escape(new.address) || E'\n' else '' end
      || case when new.lat is not null then '📍 <a href="https://www.google.com/maps?q=' || new.lat || ',' || new.lng || '">Xaritada ko''rish</a>' || E'\n' else '' end
      || '👤 ' || public.tg_escape(new.author_name) || E'\n\n'
      || public.tg_escape(left(new.description, 300));
  perform public.tg_send(msg, case when site is not null then rtrim(site, '/') || '/muammolar/' || new.id end);
  return new;
end; $$;
drop trigger if exists problems_notify_telegram on public.problems;
create trigger problems_notify_telegram after insert on public.problems
  for each row execute function public.notify_telegram_new_problem();

-- Holat o'zgarganda
create or replace function public.notify_telegram_status() returns trigger
language plpgsql security definer set search_path = public, extensions as $$
declare site text; msg text;
begin
  if new.status is not distinct from old.status then return new; end if;
  select value into site from public.app_secrets where key = 'site_url';
  msg := case when new.status = 'hal_qilindi' then '✅ <b>Muammo hal qilindi</b>' else '🔄 <b>Holat o''zgardi</b>' end
      || E'\n\n<b>' || public.tg_escape(new.title) || '</b>' || E'\n'
      || (case old.status when 'yuborildi' then 'Yuborildi' when 'korib_chiqilmoqda' then 'Ko''rib chiqilmoqda' when 'jarayonda' then 'Jarayonda' else 'Hal qilindi' end)
      || ' → <b>'
      || (case new.status when 'yuborildi' then 'Yuborildi' when 'korib_chiqilmoqda' then 'Ko''rib chiqilmoqda' when 'jarayonda' then 'Jarayonda' else 'Hal qilindi' end)
      || '</b>';
  perform public.tg_send(msg, case when site is not null then rtrim(site, '/') || '/muammolar/' || new.id end);
  return new;
end; $$;
drop trigger if exists problems_notify_telegram_status on public.problems;
create trigger problems_notify_telegram_status after update of status on public.problems
  for each row execute function public.notify_telegram_status();

-- Sinash (kalitlar kiritilgandan keyin): botdan shu xabar kelsa, hammasi to'g'ri
-- select public.tg_send('✅ Mahalla Online bot ulandi');
