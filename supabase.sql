-- =====================================================================
--  FEWER LINES — Supabase database setup
--  Paste this whole file into Supabase → SQL Editor → New query → Run.
--  Safe to run again: it first removes any earlier Fewer Lines setup.
--  ⚠ Re-running erases Fewer Lines puzzles, plays and reactions.
--    It does not touch any other tables (Unsaid's letters are safe).
-- =====================================================================

-- ---------------------------------------------------------------------
--  RESET (removes only Fewer Lines tables and functions)
-- ---------------------------------------------------------------------
drop function if exists public.submit_puzzle(text, text[], text, text[], text);
drop function if exists public.check_guess(uuid, text, int);
drop function if exists public.get_mailbox();
drop function if exists public.get_today();
drop function if exists public.puzzle_reactions(uuid);
drop function if exists public.puzzle_dist(uuid);
drop function if exists public.norm(text);
drop table if exists public.daily          cascade;
drop table if exists public.reactions      cascade;
drop table if exists public.plays          cascade;
drop table if exists public.puzzle_answers cascade;
drop table if exists public.puzzles        cascade;

-- Extensions: unaccent (é → E) and fuzzystrmatch (spelling "so close")
create extension if not exists unaccent with schema extensions;
create extension if not exists fuzzystrmatch with schema extensions;


-- ---------------------------------------------------------------------
--  TABLES
-- ---------------------------------------------------------------------

-- What players are allowed to see. The answer is NOT stored here.
create table public.puzzles (
  id            uuid primary key default gen_random_uuid(),
  category      text not null check (char_length(category) between 1 and 30),
  clues         text[] not null check (array_length(clues, 1) = 5),
  alias         text not null default 'unsigned' check (char_length(alias) between 1 and 24),
  pattern       text not null,            -- e.g. "__________" (spaces kept for two-word answers)
  letter_count  int  not null,
  status        text not null default 'pending'
                check (status in ('pending', 'approved', 'rejected')),
  created_at    timestamptz not null default now()
);

-- The secret answers. No one can read this table from the website.
create table public.puzzle_answers (
  puzzle_id  uuid primary key references public.puzzles(id) on delete cascade,
  answer     text   not null,
  alts       text[] not null default '{}'
);

-- One row per finished game. solved_on: 1–5 = clue number, 6 = missed.
create table public.plays (
  id          bigint generated always as identity primary key,
  puzzle_id   uuid not null references public.puzzles(id) on delete cascade,
  solved_on   smallint not null check (solved_on between 1 and 6),
  created_at  timestamptz not null default now()
);

-- Reactions left for the maker.
create table public.reactions (
  id          bigint generated always as identity primary key,
  puzzle_id   uuid not null references public.puzzles(id) on delete cascade,
  kind        text not null check (kind in ('clever', 'fair', 'hard')),
  created_at  timestamptz not null default now()
);

-- Which puzzle is "today's word" on each date.
create table public.daily (
  day        date primary key,
  puzzle_id  uuid not null references public.puzzles(id) on delete cascade
);

create index on public.plays (puzzle_id);
create index on public.reactions (puzzle_id);
create index on public.puzzles (status, created_at desc);


-- ---------------------------------------------------------------------
--  ROW LEVEL SECURITY (who can read / write what)
-- ---------------------------------------------------------------------
alter table public.puzzles        enable row level security;
alter table public.puzzle_answers enable row level security;
alter table public.plays          enable row level security;
alter table public.reactions      enable row level security;
alter table public.daily          enable row level security;

-- Anyone can read approved puzzles (clues, category, alias) — never pending ones.
create policy "read approved puzzles" on public.puzzles
  for select to anon, authenticated
  using (status = 'approved');

-- Anyone can read the daily schedule.
create policy "read daily" on public.daily
  for select to anon, authenticated
  using (true);

-- Anyone can record a finished game or a reaction, but only on approved puzzles.
create policy "record a play" on public.plays
  for insert to anon, authenticated
  with check (exists (select 1 from public.puzzles p
                      where p.id = puzzle_id and p.status = 'approved'));

create policy "leave a reaction" on public.reactions
  for insert to anon, authenticated
  with check (exists (select 1 from public.puzzles p
                      where p.id = puzzle_id and p.status = 'approved'));

-- puzzle_answers has NO policies → nobody can read it from the site.
-- plays / reactions have no select policy → only totals come out, via the functions below.
-- New puzzles go in only through submit_puzzle(), which always sets status = 'pending'.


-- ---------------------------------------------------------------------
--  HELPERS
-- ---------------------------------------------------------------------

-- Same normalising the game uses: uppercase, strip accents, letters only.
create or replace function public.norm(t text)
returns text language sql stable
set search_path = public, extensions
as $$
  select regexp_replace(upper(extensions.unaccent(coalesce(t, ''))), '[^A-Z]', '', 'g');
$$;

-- How many people solved on clue 1..5, and missed (6).
create or replace function public.puzzle_dist(pid uuid)
returns int[] language sql stable security definer
set search_path = public
as $$
  select array_agg(coalesce(x.c, 0)::int order by n)
  from generate_series(1, 6) n
  left join (select solved_on, count(*) c from plays where puzzle_id = pid group by solved_on) x
    on x.solved_on = n;
$$;

-- Reaction totals for a puzzle.
create or replace function public.puzzle_reactions(pid uuid)
returns json language sql stable security definer
set search_path = public
as $$
  select json_build_object(
    'clever', count(*) filter (where kind = 'clever'),
    'fair',   count(*) filter (where kind = 'fair'),
    'hard',   count(*) filter (where kind = 'hard'))
  from reactions where puzzle_id = pid;
$$;


-- ---------------------------------------------------------------------
--  FUNCTIONS THE WEBSITE CALLS  (supabase.rpc('name', {...}))
-- ---------------------------------------------------------------------

-- Today's word (Central Time). Falls back to the most recent scheduled day.
create or replace function public.get_today()
returns json language sql stable security definer
set search_path = public
as $$
  select json_build_object(
    'id', p.id, 'category', p.category, 'clues', p.clues, 'alias', p.alias,
    'pattern', p.pattern, 'letter_count', p.letter_count, 'created_at', p.created_at,
    'day', d.day, 'dist', puzzle_dist(p.id), 'reactions', puzzle_reactions(p.id))
  from daily d
  join puzzles p on p.id = d.puzzle_id and p.status = 'approved'
  where d.day <= (now() at time zone 'America/Chicago')::date
  order by d.day desc
  limit 1;
$$;

-- The mailbox: approved puzzles (newest 100), not including today's word.
create or replace function public.get_mailbox()
returns json language sql stable security definer
set search_path = public
as $$
  select coalesce(json_agg(row_to_json(m) order by m.created_at desc), '[]'::json)
  from (
    select p.id, p.category, p.clues, p.alias, p.pattern, p.letter_count, p.created_at,
           puzzle_dist(p.id) as dist, puzzle_reactions(p.id) as reactions
    from puzzles p
    where p.status = 'approved'
      and p.id is distinct from (get_today() ->> 'id')::uuid
    order by p.created_at desc
    limit 100
  ) m;
$$;

-- Check a guess. Returns {correct, close, answer}.
-- The answer is only sent back when the guess is right or the last clue is used.
create or replace function public.check_guess(pid uuid, guess text, clue_no int)
returns json language plpgsql stable security definer
set search_path = public, extensions
as $$
declare
  a        record;
  g        text := norm(guess);
  targets  text[];
  hit      boolean;
  near     boolean;
begin
  select pa.answer, pa.alts into a
  from puzzle_answers pa
  join puzzles p on p.id = pa.puzzle_id
  where pa.puzzle_id = pid and p.status = 'approved';

  if not found then
    return json_build_object('error', 'not_found');
  end if;

  select array_agg(norm(t)) into targets from unnest(array[a.answer] || a.alts) t;

  hit := exists (select 1 from unnest(targets) t
                 where g = t or g = t || 'S' or g || 'S' = t);

  near := not hit and exists (select 1 from unnest(targets) t
                              where length(t) > 4 and extensions.levenshtein(g, t) = 1);

  return json_build_object(
    'correct', hit,
    'close',   near,
    'answer',  case when hit or clue_no >= 5 then a.answer end);
end;
$$;

-- Leave a puzzle. Checks everything, saves it as 'pending', returns its id.
create or replace function public.submit_puzzle(
  p_answer   text,
  p_alts     text[],
  p_category text,
  p_clues    text[],
  p_alias    text
)
returns uuid language plpgsql volatile security definer
set search_path = public, extensions
as $$
declare
  ans  text := upper(regexp_replace(trim(coalesce(p_answer, '')), '\s+', ' ', 'g'));
  n    text := norm(p_answer);
  c    text;
  pid  uuid;
begin
  if length(n) < 2 or length(ans) > 24 or ans !~ '^[A-Z][A-Z \-'']*$' then
    raise exception 'The word must be 2–24 letters.';
  end if;
  if char_length(trim(coalesce(p_category, ''))) not between 1 and 30 then
    raise exception 'Say what kind of thing it is (up to 30 characters).';
  end if;
  if coalesce(array_length(p_clues, 1), 0) <> 5 then
    raise exception 'Exactly five clues are needed.';
  end if;
  foreach c in array p_clues loop
    if char_length(trim(coalesce(c, ''))) not between 6 and 120 then
      raise exception 'Each clue must be 6–120 characters.';
    end if;
    if length(n) > 2 and position(n in norm(c)) > 0 then
      raise exception 'The word cannot appear inside a clue.';
    end if;
  end loop;
  if coalesce(array_length(p_alts, 1), 0) > 5 then
    raise exception 'Up to five other answers.';
  end if;

  insert into puzzles (category, clues, alias, pattern, letter_count, status)
  values (
    lower(trim(p_category)),
    (select array_agg(trim(x)) from unnest(p_clues) x),
    coalesce(nullif(left(trim(coalesce(p_alias, '')), 24), ''), 'unsigned'),
    regexp_replace(ans, '[^ ]', '_', 'g'),
    length(n),
    'pending')
  returning id into pid;

  insert into puzzle_answers (puzzle_id, answer, alts)
  values (pid, ans,
          coalesce((select array_agg(upper(left(trim(x), 24))) from unnest(p_alts) x
                    where trim(x) <> ''), '{}'));
  return pid;
end;
$$;


-- ---------------------------------------------------------------------
--  PERMISSIONS: the site may call only these functions
-- ---------------------------------------------------------------------
revoke execute on function public.norm(text)                                     from public, anon, authenticated;
revoke execute on function public.puzzle_dist(uuid)                              from public, anon, authenticated;
revoke execute on function public.puzzle_reactions(uuid)                         from public, anon, authenticated;
revoke execute on function public.get_today()                                    from public, anon, authenticated;
revoke execute on function public.get_mailbox()                                  from public, anon, authenticated;
revoke execute on function public.check_guess(uuid, text, int)                   from public, anon, authenticated;
revoke execute on function public.submit_puzzle(text, text[], text, text[], text) from public, anon, authenticated;
grant  execute on function public.get_today()                                  to anon, authenticated;
grant  execute on function public.get_mailbox()                                to anon, authenticated;
grant  execute on function public.check_guess(uuid, text, int)                 to anon, authenticated;
grant  execute on function public.submit_puzzle(text, text[], text, text[], text) to anon, authenticated;


-- ---------------------------------------------------------------------
--  STARTER PUZZLES (the five from the game), approved, with today's word
-- ---------------------------------------------------------------------
do $$
declare pid uuid;
begin
  pid := public.submit_puzzle('LIGHTHOUSE', '{}', 'a place', array[
    'I have kept the same promise for a very long time.',
    'I only work while everyone else is asleep.',
    'My whole job is to keep you away from me.',
    'I stand alone where the land gives up.',
    'Ships watch for my beam along the coast.'], 'the editor');
  update public.puzzles set status = 'approved' where id = pid;
  insert into public.daily (day, puzzle_id)
  values ((now() at time zone 'America/Chicago')::date, pid);

  pid := public.submit_puzzle('PATIENCE', '{}', 'a feeling', array[
    'Gardeners are mostly made of me.',
    'I grow thinner the longer the line gets.',
    'Some people insist I am a virtue.',
    'I am also a card game you play alone.',
    'The ability to wait without complaining.'], 'slow walker');
  update public.puzzles set status = 'approved' where id = pid;

  pid := public.submit_puzzle('UMBRELLA', '{}', 'an object', array[
    'I spend most of my life folded in a corner.',
    'I am forgotten the moment I am not needed.',
    'I open up when things get hard.',
    'The wind is my oldest enemy.',
    'You hold me over your head in the rain.'], 'anon');
  update public.puzzles set status = 'approved' where id = pid;

  pid := public.submit_puzzle('NOSTALGIA', '{}', 'a feeling', array[
    'I make old songs sound better than they were.',
    'A smell can summon me faster than a photograph.',
    'I am homesick for a time, not a place.',
    'My Greek roots mean “return” and “pain”.',
    'A sentimental longing for the past.'], 'r.');
  update public.puzzles set status = 'approved' where id = pid;

  pid := public.submit_puzzle('BREAD', array['LOAF'], 'food', array[
    'I rise when no one is watching.',
    'Old slang for money.',
    'Broken and shared at nearly every table on earth.',
    'Flour, water, salt and a little patience.',
    'You toast me in the morning.'], 'the baker’s kid');
  update public.puzzles set status = 'approved' where id = pid;
end $$;


-- =====================================================================
--  YOUR ADMIN CHEAT SHEET (run these in the SQL Editor when needed)
-- =====================================================================
-- See submissions waiting for review (with their answers):
--   select p.id, p.created_at, p.alias, p.category, a.answer, p.clues
--   from puzzles p join puzzle_answers a on a.puzzle_id = p.id
--   where p.status = 'pending' order by p.created_at;
--
-- Approve or reject one:
--   update puzzles set status = 'approved' where id = 'PASTE-ID-HERE';
--   update puzzles set status = 'rejected' where id = 'PASTE-ID-HERE';
--
-- Schedule a word for a date:
--   insert into daily (day, puzzle_id) values ('2026-12-02', 'PASTE-ID-HERE')
--   on conflict (day) do update set puzzle_id = excluded.puzzle_id;


-- =====================================================================
--  UPDATE 1 (applied Nov 30, 2026): new word every midnight, Central Time
-- =====================================================================
-- get_today() now picks the next approved word automatically when no word
-- is scheduled for today: never-used words first (oldest first), then the
-- least recently used. You can still schedule a word for a date in `daily`.
-- Mailbox shows past daily words and approved community words only, never
-- today's word or one scheduled ahead.

create or replace function public.chicago_today()
returns date language sql stable
as $$ select (now() at time zone 'America/Chicago')::date $$;

alter table public.puzzles add column if not exists source text not null default 'community'
  check (source in ('editor', 'community'));

drop function if exists public.get_today();
create function public.get_today()
returns json language plpgsql volatile security definer
set search_path = public
as $$
declare
  d   date := chicago_today();
  pid uuid;
  r   json;
begin
  select dl.puzzle_id into pid
  from daily dl join puzzles p on p.id = dl.puzzle_id and p.status = 'approved'
  where dl.day = d;

  if pid is null then
    select p.id into pid
    from puzzles p
    left join (select puzzle_id, max(day) as last_day from daily group by puzzle_id) u
      on u.puzzle_id = p.id
    where p.status = 'approved'
      and not exists (select 1 from daily f where f.puzzle_id = p.id and f.day > d)
    order by u.last_day nulls first, p.created_at
    limit 1;
    if pid is null then return null; end if;
    insert into daily (day, puzzle_id) values (d, pid)
    on conflict (day) do update set puzzle_id = excluded.puzzle_id
      where not exists (select 1 from puzzles p2 where p2.id = daily.puzzle_id and p2.status = 'approved');
    select puzzle_id into pid from daily where day = d;
  end if;

  select json_build_object(
    'id', p.id, 'category', p.category, 'clues', p.clues, 'alias', p.alias,
    'pattern', p.pattern, 'letter_count', p.letter_count, 'created_at', p.created_at,
    'day', d,
    'number', (select count(*) from daily x where x.day <= d),
    'seconds_to_next', ceil(extract(epoch from ((d + 1)::timestamp at time zone 'America/Chicago') - now()))::int,
    'dist', puzzle_dist(p.id), 'reactions', puzzle_reactions(p.id))
  into r from puzzles p where p.id = pid;
  return r;
end;
$$;

create or replace function public.get_mailbox()
returns json language sql stable security definer
set search_path = public
as $$
  select coalesce(json_agg(row_to_json(m) order by m.created_at desc), '[]'::json)
  from (
    select p.id, p.category, p.clues, p.alias, p.pattern, p.letter_count,
           coalesce((select max(day) from daily dl where dl.puzzle_id = p.id)::timestamptz, p.created_at) as created_at,
           puzzle_dist(p.id) as dist, puzzle_reactions(p.id) as reactions
    from puzzles p
    where p.status = 'approved'
      and not exists (select 1 from daily dl where dl.puzzle_id = p.id and dl.day >= chicago_today())
      and (p.source = 'community'
           or exists (select 1 from daily dl where dl.puzzle_id = p.id and dl.day < chicago_today()))
    order by 7 desc
    limit 100
  ) m;
$$;

revoke execute on function public.chicago_today() from public, anon, authenticated;
revoke execute on function public.get_today()     from public, anon, authenticated;
revoke execute on function public.get_mailbox()   from public, anon, authenticated;
grant  execute on function public.get_today()     to anon, authenticated;
grant  execute on function public.get_mailbox()   to anon, authenticated;

-- Your own starter words: mark them as editor words so they stay out of the
-- mailbox until their day has passed.
-- update public.puzzles set source = 'editor' where alias = 'the editor';


-- =====================================================================
--  UPDATE 2 (applied Dec 1, 2026): optional emails + "my own words"
-- =====================================================================
-- Two private tables (RLS on, no policies, no grants: the website can never read them):
--   submitter_contacts  one optional email per submitted puzzle, for the "you were picked" note
--   subscribers         people who asked to hear when something new arrives
-- submit_puzzle() now also takes p_email, p_updates and p_own_words (must be true).
-- subscribe(p_email, p_source) adds someone to the updates list.
-- The full SQL for this update is in the Supabase migration "emails_and_own_words".
--
-- EMAIL CHEAT SHEET
-- Pending puzzles, with the maker's email if they left one:
--   select p.id, p.created_at, p.alias, a.answer, p.clues, c.email
--   from puzzles p join puzzle_answers a on a.puzzle_id = p.id
--   left join submitter_contacts c on c.puzzle_id = p.id
--   where p.status = 'pending' order by p.created_at;
--
-- Pick a puzzle for a date (approve + schedule), then email the maker:
--   update puzzles set status = 'approved' where id = 'PASTE-ID-HERE';
--   insert into daily (day, puzzle_id) values ('2026-12-08', 'PASTE-ID-HERE')
--   on conflict (day) do update set puzzle_id = excluded.puzzle_id;
--   update submitter_contacts set notified_at = now() where puzzle_id = 'PASTE-ID-HERE';
--
-- Everyone on the updates list:
--   select email, source, created_at from subscribers where unsubscribed_at is null order by created_at;
--
-- Someone unsubscribes:
--   update subscribers set unsubscribed_at = now() where email = 'their@email.com';


-- =====================================================================
--  UPDATE 3 (applied Dec 1, 2026): opt out from "Your Privacy Choices"
-- =====================================================================
-- unsubscribe(p_email) marks an address unsubscribed and turns off update
-- emails for any puzzle it left. Always answers true (never reveals who is listed).
-- Delete someone's email entirely when they write to fewerlinescontact@gmail.com:
--   delete from subscribers where email = 'their@email.com';
--   delete from submitter_contacts where email = 'their@email.com';


-- =====================================================================
--  UPDATE 4 (applied Dec 1, 2026): spam protection + the editor's desk
-- =====================================================================
-- Spam protection (per visitor, keyed by a one-way scrambled network address kept 24 hours):
--   puzzle submissions 5/hour · sign-ups and opt-outs 8/hour · guesses 300/hour
--   finished games 60/hour · reactions 60/hour · at most 400 puzzles pending overall
-- The editor's desk (fewerlines.com/admin.html) uses passphrase-protected functions:
--   admin_overview, admin_set_status, admin_pick, admin_mark_notified
--   10 wrong passphrases in an hour locks that visitor out for the hour.
-- Edge function "pick-puzzle" approves + schedules a puzzle and emails its maker through
-- Resend when the RESEND_API_KEY secret is set (optional MAIL_FROM, e.g. "Fewer Lines <hello@fewerlines.com>").
-- Without it, the desk shows a ready-to-send draft instead.
--
-- Change the desk passphrase (run in the SQL Editor, replace the text in quotes):
--   update admin_settings set key_hash = extensions.crypt('your new passphrase', extensions.gen_salt('bf'));

-- ============================================================
-- UPDATE 5 (Dec 3): admin_stats, the live numbers on admin.html
-- Passphrase-checked like admin_overview. Read-only.
-- ============================================================
-- (Full definition applied as migration 'admin_stats'. To see it:)
-- select pg_get_functiondef('public.admin_stats(text)'::regprocedure);

-- ============================================================
-- UPDATE 6 (Dec 3): phone alerts through the ntfy app
--   * push_owner()        sends one push (max 15 an hour)
--   * puzzle_tipoff       trigger: a push when a stranger sends a puzzle
--                         (name and category only, never the answer)
--   * nightly_report()    9 PM Chicago summary; pg_cron runs it hourly
--                         and it only sends at 9 PM
-- Your private topic name is in admin_settings.notify_topic.
-- Test it any time:   select public.nightly_report(true);
-- Turn the report off: select cron.unschedule('fewerlines-nightly-report');
-- Turn tip-offs off:   drop trigger puzzle_tipoff on public.puzzles;
-- ============================================================

-- ============================================================
-- UPDATE 7 (Dec 3): security tidy-up
--   pg_net moved to the extensions schema (security advisor warning).
--   Every page now has a Content Security Policy meta tag: scripts only
--   from the site itself, data only to this Supabase project.
-- ============================================================

-- UPDATE 8 (Dec 8): see every word ahead of time on admin.html
--   admin_overview now also returns 'queue': every approved word that has
--   never been a daily word, oldest first, the same order get_today() takes
--   them. The desk's "Coming up" table walks the days from today: a day set
--   in `daily` keeps its word, any other day takes the next queue word.
--   'upcoming' rows now carry the category too. (Applied as the migration
--   admin_overview_queue_preview.)
-- ============================================================

-- UPDATE 9 (Dec 12): returning makers
--   maker_earlier_days(puzzle, day): the first live day of each other approved
--   word left with the same email address, before that day. admin_email_payload
--   and admin_pick return it as 'earlier'; the desk's "chosen" email then opens
--   with "Welcome back! This is your second/third… word" and the subject says
--   "chosen again". (Applied as the migration returning_maker_emails.)
-- ============================================================

-- UPDATE 10 (Dec 12): the weekly email, "The week's words"
--   newsletter_sends logs each send. admin_weekly_payload gives the seven
--   words that ended yesterday (first line, maker, plays), today's number,
--   tomorrow's maker and the active subscribers; admin_mark_weekly_sent logs
--   it. The desk builds the email and opens Gmail with everyone in Bcc.
--   Cron 'fewerlines-weekly-nudge' pings the phone at 9 AM Chicago on Sundays
--   if nothing went out in the last five days. (Migration weekly_words_newsletter.)
-- ============================================================

-- UPDATE 11 (Dec 12): "Today on X" on the desk
--   admin_today_post(key) gives today's number, category, length, maker and
--   line I (never the answer); the desk writes the post and opens X with it.
--   (Migration admin_today_post.)
-- ============================================================

-- UPDATE 12 (Dec 12): hardening before traction
--   * admin_ok pings the owner's phone at 20 / 100 / 500 wrong passphrases in an
--     hour from anywhere (each address is still locked after 10).
--   * Only words that have gone live can be read directly: puzzles and daily
--     select policies now require a daily row with day <= chicago_today();
--     plays and reactions only for live words. chicago_today() is executable
--     by anon/authenticated (the policies call it).
--   * anon/authenticated keep only SELECT on daily and puzzles and INSERT on
--     plays and reactions; everything else goes through the functions.
--   (Migrations admin_bruteforce_alert, publish_only_reads_and_tight_grants.)
-- ============================================================

-- UPDATE 13 (Dec 12): Pop culture bonus rounds (migration pop_culture_bonus)
--   * puzzles.kind ('daily' | 'bonus'); new status 'bonus'. A bonus is never 'approved',
--     so get_today(), the queue, the mailbox and the public puzzles policy never see it.
--   * table bonus(puzzle_id, day unique, theme, hint): when each bonus goes live.
--   * is_live_bonus(pid); plays/reactions accept live daily words or live bonus rounds.
--   * check_guess accepts live bonus rounds; get_bonus_list() lists live ones, never answers.
--   * submit_puzzle gains p_bonus (letters and numbers allowed for titles).
--   * desk: admin_set_status keeps a bonus out of the queue (status 'bonus');
--     admin_bonus_pick(key, id, day, theme, hint) gives it a day; admin_pick refuses
--     bonus rounds; admin_overview adds pending.kind, 'bonus' and 'next_bonus_day'.
--   * First three, by the editor: Movie night No. 1 (Dec 12), TV night (Dec 14),
--     Movie night (Dec 15).
-- ============================================================
-- UPDATE 13b (Dec 12, later): Movie night No. 2 added for Dec 13 (so there is a new bonus every day
-- through Dec 15). Site: the Pop culture tab now opens the newest bonus round directly; the list of
-- all bonus rounds moved to #popall.
-- UPDATE 14 (Dec 13): admin_overview's 'bonus' rows also carry first_clue and letter_count, for the
-- desk's "Write today's Pop culture post" (X) button. Line I only, never the answer.

-- UPDATE 15 (Dec 13): phone ping per new visitor per day (migrations visitor_pings, visitor_pings_cleanup)
--   * table visit_pings(ip_hash, day): the scrambled network code and the day, nothing else;
--     cleared by cron 'fewerlines-visit-cleanup' at 00:05 Chicago and on each new day.
--   * hello(p_src, p_view): 30 calls an hour per visitor; first call of the day sends
--     "Someone is on Fewer Lines" through push_owner, only while pushes in the last hour < 10,
--     so new-puzzle and passphrase alerts always have room.
--   * Site sends one hello per browser per day; browsers that opened admin.html are marked
--     fl_owner and never send it. Privacy policy notes the daily visitor count.

-- UNSAID (separate project bwmvraswkesolsaybokv), Dec 13: safety (migration safety_reports_desk)
--   * letters: hidden, hidden_at, report_count. letter_reports(letter_id, ip_hash, reason, at).
--   * letters_for(name) returns id too and skips hidden letters.
--   * report_letter(id, reason): one per visitor per letter, 10 an hour; the first report and
--     the hiding (at 3 reports) send a phone alert; 3 reports hide the letter.
--   * letters_guard blocks contact details (phone numbers, emails, @handles), links and slurs.
--   * unsaid_settings holds a copy of the desk's scrambled passphrase and the phone topic
--     (values not in this file). If the desk passphrase changes, update both projects.
--   * admin_letters(key, view, limit) and admin_set_hidden(key, id, hidden) for the
--     "Unsaid letters" section of this desk (admin.html#unsaid).
