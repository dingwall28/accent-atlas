create extension if not exists citext with schema extensions;

create table public.profiles (
  id uuid primary key references auth.users(id) on delete cascade,
  username extensions.citext not null unique,
  invite_code text not null unique check (invite_code ~ '^[A-Z0-9]{6}$'),
  coach text not null check (coach in ('evelyn', 'theo')),
  setting text not null check (setting in ('academy', 'pub')),
  xp integer not null default 0 check (xp >= 0),
  streak integer not null default 0 check (streak >= 0),
  wins integer not null default 0 check (wins >= 0),
  last_activity_at timestamptz,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  constraint username_format check (username::text ~ '^[A-Za-z0-9_]{3,20}$')
);

create table public.lesson_progress (
  user_id uuid not null references public.profiles(id) on delete cascade,
  lesson_id text not null,
  best_score numeric(5,2) not null default 0 check (best_score between 0 and 100),
  stars smallint not null default 0 check (stars between 0 and 3),
  attempts integer not null default 0 check (attempts >= 0),
  passed_phrase_ids text[] not null default '{}',
  mastered_at timestamptz,
  updated_at timestamptz not null default now(),
  primary key (user_id, lesson_id)
);

create table public.friend_requests (
  id uuid primary key default gen_random_uuid(),
  requester_id uuid not null references public.profiles(id) on delete cascade,
  addressee_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'pending' check (status in ('pending', 'accepted', 'declined', 'cancelled')),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  check (requester_id <> addressee_id)
);

create unique index one_pending_friend_request
  on public.friend_requests (least(requester_id, addressee_id), greatest(requester_id, addressee_id))
  where status = 'pending';

create table public.friendships (
  user_low uuid not null references public.profiles(id) on delete cascade,
  user_high uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (user_low, user_high),
  check (user_low < user_high)
);

create table public.blocks (
  blocker_id uuid not null references public.profiles(id) on delete cascade,
  blocked_id uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker_id, blocked_id),
  check (blocker_id <> blocked_id)
);

create table public.username_reports (
  id uuid primary key default gen_random_uuid(),
  reporter_id uuid not null references public.profiles(id) on delete cascade,
  reported_id uuid not null references public.profiles(id) on delete cascade,
  reason text not null check (char_length(reason) between 3 and 500),
  status text not null default 'open' check (status in ('open', 'reviewed', 'actioned', 'dismissed')),
  created_at timestamptz not null default now(),
  check (reporter_id <> reported_id)
);

create table public.course_content (
  version text not null,
  accent text not null check (accent in ('modern-rp', 'irish', 'scottish', 'australian', 'canadian')),
  enabled boolean not null default false,
  manifest jsonb not null,
  published_at timestamptz,
  primary key (version, accent)
);

create table public.challenge_packs (
  id text primary key,
  accent text not null check (accent in ('modern-rp', 'irish', 'scottish', 'australian', 'canadian')),
  phrase_ids text[] not null check (cardinality(phrase_ids) = 5),
  minimum_lesson_order integer not null default 1 check (minimum_lesson_order >= 1),
  enabled boolean not null default true,
  created_at timestamptz not null default now()
);

create table public.challenges (
  id uuid primary key default gen_random_uuid(),
  pack_id text not null references public.challenge_packs(id),
  accent text not null check (accent in ('modern-rp', 'irish', 'scottish', 'australian', 'canadian')),
  phrase_ids text[] not null check (cardinality(phrase_ids) = 5),
  challenger_id uuid not null references public.profiles(id) on delete cascade,
  challenged_id uuid not null references public.profiles(id) on delete cascade,
  status text not null default 'active' check (status in ('active', 'completed', 'expired')),
  winner_id uuid references public.profiles(id) on delete set null,
  created_at timestamptz not null default now(),
  expires_at timestamptz not null default (now() + interval '48 hours'),
  completed_at timestamptz,
  check (challenger_id <> challenged_id)
);

create index challenges_by_challenger on public.challenges (challenger_id, created_at desc);
create index challenges_by_challenged on public.challenges (challenged_id, created_at desc);

create table public.challenge_performances (
  challenge_id uuid not null references public.challenges(id) on delete cascade,
  user_id uuid not null references public.profiles(id) on delete cascade,
  best_scores_by_phrase jsonb not null default '{}',
  critical_scores_by_phrase jsonb not null default '{}',
  attempt_counts_by_phrase jsonb not null default '{}',
  completed_at timestamptz,
  reward_awarded boolean not null default false,
  primary key (challenge_id, user_id)
);

create table public.assessment_attempts (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  phrase_id text not null,
  lesson_id text,
  challenge_id uuid references public.challenges(id) on delete cascade,
  overall numeric(5,2) not null check (overall between 0 and 100),
  pronunciation numeric(5,2) not null check (pronunciation between 0 and 100),
  fluency numeric(5,2) not null check (fluency between 0 and 100),
  prosody numeric(5,2) not null check (prosody between 0 and 100),
  completeness numeric(5,2) not null check (completeness between 0 and 100),
  critical_feature numeric(5,2) not null check (critical_feature between 0 and 100),
  created_at timestamptz not null default now()
);

create index assessment_attempts_user_time
  on public.assessment_attempts (user_id, created_at desc);

create table public.scoring_rate_limits (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  window_started_at timestamptz not null default now(),
  attempt_count integer not null default 0 check (attempt_count >= 0)
);

alter table public.profiles enable row level security;
alter table public.lesson_progress enable row level security;
alter table public.friend_requests enable row level security;
alter table public.friendships enable row level security;
alter table public.blocks enable row level security;
alter table public.username_reports enable row level security;
alter table public.course_content enable row level security;
alter table public.challenge_packs enable row level security;
alter table public.challenges enable row level security;
alter table public.challenge_performances enable row level security;
alter table public.assessment_attempts enable row level security;
alter table public.scoring_rate_limits enable row level security;

revoke all on all tables in schema public from anon, authenticated;
grant usage on schema public to authenticated;
grant select on public.profiles, public.lesson_progress, public.course_content,
  public.challenge_packs, public.challenges, public.challenge_performances to authenticated;

create policy "users can read their profile"
  on public.profiles for select to authenticated
  using (id = (select auth.uid()));

create policy "users can read their progress"
  on public.lesson_progress for select to authenticated
  using (user_id = (select auth.uid()));

create policy "authenticated users can read published course content"
  on public.course_content for select to authenticated
  using (enabled and published_at is not null);

create policy "authenticated users can read enabled challenge packs"
  on public.challenge_packs for select to authenticated
  using (enabled);

create policy "participants can read their challenges"
  on public.challenges for select to authenticated
  using ((select auth.uid()) in (challenger_id, challenged_id));

create policy "participants can read revealed performances"
  on public.challenge_performances for select to authenticated
  using (
    user_id = (select auth.uid())
    or exists (
      select 1 from public.challenges c
      where c.id = challenge_id
        and (select auth.uid()) in (c.challenger_id, c.challenged_id)
        and c.status in ('completed', 'expired')
    )
  );

insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types)
values ('actor-audio', 'actor-audio', false, 15728640, array['audio/mp4', 'audio/aac'])
on conflict (id) do update set
  public = excluded.public,
  file_size_limit = excluded.file_size_limit,
  allowed_mime_types = excluded.allowed_mime_types;

create policy "signed-in users can download actor audio"
  on storage.objects for select to authenticated
  using (bucket_id = 'actor-audio' and (storage.foldername(name))[1] = 'v1');

create or replace function public.server_create_profile(
  p_user_id uuid,
  p_username text,
  p_coach text,
  p_setting text
) returns public.profiles
language plpgsql
security definer
set search_path = ''
as $$
declare
  created_profile public.profiles;
  code text;
begin
  if p_username !~ '^[A-Za-z0-9_]{3,20}$' then
    raise exception 'Username must be 3–20 letters, numbers, or underscores.' using errcode = '22023';
  end if;

  loop
    code := upper(substr(encode(extensions.gen_random_bytes(6), 'hex'), 1, 6));
    exit when not exists (select 1 from public.profiles p where p.invite_code = code);
  end loop;

  insert into public.profiles (id, username, invite_code, coach, setting)
  values (p_user_id, p_username, code, p_coach, p_setting)
  returning * into created_profile;
  return created_profile;
exception
  when unique_violation then
    raise exception 'That username is already in use.' using errcode = '23505';
end;
$$;

create or replace function public.server_respond_friend_request(
  p_user_id uuid,
  p_request_id uuid,
  p_accept boolean
) returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  request_row public.friend_requests;
begin
  select * into request_row
  from public.friend_requests
  where id = p_request_id and addressee_id = p_user_id and status = 'pending'
  for update;

  if not found then
    raise exception 'Friend request not found.' using errcode = 'P0002';
  end if;

  update public.friend_requests
  set status = case when p_accept then 'accepted' else 'declined' end,
      updated_at = now()
  where id = p_request_id;

  if p_accept then
    insert into public.friendships (user_low, user_high)
    values (
      least(request_row.requester_id, request_row.addressee_id),
      greatest(request_row.requester_id, request_row.addressee_id)
    ) on conflict do nothing;
  end if;
end;
$$;

create or replace function public.server_apply_assessment(
  p_user_id uuid,
  p_phrase_id text,
  p_lesson_id text,
  p_challenge_id uuid,
  p_is_boss boolean,
  p_pronunciation numeric,
  p_fluency numeric,
  p_prosody numeric,
  p_completeness numeric,
  p_critical_feature numeric
) returns jsonb
language plpgsql
security definer
set search_path = ''
as $$
declare
  calculated_overall numeric(5,2);
  star_count smallint := 0;
  did_master boolean := false;
  already_mastered boolean := false;
  prior_attempts integer := 0;
  challenge_row public.challenges;
  performance_row public.challenge_performances;
  attempts jsonb;
  best_scores jsonb;
  critical_scores jsonb;
begin
  calculated_overall := round(
    p_pronunciation * 0.50 + p_fluency * 0.20 +
    p_prosody * 0.20 + p_completeness * 0.10, 2
  );

  insert into public.assessment_attempts (
    user_id, phrase_id, lesson_id, challenge_id, overall,
    pronunciation, fluency, prosody, completeness, critical_feature
  ) values (
    p_user_id, p_phrase_id, p_lesson_id, p_challenge_id, calculated_overall,
    p_pronunciation, p_fluency, p_prosody, p_completeness, p_critical_feature
  );

  if p_challenge_id is not null then
    select * into challenge_row from public.challenges
    where id = p_challenge_id and p_user_id in (challenger_id, challenged_id)
    for update;

    if not found or challenge_row.status <> 'active' or challenge_row.expires_at <= now()
      or not (p_phrase_id = any(challenge_row.phrase_ids)) then
      raise exception 'This challenge attempt is no longer valid.' using errcode = '22023';
    end if;

    select * into performance_row from public.challenge_performances
    where challenge_id = p_challenge_id and user_id = p_user_id for update;
    attempts := coalesce(performance_row.attempt_counts_by_phrase, '{}'::jsonb);
    prior_attempts := coalesce((attempts ->> p_phrase_id)::integer, 0);
    if prior_attempts >= 3 then
      raise exception 'The three-attempt limit has been reached.' using errcode = '22023';
    end if;

    best_scores := coalesce(performance_row.best_scores_by_phrase, '{}'::jsonb);
    critical_scores := coalesce(performance_row.critical_scores_by_phrase, '{}'::jsonb);
    attempts := jsonb_set(attempts, array[p_phrase_id], to_jsonb(prior_attempts + 1), true);
    best_scores := jsonb_set(
      best_scores, array[p_phrase_id],
      to_jsonb(greatest(coalesce((best_scores ->> p_phrase_id)::numeric, 0), calculated_overall)), true
    );
    critical_scores := jsonb_set(
      critical_scores, array[p_phrase_id],
      to_jsonb(greatest(coalesce((critical_scores ->> p_phrase_id)::numeric, 0), p_critical_feature)), true
    );

    insert into public.challenge_performances (
      challenge_id, user_id, best_scores_by_phrase, critical_scores_by_phrase,
      attempt_counts_by_phrase, completed_at
    ) values (
      p_challenge_id, p_user_id, best_scores, critical_scores, attempts,
      case when (select bool_and(best_scores ? phrase) from unnest(challenge_row.phrase_ids) phrase)
        then now() else null end
    ) on conflict (challenge_id, user_id) do update set
      best_scores_by_phrase = excluded.best_scores_by_phrase,
      critical_scores_by_phrase = excluded.critical_scores_by_phrase,
      attempt_counts_by_phrase = excluded.attempt_counts_by_phrase,
      completed_at = excluded.completed_at;

    return jsonb_build_object('overall', calculated_overall, 'mastered', false, 'stars', 0);
  end if;

  if p_lesson_id is not null then
    select mastered_at is not null into already_mastered
    from public.lesson_progress
    where user_id = p_user_id and lesson_id = p_lesson_id;
    already_mastered := coalesce(already_mastered, false);
    did_master := p_is_boss and calculated_overall >= 80 and p_critical_feature >= 75;
    star_count := case
      when calculated_overall >= 93 then 3
      when calculated_overall >= 85 then 2
      when calculated_overall >= 80 then 1
      else 0 end;

    insert into public.lesson_progress (
      user_id, lesson_id, best_score, stars, attempts, passed_phrase_ids, mastered_at
    ) values (
      p_user_id, p_lesson_id, calculated_overall,
      case when did_master then star_count else 0 end, 1,
      case when calculated_overall >= 70 then array[p_phrase_id] else '{}' end,
      case when did_master then now() else null end
    ) on conflict (user_id, lesson_id) do update set
      best_score = greatest(public.lesson_progress.best_score, excluded.best_score),
      stars = greatest(public.lesson_progress.stars, excluded.stars),
      attempts = public.lesson_progress.attempts + 1,
      passed_phrase_ids = case when calculated_overall >= 70
        then array(select distinct unnest(public.lesson_progress.passed_phrase_ids || array[p_phrase_id]))
        else public.lesson_progress.passed_phrase_ids end,
      mastered_at = coalesce(public.lesson_progress.mastered_at, excluded.mastered_at),
      updated_at = now();

    if did_master and not already_mastered then
      update public.profiles
      set xp = xp + 100 + least(30, greatest(0, floor(calculated_overall - 70)::integer)),
          streak = case
            when last_activity_at is null then 1
            when last_activity_at::date = current_date then streak
            when last_activity_at::date = current_date - 1 then streak + 1
            else 1 end,
          last_activity_at = now(), updated_at = now()
      where id = p_user_id;
    end if;
  end if;

  return jsonb_build_object(
    'overall', calculated_overall,
    'mastered', did_master,
    'stars', case when did_master then star_count else 0 end
  );
end;
$$;

create or replace function public.server_consume_score_quota(p_user_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  quota public.scoring_rate_limits;
begin
  insert into public.scoring_rate_limits (user_id, attempt_count)
  values (p_user_id, 0)
  on conflict (user_id) do nothing;

  select * into quota from public.scoring_rate_limits
  where user_id = p_user_id for update;

  if quota.window_started_at <= now() - interval '1 hour' then
    update public.scoring_rate_limits
    set window_started_at = now(), attempt_count = 1
    where user_id = p_user_id;
  elsif quota.attempt_count >= 60 then
    raise exception 'Hourly scoring limit reached.' using errcode = '54000';
  else
    update public.scoring_rate_limits
    set attempt_count = attempt_count + 1
    where user_id = p_user_id;
  end if;
end;
$$;

create or replace function public.server_finalize_challenge(p_challenge_id uuid)
returns void
language plpgsql
security definer
set search_path = ''
as $$
declare
  challenge_row public.challenges;
  first_performance public.challenge_performances;
  second_performance public.challenge_performances;
  first_complete boolean;
  second_complete boolean;
  expired boolean;
  first_average numeric := 0;
  second_average numeric := 0;
  first_critical numeric := 0;
  second_critical numeric := 0;
  winner uuid := null;
  phrase text;
begin
  select * into challenge_row from public.challenges
  where id = p_challenge_id for update;
  if not found or challenge_row.status <> 'active' then return; end if;

  select * into first_performance from public.challenge_performances
  where challenge_id = p_challenge_id and user_id = challenge_row.challenger_id for update;
  select * into second_performance from public.challenge_performances
  where challenge_id = p_challenge_id and user_id = challenge_row.challenged_id for update;

  first_complete := true;
  second_complete := true;
  foreach phrase in array challenge_row.phrase_ids loop
    first_complete := first_complete and first_performance.best_scores_by_phrase ? phrase;
    second_complete := second_complete and second_performance.best_scores_by_phrase ? phrase;
    first_average := first_average + coalesce((first_performance.best_scores_by_phrase ->> phrase)::numeric, 0);
    second_average := second_average + coalesce((second_performance.best_scores_by_phrase ->> phrase)::numeric, 0);
    first_critical := first_critical + coalesce((first_performance.critical_scores_by_phrase ->> phrase)::numeric, 0);
    second_critical := second_critical + coalesce((second_performance.critical_scores_by_phrase ->> phrase)::numeric, 0);
  end loop;
  expired := challenge_row.expires_at <= now();
  if not (expired or (first_complete and second_complete)) then return; end if;

  if first_complete and not second_complete then winner := challenge_row.challenger_id;
  elsif second_complete and not first_complete then winner := challenge_row.challenged_id;
  elsif first_complete and second_complete then
    if abs(first_average - second_average) >= 0.25 then
      winner := case when first_average > second_average
        then challenge_row.challenger_id else challenge_row.challenged_id end;
    elsif abs(first_critical - second_critical) >= 0.25 then
      winner := case when first_critical > second_critical
        then challenge_row.challenger_id else challenge_row.challenged_id end;
    end if;
  end if;

  if first_complete and not first_performance.reward_awarded then
    update public.profiles set
      xp = xp + 50,
      streak = case
        when last_activity_at is null then 1
        when last_activity_at::date = current_date then streak
        when last_activity_at::date = current_date - 1 then streak + 1
        else 1 end,
      last_activity_at = now(), updated_at = now()
    where id = challenge_row.challenger_id;
    update public.challenge_performances set reward_awarded = true
    where challenge_id = p_challenge_id and user_id = challenge_row.challenger_id;
  end if;
  if second_complete and not second_performance.reward_awarded then
    update public.profiles set
      xp = xp + 50,
      streak = case
        when last_activity_at is null then 1
        when last_activity_at::date = current_date then streak
        when last_activity_at::date = current_date - 1 then streak + 1
        else 1 end,
      last_activity_at = now(), updated_at = now()
    where id = challenge_row.challenged_id;
    update public.challenge_performances set reward_awarded = true
    where challenge_id = p_challenge_id and user_id = challenge_row.challenged_id;
  end if;
  if winner is not null then
    update public.profiles set xp = xp + 25, wins = wins + 1, updated_at = now()
    where id = winner;
  end if;

  update public.challenges set
    status = case when first_complete and second_complete then 'completed' else 'expired' end,
    winner_id = winner,
    completed_at = now()
  where id = p_challenge_id;
end;
$$;

revoke all on function public.server_create_profile(uuid, text, text, text) from public, anon, authenticated;
revoke all on function public.server_respond_friend_request(uuid, uuid, boolean) from public, anon, authenticated;
revoke all on function public.server_apply_assessment(uuid, text, text, uuid, boolean, numeric, numeric, numeric, numeric, numeric) from public, anon, authenticated;
revoke all on function public.server_consume_score_quota(uuid) from public, anon, authenticated;
revoke all on function public.server_finalize_challenge(uuid) from public, anon, authenticated;
grant execute on function public.server_create_profile(uuid, text, text, text) to service_role;
grant execute on function public.server_respond_friend_request(uuid, uuid, boolean) to service_role;
grant execute on function public.server_apply_assessment(uuid, text, text, uuid, boolean, numeric, numeric, numeric, numeric, numeric) to service_role;
grant execute on function public.server_consume_score_quota(uuid) to service_role;
grant execute on function public.server_finalize_challenge(uuid) to service_role;

insert into public.challenge_packs (id, accent, phrase_ids, minimum_lesson_order, enabled)
values
  ('starter-five', 'modern-rp', array[
    'u1-l4-ear-reset-phrase-1','u1-l4-ear-reset-phrase-2','u1-l4-ear-reset-phrase-3',
    'u1-l4-ear-reset-phrase-4','u1-l4-ear-reset-phrase-5'
  ], 4, true),
  ('final-five', 'modern-rp', array[
    'u6-l4-final-phrase-1','u6-l4-final-phrase-2','u6-l4-final-phrase-3',
    'u6-l4-final-phrase-4','u6-l4-final-phrase-5'
  ], 24, true)
on conflict (id) do nothing;

insert into public.course_content (version, accent, enabled, manifest, published_at)
values
  ('catalog-1', 'irish', false, '{"status":"coming-soon"}', null),
  ('catalog-1', 'scottish', false, '{"status":"coming-soon"}', null),
  ('catalog-1', 'australian', false, '{"status":"coming-soon"}', null),
  ('catalog-1', 'canadian', false, '{"status":"coming-soon"}', null)
on conflict (version, accent) do nothing;
