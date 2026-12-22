-- المرحلة 2: تعليق المدير عند الإبطال، تقرير الكفاءة الأسبوعي ونجم الأسبوع، نماذج الرسائل (خبرة وتزكية)
alter table hr_jobs add column end_comment text, add column rehire text check (rehire in ('yes','care','no'));
create table hr_reviews (          -- تقرير كفاءة أسبوعي واحد لكل موظف؛ الأسبوع يبدأ السبت
  id bigserial primary key, job_id uuid not null references hr_jobs, branch_id uuid not null references hr_branches, week date not null check (extract(dow from week) = 6),
  scores int[] not null check (cardinality(scores) = 4 and 1 <= all(scores) and 5 >= all(scores)), note text not null default '', star boolean not null default false,
  amount numeric check (amount > 0), bonus text check (bonus in ('pending','approved','rejected')), entry_id bigint references hr_entries, bonus_by uuid,
  by uuid, at timestamptz not null default now(), unique (job_id, week), check ((amount is null) = (bonus is null)));
create unique index hr_reviews_one_star on hr_reviews(branch_id, week) where star;
create table hr_templates (id serial primary key, name text not null unique, body text not null, active boolean not null default true, sort int not null default 100);
create table hr_letters (          -- نص الرسالة محفوظ كما صدر، ولا يتغير بتعديل النموذج
  id bigint generated always as identity (start with 1001) primary key, person_id uuid not null references hr_people, name text not null, body text not null, at timestamptz not null default now(), by uuid);
do $$ declare t text; begin
  foreach t in array array['hr_reviews','hr_templates','hr_letters'] loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;

create function hr_week(d date) returns date language sql immutable set search_path = public as $$ select d - ((extract(dow from d)::int + 1) % 7) $$;

-- ===== الكفاءة =====
create function hr_kpi(b uuid, w date) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare s date := hr_week(w);
begin
  perform hr_need(hr_is('manager','hr','admin') and hr_branch_ok(b));
  return jsonb_build_object('week', s, 'can', hr_is('manager','admin') and s between hr_week(hr_today()) - 7 and hr_week(hr_today()),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object('job_id', j.id, 'person_id', p.id, 'name', p.name, 'title_id', j.title_id, 'scores', r.scores, 'note', r.note, 'star', coalesce(r.star, false), 'amount', r.amount, 'bonus', r.bonus,
        'late', (select count(*) from hr_attendance a where a.job_id = j.id and a.day between s and s + 6 and a.status = 'late'),
        'absent', (select count(*) from hr_attendance a where a.job_id = j.id and a.day between s and s + 6 and a.status in ('absent','awol'))) order by r.star desc nulls last, p.name), '[]')
      from hr_jobs j join hr_people p on p.id = j.person_id left join hr_reviews r on r.job_id = j.id and r.week = s
      where j.branch_id = b and j.status in ('active','ended') and j.start_date <= s + 6 and coalesce(j.end_date, s) >= s));
end $$;
create function hr_save_kpi(j uuid, w date, p jsonb) returns void language plpgsql security definer set search_path = public as $$
declare jb hr_jobs; o hr_reviews; s date := hr_week(w); sc int[]; amt numeric := (p->>'amount')::numeric; st boolean := coalesce((p->>'star')::boolean, false);
begin
  select * into jb from hr_jobs where id = j;
  perform hr_need(hr_is('manager','admin') and hr_branch_ok(jb.branch_id));
  if s not between hr_week(hr_today()) - 7 and hr_week(hr_today()) then raise exception 'التقييم لهذا الأسبوع أو الأسبوع الماضي فقط'; end if;
  if jb.status not in ('active','ended') or jb.start_date > s + 6 or jb.end_date < s then raise exception 'الموظف لم يعمل في هذا الأسبوع'; end if;
  sc := array(select x::int from jsonb_array_elements_text(coalesce(p->'scores', '[]')) x);
  if cardinality(sc) <> 4 or not (1 <= all(sc) and 5 >= all(sc)) then raise exception 'قيّم كل البنود من 1 إلى 5'; end if;
  if amt is not null and amt <= 0 then raise exception 'قيمة المكافأة غير صحيحة'; end if;
  perform pg_advisory_xact_lock(hashtext(jb.branch_id::text || s));
  select * into o from hr_reviews where job_id = j and week = s;
  if o.bonus = 'approved' and amt is distinct from o.amount then raise exception 'المكافأة اعتُمدت ولا يمكن تغيير قيمتها'; end if;
  if st then update hr_reviews set star = false where branch_id = jb.branch_id and week = s and star and job_id <> j; end if;
  insert into hr_reviews(job_id, branch_id, week, scores, note, star, amount, bonus, by) values (j, jb.branch_id, s, sc, left(btrim(coalesce(p->>'note', '')), 500), st, amt, case when amt is not null then 'pending' end, auth.uid())
  on conflict (job_id, week) do update set scores = excluded.scores, note = excluded.note, star = excluded.star, amount = excluded.amount, by = excluded.by, at = now(),
    bonus = case when hr_reviews.amount is not distinct from excluded.amount then hr_reviews.bonus else excluded.bonus end;
  perform hr_add_log('kpi', jsonb_build_object('job', j, 'week', s, 'data', p));
end $$;
-- المكافأة التي يقترحها مدير الفرع لا تدخل المرتب إلا باعتماد المحاسب
create function hr_bonus_list(b uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_is('accountant','finance','hr','admin') and hr_branch_ok(b));
  return (select coalesce(jsonb_agg(jsonb_build_object('id', r.id, 'name', p.name, 'week', r.week, 'amount', r.amount, 'star', r.star, 'note', r.note, 'by', hr_user_name(r.by)) order by r.id), '[]')
    from hr_reviews r join hr_jobs j on j.id = r.job_id join hr_people p on p.id = j.person_id where r.branch_id = b and r.bonus = 'pending');
end $$;
create function hr_bonus_decide(rid bigint, ok boolean) returns void language plpgsql security definer set search_path = public as $$
declare r hr_reviews; jb hr_jobs; d date; e bigint;
begin
  select * into r from hr_reviews where id = rid for update;
  perform hr_need(hr_is('accountant','finance','admin') and hr_branch_ok(r.branch_id));
  if r.bonus is distinct from 'pending' then raise exception 'هذه المكافأة ليست قيد الانتظار'; end if;
  if ok then
    select * into jb from hr_jobs where id = r.job_id;
    d := least(hr_today(), coalesce(jb.end_date, hr_today()));
    perform hr_need_open(r.branch_id, d);
    insert into hr_entries(job_id, branch_id, day, kind, amount, note, by) values (r.job_id, r.branch_id, d, 'bonus', r.amount, case when r.star then 'نجم الأسبوع ' else 'تقرير كفاءة ' end || to_char(r.week, 'DD/MM/YYYY'), auth.uid()) returning id into e;
  end if;
  update hr_reviews set bonus = case when ok then 'approved' else 'rejected' end, entry_id = e, bonus_by = auth.uid() where id = rid;
  perform hr_add_log('bonus_decide', jsonb_build_object('review', rid, 'ok', ok));
end $$;

-- ===== الرسائل =====
create function hr_ar_count(n int, one text, two text, few text, many text) returns text language sql immutable set search_path = public as $$
  select case when n = 1 then one when n = 2 then two when n between 3 and 10 then n || ' ' || few else n || ' ' || many end $$;
create function hr_duration(a date, z date) returns text language sql immutable set search_path = public as $$
  select coalesce(nullif(concat_ws(' و', case when y > 0 then hr_ar_count(y, 'سنة', 'سنتين', 'سنوات', 'سنة') end, case when m > 0 then hr_ar_count(m, 'شهر', 'شهرين', 'أشهر', 'شهراً') end,
    case when y = 0 and d > 0 then hr_ar_count(d, 'يوم', 'يومين', 'أيام', 'يوماً') end), ''), 'يوم')
  from (select extract(year from g)::int y, extract(month from g)::int m, extract(day from g)::int d from (select age(z + 1, a) g) q) x $$;
create function hr_issue_letter(j uuid, tid int) returns jsonb language plpgsql security definer set search_path = public as $$
declare jb hr_jobs; p hr_people; t hr_templates; l hr_letters; k text; v text; x text; m jsonb;
begin
  perform hr_need(hr_is('admin','hr'));
  select * into jb from hr_jobs where id = j and status in ('active','ended');
  select * into t from hr_templates where id = tid and active;
  if jb.id is null then raise exception 'اختر فترة عمل الموظف'; end if;
  if t.id is null then raise exception 'اختر النموذج'; end if;
  select * into p from hr_people where id = jb.person_id;
  m := jsonb_build_object('الاسم', p.name, 'الوظيفة', (select name from hr_titles where id = jb.title_id), 'الفرع', (select name from hr_branches where id = jb.branch_id),
    'تاريخ_المباشرة', to_char(jb.start_date, 'DD/MM/YYYY'), 'تاريخ_الانتهاء', coalesce(to_char(jb.end_date, 'DD/MM/YYYY'), 'تاريخه'), 'المدة', hr_duration(jb.start_date, coalesce(jb.end_date, hr_today())),
    'الجنسية', coalesce(nullif(p.extra->>'nation', ''), '..........'), 'رقم_الوثيقة', coalesce(nullif(p.extra->>'nid', ''), '..........'), 'التاريخ', to_char(hr_today(), 'DD/MM/YYYY'));
  -- استبدال بمرور واحد حتى لا يُفسَّر نص داخل بيانات الموظف كرمز
  x := '';
  for k, v in select r[1], r[2] from regexp_matches(t.body, '([^{]*)(\{[^{}]*\}|\{|$)', 'g') r loop
    x := x || k || case when v ~ '^\{[^{}]+\}$' then coalesce(m->>btrim(btrim(v, '{}')), v) else v end;
  end loop;
  insert into hr_letters(person_id, name, body, by) values (p.id, t.name, x, auth.uid()) returning * into l;
  perform hr_add_log('letter', jsonb_build_object('id', l.id, 'person', p.id, 'template', t.name));
  return to_jsonb(l) - 'by';
end $$;

-- ===== تحديث الدوال السابقة =====
create or replace function hr_run_request(rid bigint) returns void language plpgsql security definer set search_path = public as $$
declare r hr_requests; j hr_jobs; d date;
begin
  select * into r from hr_requests where id = rid;
  select * into j from hr_jobs where id = r.job_id for update;
  if r.kind = 'hire' then
    d := (r.payload->>'start')::date;
    perform hr_need_open(j.branch_id, d);
    if exists (select 1 from hr_people where id = j.person_id and blocked_reason is not null) then raise exception 'هذا الشخص موقوف عن التوظيف'; end if;
    update hr_jobs set status = 'active', start_date = d where id = j.id and status = 'pending';
    delete from hr_pay where job_id = j.id;
    insert into hr_pay values (j.id, d, r.payload->>'kind', (r.payload->>'amount')::numeric);
    update hr_people set title_id = j.title_id, hidden = false where id = j.person_id;
  elsif r.kind = 'terminate' then
    d := (r.payload->>'date')::date;
    perform hr_need_open(j.branch_id, d);
    if d < j.start_date then raise exception 'تاريخ الإبطال قبل تاريخ المباشرة'; end if;
    if d > hr_today() then raise exception 'تاريخ الإبطال لا يكون في المستقبل'; end if;
    update hr_jobs set status = 'ended', end_date = d, end_reason = r.payload->>'reason', end_comment = nullif(left(btrim(coalesce(r.payload->>'comment', '')), 1000), ''), rehire = nullif(r.payload->>'rehire', '') where id = j.id and status = 'active';
    if not found then raise exception 'الموظف ليس على رأس العمل'; end if;
    update hr_requests set status = 'cancelled', decided_at = now(), decided_note = 'أُبطل الموظف' where job_id = j.id and status = 'pending' and id <> r.id;
  elsif r.kind = 'pay' then
    d := (r.payload->>'from')::date;
    perform hr_need_open(j.branch_id, d);
    if d < j.start_date then raise exception 'التاريخ قبل تاريخ المباشرة'; end if;
    if j.status <> 'active' then raise exception 'الموظف ليس على رأس العمل'; end if;
    insert into hr_pay values (j.id, d, r.payload->>'kind', (r.payload->>'amount')::numeric)
      on conflict (job_id, from_date) do update set kind = excluded.kind, amount = excluded.amount;
  end if;
end $$;
create or replace function hr_person(pid uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p hr_people; h boolean := hr_is('admin','hr');
begin
  perform hr_need(hr_can_person(pid));
  select * into p from hr_people where id = pid;
  return jsonb_build_object('id', p.id, 'name', p.name, 'phone', p.phone, 'title_id', p.title_id, 'extra', p.extra, 'score', hr_score(p), 'phone_ok', p.phone_ok_at is not null,
    'cv', case when hr_has_cv(p) then p.cv_key end, 'cv_name', p.cv_name, 'ref_code', p.ref_code, 'refs', (select count(*) from hr_people where ref_by = p.id), 'created_at', p.created_at, 'former', hr_worked(p),
    'docs', (select coalesce(jsonb_object_agg(type_id, to_jsonb(d) - 'person_id'), '{}') from hr_docs d where person_id = p.id))
    || case when h then jsonb_build_object('token', p.token, 'wa_code', p.wa_code, 'blocked', p.blocked_reason, 'hidden', p.hidden, 'hr_note', p.hr_note, 'reviewed', p.reviewed_at is not null, 'source', p.source,
      'ref_name', (select name from hr_people where id = p.ref_by),
      'letters', (select coalesce(jsonb_agg(to_jsonb(l) - 'by' order by l.id desc), '[]') from hr_letters l where l.person_id = p.id)) else '{}' end
    || jsonb_build_object('reviews', (select coalesce(jsonb_agg(jsonb_build_object('week', r.week, 'scores', r.scores, 'note', r.note, 'star', r.star) order by r.week desc), '[]') from hr_reviews r join hr_jobs j on j.id = r.job_id
        where j.person_id = p.id and (h or (hr_branch_ok(j.branch_id) and j.status = 'active' and hr_is('manager')))))
    || jsonb_build_object('jobs', (select coalesce(jsonb_agg(jsonb_build_object('id', j.id, 'branch', b.name, 'branch_id', j.branch_id, 'title_id', j.title_id, 'status', j.status, 'start', j.start_date, 'end', j.end_date, 'reason', j.end_reason, 'comment', case when h then j.end_comment end, 'rehire', case when h then j.rehire end,
        'pay', (select coalesce(jsonb_agg(to_jsonb(y) - 'job_id' order by from_date desc), '[]') from hr_pay y where y.job_id = j.id)) order by j.start_date desc), '[]')
      from hr_jobs j join hr_branches b on b.id = j.branch_id where j.person_id = p.id and j.status <> 'rejected' and (h or (hr_branch_ok(j.branch_id) and j.status in ('pending','active')))));
end $$;
create or replace function hr_pool(title int default null, show text default 'open') returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  return (with d as (
      select p.*, count(*) over (partition by hr_norm(p.name)) > 1 dup_name,
        coalesce(extra->>'nid', '') <> '' and count(*) over (partition by extra->>'nid') > 1 dup_nid,
        device is not null and count(*) over (partition by device) > 2 dup_dev from hr_people p)
    select coalesce(jsonb_agg(x order by (x->>'phone_ok')::boolean desc, (x->>'score')::int desc, x->>'created_at' desc), '[]') from (
      select jsonb_build_object('id', d.id, 'name', d.name, 'phone', d.phone, 'title_id', d.title_id, 'extra', d.extra, 'phone_ok', d.phone_ok_at is not null, 'wa_code', d.wa_code,
        'reviewed', d.reviewed_at is not null, 'blocked', d.blocked_reason, 'dup_name', dup_name, 'dup_nid', dup_nid, 'dup_dev', dup_dev, 'created_at', d.created_at, 'source', d.source, 'former', hr_worked(q), 'stars', (select count(*) from hr_reviews r join hr_jobs j on j.id = r.job_id where j.person_id = d.id and r.star),
        'cv', hr_has_cv(q), 'score', hr_score(q), 'refs', (select count(*) from hr_people z where z.ref_by = d.id and z.phone_ok_at is not null),
        'last', (select jsonb_build_object('branch', b.name, 'end', j.end_date, 'reason', j.end_reason, 'comment', j.end_comment, 'rehire', j.rehire, 'title_id', j.title_id) from hr_jobs j join hr_branches b on b.id = j.branch_id where j.person_id = d.id and j.status = 'ended' order by j.end_date desc limit 1)) x
      from d join hr_people q on q.id = d.id
      where (hr_live_job(d.id)).id is null and (title is null or d.title_id = title)
        and case show when 'blocked' then d.blocked_reason is not null when 'hidden' then d.hidden else d.blocked_reason is null and not d.hidden end
      order by d.created_at desc limit 2000) s);
end $$;
create or replace function hr_boot() returns jsonb language plpgsql stable security definer set search_path = public as $$
declare r text := hr_role();
begin
  if r is null then return jsonb_build_object('role', null); end if;
  return jsonb_build_object('role', r, 'name', hr_user_name(auth.uid()), 'today', hr_today(),
    'branch_id', case when r in ('manager','accountant') then (select branch_id from hr_members where user_id = auth.uid()) end,
    'branches', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name) order by name), '[]') from hr_branches where active and hr_branch_ok(id)),
    'titles', (select coalesce(jsonb_agg(to_jsonb(t) order by sort, id), '[]') from hr_titles t),
    'fields', (select coalesce(jsonb_agg(to_jsonb(t) order by sort, id), '[]') from hr_fields t),
    'rules', (select coalesce(jsonb_agg(to_jsonb(t) order by sort, id), '[]') from hr_rules t),
    'docs', (select coalesce(jsonb_agg(to_jsonb(t) order by sort, id), '[]') from hr_doc_types t),
    'templates', case when r in ('admin','hr') then (select coalesce(jsonb_agg(to_jsonb(t) order by sort, id), '[]') from hr_templates t) end,
    'settings', (select to_jsonb(t) - 'setup_code' from hr_settings t),
    'all_branches', case when r in ('admin','hr') then (select coalesce(jsonb_agg(to_jsonb(t) order by name), '[]') from hr_branches t) end,
    'members', case when r = 'admin' then (select coalesce(jsonb_agg(to_jsonb(t) order by created_at), '[]') from hr_members t) end);
end $$;
create or replace function hr_home() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_role() is not null);
  return jsonb_build_object(
    'pending', (select count(*) from hr_requests where status = 'pending' and hr_branch_ok(branch_id)),
    'pool', case when hr_is('admin','hr') then (select count(*) from hr_people p where not hidden and blocked_reason is null and (hr_live_job(p.id)).id is null) end,
    'pool_new', case when hr_is('admin','hr') then (select count(*) from hr_people p where not hidden and source = 'form' and reviewed_at is null and (hr_live_job(p.id)).id is null) end,
    'stars', (select coalesce(jsonb_agg(x), '[]') from (select distinct on (r.branch_id) p.name, b.name branch, r.week, r.scores from hr_reviews r join hr_jobs j on j.id = r.job_id join hr_people p on p.id = j.person_id join hr_branches b on b.id = r.branch_id
      where r.star and r.week >= hr_week(hr_today()) - 7 and hr_branch_ok(r.branch_id) order by r.branch_id, r.week desc) x),
    'bonuses', case when hr_is('accountant','finance','admin') then (select count(*) from hr_reviews where bonus = 'pending' and hr_branch_ok(branch_id)) end,
    'grievances', case when hr_is('admin','hr') then (select count(*) from hr_grievances where replied_at is null) end,
    'docs', case when hr_is('admin','hr','manager') then (select coalesce(jsonb_agg(jsonb_build_object('person_id', p.id, 'name', p.name, 'branch', b.name, 'doc', t.name, 'end', d.end_date, 'left', d.end_date - hr_today()) order by d.end_date), '[]')
      from hr_docs d join hr_doc_types t on t.id = d.type_id and t.active join hr_people p on p.id = d.person_id join hr_jobs j on j.person_id = p.id and j.status = 'active' join hr_branches b on b.id = j.branch_id
      where d.end_date <= hr_today() + t.warn_days and hr_branch_ok(j.branch_id)) end,
    'branches', (select coalesce(jsonb_agg(x order by x->>'name'), '[]') from (
      select jsonb_build_object('id', b.id, 'name', b.name, 'staff', count(j.id), 'present', count(*) filter (where a.status = 'present'), 'late', count(*) filter (where a.status = 'late'),
        'absent', count(*) filter (where a.status in ('absent','awol')), 'away', count(*) filter (where a.status in ('leave','off')), 'missing', count(j.id) filter (where a.status is null)) x
      from hr_branches b left join hr_jobs j on j.branch_id = b.id and j.status = 'active' and j.start_date <= hr_today() left join hr_attendance a on a.job_id = j.id and a.day = hr_today()
      where b.active and hr_branch_ok(b.id) group by b.id) s));
end $$;
create or replace function hr_config(what text, r jsonb) returns void language plpgsql security definer set search_path = public as $$
declare i int := (r->>'id')::int;
begin
  perform hr_need(hr_is('admin','hr'));
  if what in ('title','rule','field','branch','doc','template') and btrim(coalesce(r->>'name', r->>'label', '')) = '' then raise exception 'اكتب الاسم'; end if;
  if what = 'title' then
    if i is null then insert into hr_titles(name) values (btrim(r->>'name'));
    else update hr_titles set name = btrim(r->>'name'), active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'branch' then
    if r->>'branch_id' is null then insert into hr_branches(name) values (btrim(r->>'name'));
    else update hr_branches set name = btrim(r->>'name'), active = (r->>'active')::boolean where id = (r->>'branch_id')::uuid; end if;
  elsif what = 'doc' then
    if i is null then insert into hr_doc_types(name, dur, unit, warn_days) values (btrim(r->>'name'), (r->>'dur')::int, r->>'unit', (r->>'warn_days')::int);
    else update hr_doc_types set name = btrim(r->>'name'), dur = (r->>'dur')::int, unit = r->>'unit', warn_days = (r->>'warn_days')::int, active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'template' then
    if btrim(coalesce(r->>'body', '')) = '' then raise exception 'اكتب نص النموذج'; end if;
    if i is null then insert into hr_templates(name, body) values (btrim(r->>'name'), left(r->>'body', 5000));
    else update hr_templates set name = btrim(r->>'name'), body = left(r->>'body', 5000), active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'rule' then
    if i is null then insert into hr_rules(name, kind, value) values (btrim(r->>'name'), r->>'kind', (r->>'value')::numeric);
    else update hr_rules set name = btrim(r->>'name'), kind = r->>'kind', value = (r->>'value')::numeric, active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'field' then
    if r->>'type' = 'select' and jsonb_array_length(coalesce(r->'options', '[]')) = 0 then raise exception 'اكتب خيارات القائمة'; end if;
    if i is null then insert into hr_fields(key, label, type, options, on_card, on_form, required) values ('f_' || substr(md5(gen_random_uuid()::text), 1, 8), btrim(r->>'label'), r->>'type',
        array(select jsonb_array_elements_text(coalesce(r->'options', '[]'))), (r->>'on_card')::boolean, (r->>'on_form')::boolean, (r->>'required')::boolean);
    else update hr_fields set label = btrim(r->>'label'), type = r->>'type', options = array(select jsonb_array_elements_text(coalesce(r->'options', '[]'))),
        on_card = (r->>'on_card')::boolean, on_form = (r->>'on_form')::boolean, required = (r->>'required')::boolean, active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'settings' then
    update hr_settings set whatsapp = case when coalesce(r->>'whatsapp', '') = '' then '' else hr_phone(r->>'whatsapp') end, edit_days = (r->>'edit_days')::int, intro = left(coalesce(r->>'intro', ''), 400);
  else raise exception 'عملية غير معروفة'; end if;
  perform hr_add_log('config:' || what, r);
exception when unique_violation then raise exception 'الاسم موجود مسبقاً';
end $$;
create or replace function hr_form(tok text default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p hr_people;
begin
  if length(coalesce(tok, '')) = 32 then select * into p from hr_people where token = tok and not hidden; end if;
  return jsonb_build_object('titles', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name) order by sort, id), '[]') from hr_titles where active),
    'fields', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'label', label, 'type', type, 'options', options, 'required', required) order by sort, id), '[]') from hr_fields where active and on_form),
    'whatsapp', (select whatsapp from hr_settings), 'intro', (select intro from hr_settings),
    'me', case when p.id is not null then jsonb_build_object('name', p.name, 'phone_end', right(p.phone, 3), 'title_id', p.title_id, 'cv_name', case when hr_has_cv(p) then p.cv_name end,
      'extra', hr_clean_extra(p.extra, true), 'ref_code', p.ref_code, 'wa_code', p.wa_code, 'phone_ok', p.phone_ok_at is not null, 'score', hr_score(p), 'employed', (hr_live_job(p.id)).id is not null,
      'worked', exists (select 1 from hr_jobs where person_id = p.id and status in ('active','ended')),
      'stars', (select coalesce(jsonb_agg(r.week order by r.week desc), '[]') from hr_reviews r join hr_jobs j on j.id = r.job_id where j.person_id = p.id and r.star),
      'grievances', (select coalesce(jsonb_agg(jsonb_build_object('body', body, 'at', at, 'reply', reply) order by id desc), '[]') from hr_grievances where person_id = p.id)) end);
end $$;

-- الدوال الجديدة: للمسجلين فقط، والداخلية مقفلة
do $$ declare f record; begin
  for f in select oid::regprocedure sig, proname from pg_proc where pronamespace = 'public'::regnamespace and proname in ('hr_week','hr_kpi','hr_save_kpi','hr_bonus_list','hr_bonus_decide','hr_ar_count','hr_duration','hr_issue_letter') loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname in ('hr_kpi','hr_save_kpi','hr_bonus_list','hr_bonus_decide','hr_issue_letter') then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop; end $$;

insert into hr_templates(name, body, sort) values
('رسالة خبرة', E'إلى من يهمه الأمر\n\nتشهد إدارة الموارد البشرية بمطاعم كودو أن السيد/ة: {الاسم}، الجنسية: {الجنسية}، رقم الوثيقة: {رقم_الوثيقة}، عمل لدينا بوظيفة {الوظيفة} في {الفرع}، من تاريخ {تاريخ_المباشرة} إلى {تاريخ_الانتهاء}، أي لمدة {المدة}.\n\nأُعطيت هذه الرسالة بناءً على طلب صاحب الشأن، دون أدنى مسؤولية على الشركة تجاه حقوق الغير.', 1),
('رسالة تزكية', E'إلى من يهمه الأمر\n\nعمل السيد/ة {الاسم} معنا في {الفرع} بوظيفة {الوظيفة} لمدة {المدة}، وكان خلال عمله مثالاً للالتزام وحسن التعامل مع الزملاء والزبائن.\n\nوعليه نزكّيه للعمل لديكم، ونتمنى له التوفيق.', 2);
