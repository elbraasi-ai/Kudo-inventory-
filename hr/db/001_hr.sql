-- منظومة الموارد البشرية لكودو (HR)
-- كل الجداول تبدأ بـ hr_ ومقفلة بالكامل (RLS بدون سياسات)؛ الدخول إليها فقط عبر الدوال أدناه التي تفحص الصلاحية.
-- قاعدة بيانات مستقلة لـ HR: لا تعتمد على منظومة الجرد في الحسابات ولا الفروع.

-- ===== الجداول =====
create table hr_branches (id uuid primary key default gen_random_uuid(), name text not null unique, active boolean not null default true, created_at timestamptz not null default now());
create table hr_members (          -- حسابات الدخول وأدوارها
  user_id uuid primary key references auth.users(id) on delete cascade, full_name text not null, phone text not null unique,
  role text not null check (role in ('admin','hr','manager','accountant','finance')), branch_id uuid references hr_branches,
  active boolean not null default true, created_at timestamptz not null default now(),
  check ((role in ('manager','accountant')) = (branch_id is not null)));
create table hr_titles (id serial primary key, name text not null unique, active boolean not null default true, sort int not null default 100);
create table hr_fields (           -- حقول البطاقة ونموذج الباحثين: تضاف وتلغى من الإعدادات
  id serial primary key, key text not null unique, label text not null,
  type text not null default 'text' check (type in ('text','number','date','select')),
  options text[] not null default '{}', on_card boolean not null default true, on_form boolean not null default false,
  required boolean not null default false, active boolean not null default true, sort int not null default 100);
create table hr_rules (            -- قيم الخصومات يضعها HR فقط
  id serial primary key, name text not null, kind text not null check (kind in ('amount','days')),
  value numeric not null default 0 check (value >= 0), active boolean not null default true, sort int not null default 100,
  auto text unique check (auto in ('awol')));  -- awol: يُطبق وحده عند تسجيل «غياب بدون إذن»
create table hr_doc_types (id serial primary key, name text not null unique, dur int not null default 12 check (dur > 0), unit text not null default 'month' check (unit in ('month','day')),
  warn_days int not null default 30 check (warn_days between 0 and 365), active boolean not null default true, sort int not null default 100);
create table hr_settings (
  id int primary key default 1 check (id = 1), whatsapp text not null default '', edit_days int not null default 2 check (edit_days between 0 and 31),
  intro text not null default '',
  setup_code text default substr(replace(gen_random_uuid()::text, '-', ''), 1, 10)); -- رمز إنشاء حساب المدير الأول، يُمسح بعد استعماله
create table hr_people (           -- الشخص الواحد = سجل واحد، موظفاً كان أو باحثاً عن عمل
  id uuid primary key default gen_random_uuid(), name text not null, phone text not null unique check (phone ~ '^[1-9][0-9]{6,14}$'),
  title_id int references hr_titles, extra jsonb not null default '{}', cv_key uuid, cv_name text,
  ref_code text not null unique default substr(md5(gen_random_uuid()::text), 1, 8), ref_by uuid references hr_people,
  token text not null unique default replace(gen_random_uuid()::text, '-', ''),
  wa_code text not null default lpad((floor(random() * 1000000))::int::text, 6, '0'),
  phone_ok_at timestamptz, phone_ok_by uuid, reviewed_at timestamptz, blocked_reason text, hidden boolean not null default false,
  former boolean not null default false, -- سبق له العمل في كودو قبل هذه المنظومة
  hr_note text not null default '', source text not null check (source in ('form','branch','hr')), device text,
  created_at timestamptz not null default now(), updated_at timestamptz not null default now());
create table hr_docs (             -- تاريخ البداية + المدة = تاريخ الانتهاء
  person_id uuid not null references hr_people, type_id int not null references hr_doc_types, start_date date not null, dur int not null check (dur between 1 and 3650), unit text not null check (unit in ('month','day')),
  end_date date not null, primary key (person_id, type_id));
create table hr_grievances (       -- تظلمات الموظفين: يراها HR والمدير العام فقط
  id bigserial primary key, person_id uuid not null references hr_people, branch_id uuid references hr_branches, body text not null, at timestamptz not null default now(),
  reply text, replied_at timestamptz, replied_by uuid);
create table hr_jobs (
  id uuid primary key default gen_random_uuid(), person_id uuid not null references hr_people, branch_id uuid not null references hr_branches,
  title_id int not null references hr_titles, status text not null default 'pending' check (status in ('pending','active','ended','rejected')),
  start_date date not null, end_date date, end_reason text, created_by uuid, created_at timestamptz not null default now(),
  check (end_date is null or end_date >= start_date));
create unique index hr_jobs_one_live on hr_jobs(person_id) where status in ('pending','active');
create index on hr_jobs(branch_id);
create table hr_pay (job_id uuid not null references hr_jobs on delete cascade, from_date date not null,
  kind text not null check (kind in ('monthly','daily')), amount numeric not null check (amount > 0), primary key (job_id, from_date));
create table hr_attendance (job_id uuid not null references hr_jobs, day date not null, branch_id uuid not null references hr_branches,
  status text not null check (status in ('present','late','absent','awol','leave','off')), half boolean not null default false, t_in time, t_out time, note text not null default '',
  by uuid, at timestamptz not null default now(), primary key (job_id, day));
create index on hr_attendance(branch_id, day);
create table hr_entries (id bigserial primary key, job_id uuid not null references hr_jobs, branch_id uuid not null references hr_branches, day date not null,
  kind text not null check (kind in ('deduction','bonus','advance')), rule_id int references hr_rules, auto boolean not null default false, amount numeric not null check (amount > 0),
  note text not null default '', carry_ym text, by uuid, at timestamptz not null default now(), void_at timestamptz, void_by uuid);
create index on hr_entries(job_id, day);
create table hr_requests (id bigserial primary key, kind text not null check (kind in ('hire','terminate','pay','staff')),
  branch_id uuid not null references hr_branches, job_id uuid references hr_jobs, title_id int references hr_titles, payload jsonb not null default '{}',
  note text not null default '', status text not null default 'pending' check (status in ('pending','approved','rejected','cancelled')),
  by uuid, at timestamptz not null default now(), decided_by uuid, decided_at timestamptz, decided_note text);
create unique index hr_requests_one_pending on hr_requests(job_id, kind) where status = 'pending' and job_id is not null;
create table hr_candidates (request_id bigint not null references hr_requests, person_id uuid not null references hr_people,
  status text not null default 'proposed' check (status in ('proposed','accepted','rejected','hired')), note text not null default '',
  at timestamptz not null default now(), primary key (request_id, person_id));
create table hr_months (branch_id uuid not null references hr_branches, ym text not null, closed_at timestamptz not null default now(), closed_by uuid, primary key (branch_id, ym));
create table hr_slips (            -- كشف المرتبات المعتمد: منه تقرأ المنظومة المالية لاحقاً
  id bigserial primary key, branch_id uuid not null, ym text not null, job_id uuid not null references hr_jobs, data jsonb not null, net numeric not null,
  paid_at timestamptz, paid_by uuid, unique (ym, job_id), foreign key (branch_id, ym) references hr_months on delete cascade);
create table hr_log (id bigserial primary key, at timestamptz not null default now(), user_id uuid default auth.uid(), action text not null, details jsonb);
create table hr_hits (at timestamptz not null default now(), ip text);
create index on hr_hits(at);

do $$ declare t text; begin
  for t in select tablename from pg_tables where schemaname = 'public' and tablename like 'hr\_%' loop
    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon, authenticated', t);
  end loop; end $$;

-- ===== الصلاحيات =====
-- admin: المدير · hr: مدير HR · manager: مدير الفرع · accountant: محاسب الفرع · finance: محاسب عام لكل الفروع
create function hr_role() returns text language sql stable security definer set search_path = public as $$
  select role from hr_members where user_id = auth.uid() and active $$;
create function hr_is(variadic roles text[]) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(hr_role() = any(roles), false) $$;
create function hr_branch_ok(b uuid) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce(hr_role() in ('admin','hr','finance') or (hr_role() in ('manager','accountant') and b = (select branch_id from hr_members where user_id = auth.uid() and active)), false) $$;
create function hr_need(ok boolean) returns void language plpgsql as $$
  begin if ok is not true then raise exception 'لا تملك صلاحية لهذه العملية' using errcode = '42501'; end if; end $$;
create function hr_norm(t text) returns text language sql immutable as $$
  select lower(regexp_replace(translate(regexp_replace(coalesce(t, ''), '[ً-ْـ]', '', 'g'), 'أإآٱةى', 'ااااهي'), '[^[:alnum:]]', '', 'g')) $$;
create function hr_today() returns date language sql stable as $$ select (now() at time zone 'Africa/Tripoli')::date $$;
create function hr_add_log(a text, d jsonb) returns void language sql security definer set search_path = public as $$
  insert into hr_log(action, details) values (a, d) $$;
create function hr_user_name(u uuid) returns text language sql stable security definer set search_path = public as $$
  select coalesce((select full_name from hr_members where user_id = u), '') $$;
create function hr_need_open(b uuid, d date) returns void language plpgsql stable security definer set search_path = public as $$
begin
  if exists (select 1 from hr_months where branch_id = b and ym = to_char(d, 'YYYY-MM')) then
    raise exception 'مرتبات شهر % معتمدة ومقفلة لهذا الفرع', to_char(d, 'YYYY-MM'); end if;
end $$;
-- مدير الفرع يعدّل فقط ضمن عدد الأيام التي حددها HR
create function hr_need_window(d date) returns void language plpgsql stable security definer set search_path = public as $$
begin
  if d > hr_today() then raise exception 'لا يمكن التسجيل ليوم قادم'; end if;
  if hr_is('manager') and d < hr_today() - (select edit_days from hr_settings) then raise exception 'انتهت مدة التعديل لهذا اليوم، راجع HR'; end if;
end $$;

-- ===== حسابات مساعدة =====
create function hr_day_value(j uuid, d date) returns numeric language sql stable security definer set search_path = public as $$
  select case kind when 'daily' then amount else amount / extract(day from (date_trunc('month', d) + interval '1 month - 1 day')) end
  from hr_pay where job_id = j and from_date <= d order by from_date desc limit 1 $$;
create function hr_has_cv(p hr_people) returns boolean language sql stable security definer set search_path = public as $$
  select p.cv_key is not null and exists (select 1 from storage.objects where bucket_id = 'hr-cv' and name = p.cv_key::text) $$;
-- اكتمال الملف: الأساسيات 3 + كل حقل ظاهر في النموذج 1 + السيرة الذاتية 2
create function hr_score(p hr_people) returns int language sql stable security definer set search_path = public as $$
  select round(100.0 * (3 + count(*) filter (where coalesce(p.extra->>f.key, '') <> '') + case when hr_has_cv(p) then 2 else 0 end) / (5 + count(*)))::int
  from hr_fields f where f.active and f.on_form $$;
create function hr_worked(p hr_people) returns boolean language sql stable security definer set search_path = public as $$
  select p.former or exists (select 1 from hr_jobs where person_id = p.id and status = 'ended') $$;
create function hr_clean_extra(x jsonb, form boolean) returns jsonb language sql stable security definer set search_path = public as $$
  select coalesce(jsonb_object_agg(f.key, left(btrim(x->>f.key), 500)), '{}') from hr_fields f
  where f.active and (case when form then f.on_form else f.on_card or f.on_form end) and x ? f.key $$;
create function hr_live_job(p uuid) returns hr_jobs language sql stable security definer set search_path = public as $$
  select * from hr_jobs where person_id = p and status in ('pending','active') limit 1 $$;
create function hr_phone(t text) returns text language plpgsql immutable as $$
declare d text := regexp_replace(coalesce(t, ''), '\D', '', 'g');
begin
  if d !~ '^[1-9][0-9]{6,14}$' or (d like '218%' and d !~ '^2189[0-9]{8}$') then raise exception 'رقم الهاتف غير صحيح، تأكد من مفتاح الدولة والرقم'; end if;
  return d; end $$;
create function hr_name(t text) returns text language plpgsql immutable as $$
declare n text := regexp_replace(btrim(coalesce(t, '')), '\s+', ' ', 'g');
begin
  if n !~ '^[^0-9<>]{2,} [^0-9<>]{2,}$' or length(n) > 80 or n ~ '(.)\1\1\1' then raise exception 'اكتب الاسم الكامل كما في الوثيقة الرسمية'; end if;
  return n; end $$;

-- ===== الشاشة الأساسية =====
create function hr_boot() returns jsonb language plpgsql stable security definer set search_path = public as $$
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
    'settings', (select to_jsonb(t) - 'setup_code' from hr_settings t),
    'all_branches', case when r in ('admin','hr') then (select coalesce(jsonb_agg(to_jsonb(t) order by name), '[]') from hr_branches t) end,
    'members', case when r = 'admin' then (select coalesce(jsonb_agg(to_jsonb(t) order by created_at), '[]') from hr_members t) end);
end $$;

create function hr_home() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_role() is not null);
  return jsonb_build_object(
    'pending', (select count(*) from hr_requests where status = 'pending' and hr_branch_ok(branch_id)),
    'pool', case when hr_is('admin','hr') then (select count(*) from hr_people p where not hidden and blocked_reason is null and (hr_live_job(p.id)).id is null) end,
    'pool_new', case when hr_is('admin','hr') then (select count(*) from hr_people p where not hidden and source = 'form' and reviewed_at is null and (hr_live_job(p.id)).id is null) end,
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

-- ===== العاملون =====
create function hr_roster(b uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_role() is not null and (b is null or hr_branch_ok(b)));
  return (select coalesce(jsonb_agg(jsonb_build_object('job_id', j.id, 'person_id', p.id, 'name', p.name, 'phone', p.phone, 'title_id', j.title_id, 'branch_id', j.branch_id,
      'status', j.status, 'start', j.start_date, 'pay', coalesce((select jsonb_build_object('kind', kind, 'amount', amount) from hr_pay where job_id = j.id order by (from_date <= hr_today()) desc, case when from_date <= hr_today() then from_date end desc, from_date limit 1),
        (select jsonb_build_object('kind', payload->>'kind', 'amount', payload->'amount') from hr_requests where job_id = j.id and kind = 'hire' and status = 'pending')),
      'ending', exists (select 1 from hr_requests where job_id = j.id and kind = 'terminate' and status = 'pending'),
      'paying', exists (select 1 from hr_requests where job_id = j.id and kind = 'pay' and status = 'pending')) order by p.name), '[]')
    from hr_jobs j join hr_people p on p.id = j.person_id where j.status in ('pending','active') and (b is null or j.branch_id = b) and hr_branch_ok(j.branch_id));
end $$;

create function hr_can_person(pid uuid) returns boolean language sql stable security definer set search_path = public as $$
  select hr_is('admin','hr') or exists (select 1 from hr_jobs where person_id = pid and status in ('pending','active') and hr_branch_ok(branch_id))
    or (hr_is('manager') and exists (select 1 from hr_candidates c join hr_requests r on r.id = c.request_id where c.person_id = pid and c.status in ('proposed','accepted') and r.status = 'pending' and hr_branch_ok(r.branch_id))) $$;

create function hr_person(pid uuid) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p hr_people; h boolean := hr_is('admin','hr');
begin
  perform hr_need(hr_can_person(pid));
  select * into p from hr_people where id = pid;
  return jsonb_build_object('id', p.id, 'name', p.name, 'phone', p.phone, 'title_id', p.title_id, 'extra', p.extra, 'score', hr_score(p), 'phone_ok', p.phone_ok_at is not null,
    'cv', case when hr_has_cv(p) then p.cv_key end, 'cv_name', p.cv_name, 'ref_code', p.ref_code, 'refs', (select count(*) from hr_people where ref_by = p.id), 'created_at', p.created_at, 'former', hr_worked(p),
    'docs', (select coalesce(jsonb_object_agg(type_id, to_jsonb(d) - 'person_id'), '{}') from hr_docs d where person_id = p.id))
    || case when h then jsonb_build_object('token', p.token, 'wa_code', p.wa_code, 'blocked', p.blocked_reason, 'hidden', p.hidden, 'hr_note', p.hr_note, 'reviewed', p.reviewed_at is not null, 'source', p.source,
      'ref_name', (select name from hr_people where id = p.ref_by)) else '{}' end
    || jsonb_build_object('jobs', (select coalesce(jsonb_agg(jsonb_build_object('id', j.id, 'branch', b.name, 'branch_id', j.branch_id, 'title_id', j.title_id, 'status', j.status, 'start', j.start_date, 'end', j.end_date, 'reason', j.end_reason,
        'pay', (select coalesce(jsonb_agg(to_jsonb(y) - 'job_id' order by from_date desc), '[]') from hr_pay y where y.job_id = j.id)) order by j.start_date desc), '[]')
      from hr_jobs j join hr_branches b on b.id = j.branch_id where j.person_id = p.id and j.status <> 'rejected' and (h or (hr_branch_ok(j.branch_id) and j.status in ('pending','active')))));
end $$;

create function hr_save_person(pid uuid, p jsonb) returns void language plpgsql security definer set search_path = public as $$
declare o hr_people; j hr_jobs; h boolean := hr_is('admin','hr'); d jsonb;
begin
  j := hr_live_job(pid);
  perform hr_need(h or (j.id is not null and hr_role() is not null and hr_branch_ok(j.branch_id)));
  select * into o from hr_people where id = pid for update;
  update hr_people set extra = extra || hr_clean_extra(p->'extra', false), updated_at = now() where id = pid;
  for d in select * from jsonb_array_elements(coalesce(p->'docs', '[]')) loop
    if coalesce(d->>'start', '') = '' then delete from hr_docs where person_id = pid and type_id = (d->>'type_id')::int;
    else
      if coalesce((d->>'dur')::int, 0) not between 1 and 3650 then raise exception 'اكتب مدة الوثيقة'; end if;
      insert into hr_docs values (pid, (d->>'type_id')::int, (d->>'start')::date, (d->>'dur')::int, d->>'unit',
        ((d->>'start')::date + case d->>'unit' when 'day' then make_interval(days => (d->>'dur')::int) else make_interval(months => (d->>'dur')::int) end)::date)
      on conflict (person_id, type_id) do update set start_date = excluded.start_date, dur = excluded.dur, unit = excluded.unit, end_date = excluded.end_date;
    end if;
  end loop;
  if h then
    if exists (select 1 from hr_people where phone = hr_phone(p->>'phone') and id <> pid) then raise exception 'رقم الهاتف مسجل لشخص آخر'; end if;
    update hr_people set name = hr_name(p->>'name'), phone = hr_phone(p->>'phone'), title_id = (p->>'title_id')::int, hr_note = coalesce(p->>'hr_note', ''),
      phone_ok_at = case when hr_phone(p->>'phone') = o.phone then phone_ok_at end where id = pid;
    if j.id is not null and p->>'title_id' is not null then update hr_jobs set title_id = (p->>'title_id')::int where id = j.id; end if;
  end if;
  perform hr_add_log('save_person', jsonb_build_object('person', pid, 'old', to_jsonb(o) - 'token', 'new', p));
end $$;

create function hr_flag(pid uuid, act text, val text default null) returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  if act = 'phone_ok' then update hr_people set phone_ok_at = now(), phone_ok_by = auth.uid() where id = pid;
  elsif act = 'phone_no' then update hr_people set phone_ok_at = null where id = pid;
  elsif act = 'reviewed' then update hr_people set reviewed_at = now() where id = pid;
  elsif act = 'block' then
    if btrim(coalesce(val, '')) = '' then raise exception 'اكتب السبب'; end if;
    update hr_people set blocked_reason = btrim(val) where id = pid;
  elsif act = 'unblock' then update hr_people set blocked_reason = null where id = pid;
  elsif act = 'hide' then update hr_people set hidden = true where id = pid;
  elsif act = 'unhide' then update hr_people set hidden = false where id = pid;
  elsif act = 'former' then update hr_people set former = true where id = pid;
  elsif act = 'not_former' then update hr_people set former = false where id = pid;
  elsif act = 'new_link' then update hr_people set token = replace(gen_random_uuid()::text, '-', '') where id = pid;
  else raise exception 'عملية غير معروفة'; end if;
  perform hr_add_log('flag:' || act, jsonb_build_object('person', pid, 'val', val));
end $$;

-- ===== الباحثون عن عمل =====
create function hr_pool(title int default null, show text default 'open') returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  return (with d as (
      select p.*, count(*) over (partition by hr_norm(p.name)) > 1 dup_name,
        coalesce(extra->>'nid', '') <> '' and count(*) over (partition by extra->>'nid') > 1 dup_nid,
        device is not null and count(*) over (partition by device) > 2 dup_dev from hr_people p)
    select coalesce(jsonb_agg(x order by (x->>'phone_ok')::boolean desc, (x->>'score')::int desc, x->>'created_at' desc), '[]') from (
      select jsonb_build_object('id', d.id, 'name', d.name, 'phone', d.phone, 'title_id', d.title_id, 'extra', d.extra, 'phone_ok', d.phone_ok_at is not null, 'wa_code', d.wa_code,
        'reviewed', d.reviewed_at is not null, 'blocked', d.blocked_reason, 'dup_name', dup_name, 'dup_nid', dup_nid, 'dup_dev', dup_dev, 'created_at', d.created_at, 'source', d.source, 'former', hr_worked(q),
        'cv', hr_has_cv(q), 'score', hr_score(q), 'refs', (select count(*) from hr_people z where z.ref_by = d.id and z.phone_ok_at is not null),
        'last', (select jsonb_build_object('branch', b.name, 'end', j.end_date, 'reason', j.end_reason, 'title_id', j.title_id) from hr_jobs j join hr_branches b on b.id = j.branch_id where j.person_id = d.id and j.status = 'ended' order by j.end_date desc limit 1)) x
      from d join hr_people q on q.id = d.id
      where (hr_live_job(d.id)).id is null and (title is null or d.title_id = title)
        and case show when 'blocked' then d.blocked_reason is not null when 'hidden' then d.hidden else d.blocked_reason is null and not d.hidden end
      order by d.created_at desc limit 2000) s);
end $$;
create function hr_refs() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  return (select coalesce(jsonb_agg(x), '[]') from (select r.name, r.phone, count(*) total, count(*) filter (where p.phone_ok_at is not null) ok,
      count(*) filter (where exists (select 1 from hr_jobs where person_id = p.id and status in ('active','ended'))) hired
    from hr_people p join hr_people r on r.id = p.ref_by group by r.id order by 4 desc, 3 desc limit 50) x);
end $$;

-- ===== الطلبات والاعتماد =====
create function hr_run_request(rid bigint) returns void language plpgsql security definer set search_path = public as $$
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
    update hr_jobs set status = 'ended', end_date = d, end_reason = r.payload->>'reason' where id = j.id and status = 'active';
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

create function hr_request(k text, p jsonb) returns bigint language plpgsql security definer set search_path = public as $$
declare rid bigint; b uuid; j hr_jobs; pr hr_people; ph text; direct boolean := hr_is('admin','hr'); pay jsonb := p;
begin
  if k in ('terminate','pay') then
    select * into j from hr_jobs where id = (p->>'job_id')::uuid;
    if j.status is distinct from 'active' then raise exception 'الموظف ليس على رأس العمل'; end if;
    b := j.branch_id;
  else b := (p->>'branch_id')::uuid; end if;
  perform hr_need(hr_branch_ok(b) and case k when 'terminate' then hr_is('manager','hr','admin') when 'staff' then hr_is('manager','hr','admin')
    when 'hire' then hr_role() is not null when 'pay' then hr_role() is not null else false end);
  if k in ('hire','pay') and (coalesce(p->>'kind', '') not in ('monthly','daily') or coalesce((p->>'amount')::numeric, 0) <= 0) then raise exception 'حدد نوع المرتب وقيمته'; end if;
  if k = 'terminate' and btrim(coalesce(p->>'reason', '')) = '' then raise exception 'اكتب سبب الإبطال'; end if;
  if k = 'staff' and coalesce((p->>'count')::int, 0) not between 1 and 50 then raise exception 'حدد العدد المطلوب'; end if;
  if k in ('hire','staff') and not exists (select 1 from hr_titles where id = (p->>'title_id')::int and active) then raise exception 'اختر الوظيفة'; end if;
  if k = 'hire' then
    if direct and p->>'person_id' is not null then select * into pr from hr_people where id = (p->>'person_id')::uuid;
    else ph := hr_phone(p->>'phone'); select * into pr from hr_people where phone = ph; end if;
    if pr.id is null then
      insert into hr_people(name, phone, title_id, extra, source) values (hr_name(p->>'name'), ph, (p->>'title_id')::int, hr_clean_extra(p->'extra', false), case when direct then 'hr' else 'branch' end) returning * into pr;
    elsif pr.blocked_reason is not null then raise exception 'لا يمكن تعيين هذا الشخص، راجع HR';
    elsif (hr_live_job(pr.id)).id is not null then raise exception 'هذا الرقم مسجل لموظف يعمل حالياً أو تعيينه قيد الاعتماد';
    end if;
    insert into hr_jobs(person_id, branch_id, title_id, start_date, created_by) values (pr.id, b, (p->>'title_id')::int, (p->>'start')::date, auth.uid()) returning * into j;
    -- لو كان الرقم مسجلاً باسم مختلف يظهر الاسمان لـ HR عند الاعتماد
    pay := jsonb_build_object('start', p->>'start', 'kind', p->>'kind', 'amount', p->'amount', 'typed_name', btrim(coalesce(p->>'name', pr.name)), 'request_id', p->'request_id');
  end if;
  if k = 'pay' and exists (select 1 from hr_requests where job_id = j.id and kind = 'pay' and status = 'pending')
    or k = 'terminate' and exists (select 1 from hr_requests where job_id = j.id and kind = 'terminate' and status = 'pending') then raise exception 'يوجد طلب سابق قيد الاعتماد لهذا الموظف'; end if;
  insert into hr_requests(kind, branch_id, job_id, title_id, payload, note, by) values (k, b, j.id, coalesce((p->>'title_id')::int, j.title_id), pay - 'extra' - 'phone', left(coalesce(p->>'note', ''), 500), auth.uid()) returning id into rid;
  if direct and k <> 'staff' then
    perform hr_run_request(rid);
    update hr_requests set status = 'approved', decided_by = auth.uid(), decided_at = now() where id = rid;
    if k = 'hire' and p->>'request_id' is not null then
      update hr_candidates set status = 'hired' where request_id = (p->>'request_id')::bigint and person_id = pr.id;
      update hr_requests r set status = 'approved', decided_by = auth.uid(), decided_at = now() where id = (p->>'request_id')::bigint and kind = 'staff' and status = 'pending'
        and (select count(*) from hr_candidates where request_id = r.id and status = 'hired') >= (r.payload->>'count')::int;
    end if;
  end if;
  perform hr_add_log('request:' || k, jsonb_build_object('id', rid, 'payload', p));
  return rid;
end $$;

create function hr_decide(rid bigint, ok boolean, why text default '', p jsonb default '{}') returns void language plpgsql security definer set search_path = public as $$
declare r hr_requests;
begin
  perform hr_need(hr_is('admin','hr'));
  update hr_requests set status = case when ok then 'approved' else 'rejected' end, decided_by = auth.uid(), decided_at = now(), decided_note = coalesce(why, ''), payload = payload || coalesce(p, '{}')
    where id = rid and status = 'pending' returning * into r;
  if r.id is null then raise exception 'الطلب ليس قيد الانتظار'; end if;
  if ok then perform hr_run_request(rid); elsif r.kind = 'hire' then update hr_jobs set status = 'rejected' where id = r.job_id; end if;
  perform hr_add_log('decide', jsonb_build_object('id', rid, 'ok', ok, 'why', why, 'payload', p));
end $$;
create function hr_cancel(rid bigint) returns void language plpgsql security definer set search_path = public as $$
declare r hr_requests;
begin
  update hr_requests set status = 'cancelled', decided_by = auth.uid(), decided_at = now() where id = rid and status = 'pending' and (by = auth.uid() or hr_is('admin','hr')) and hr_branch_ok(branch_id) returning * into r;
  if r.id is null then raise exception 'لا يمكن إلغاء هذا الطلب'; end if;
  if r.kind = 'hire' then update hr_jobs set status = 'rejected' where id = r.job_id; end if;
  perform hr_add_log('cancel', jsonb_build_object('id', rid));
end $$;

create function hr_requests_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_role() is not null);
  return (select coalesce(jsonb_agg(x order by (x->>'status' = 'pending') desc, (x->>'id')::bigint desc), '[]') from (
    select jsonb_build_object('id', r.id, 'kind', r.kind, 'branch_id', r.branch_id, 'branch', b.name, 'title_id', r.title_id, 'payload', r.payload, 'note', r.note, 'status', r.status, 'by', hr_user_name(r.by), 'mine', r.by = auth.uid(), 'at', r.at,
      'decided_by', hr_user_name(r.decided_by), 'decided_note', r.decided_note, 'person_id', p.id, 'name', p.name, 'phone', p.phone,
      'pay', case when r.kind = 'pay' then (select jsonb_build_object('kind', kind, 'amount', amount) from hr_pay where job_id = r.job_id and from_date <= hr_today() order by from_date desc limit 1) end,
      'candidates', case when r.kind = 'staff' then (select coalesce(jsonb_agg(jsonb_build_object('person_id', c.person_id, 'name', q.name, 'phone', q.phone, 'title_id', q.title_id, 'status', c.status, 'note', c.note, 'score', hr_score(q), 'phone_ok', q.phone_ok_at is not null, 'extra', q.extra, 'cv', hr_has_cv(q)) order by c.at), '[]')
        from hr_candidates c join hr_people q on q.id = c.person_id where c.request_id = r.id) end) x
    from hr_requests r join hr_branches b on b.id = r.branch_id left join hr_jobs j on j.id = r.job_id left join hr_people p on p.id = j.person_id
    where hr_branch_ok(r.branch_id) and (r.kind <> 'staff' or hr_is('admin','hr','manager')) order by (r.status = 'pending') desc, r.id desc limit 300) s);
end $$;
create function hr_propose(rid bigint, pid uuid) returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  if not exists (select 1 from hr_requests where id = rid and kind = 'staff' and status = 'pending') then raise exception 'الطلب ليس مفتوحاً'; end if;
  if (hr_live_job(pid)).id is not null or exists (select 1 from hr_people where id = pid and blocked_reason is not null) then raise exception 'هذا الشخص غير متاح'; end if;
  insert into hr_candidates(request_id, person_id) values (rid, pid) on conflict do nothing;
  perform hr_add_log('propose', jsonb_build_object('request', rid, 'person', pid));
end $$;
create function hr_answer(rid bigint, pid uuid, ok boolean, why text default '') returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('manager','admin') and hr_branch_ok((select branch_id from hr_requests where id = rid)));
  update hr_candidates set status = case when ok then 'accepted' else 'rejected' end, note = left(coalesce(why, ''), 300) where request_id = rid and person_id = pid and status in ('proposed','accepted')
    and exists (select 1 from hr_requests where id = rid and status = 'pending');
  if not found then raise exception 'المرشح غير متاح'; end if;
  perform hr_add_log('answer', jsonb_build_object('request', rid, 'person', pid, 'ok', ok));
end $$;

-- ===== الحضور والخصومات والسلف =====
create function hr_day(b uuid, d date) returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_role() is not null and hr_branch_ok(b));
  return jsonb_build_object('locked', exists (select 1 from hr_months where branch_id = b and ym = to_char(d, 'YYYY-MM')),
    'can', hr_is('admin','hr') or (hr_is('manager') and d >= hr_today() - (select edit_days from hr_settings)),
    'rows', (select coalesce(jsonb_agg(jsonb_build_object('job_id', j.id, 'name', p.name, 'title_id', j.title_id, 'status', a.status, 'half', coalesce(a.half, false), 't_in', to_char(a.t_in, 'HH24:MI'), 't_out', to_char(a.t_out, 'HH24:MI'), 'note', a.note,
        'entries', (select coalesce(jsonb_agg(jsonb_build_object('id', e.id, 'name', r.name, 'amount', e.amount, 'note', e.note, 'auto', e.auto) order by e.id), '[]') from hr_entries e left join hr_rules r on r.id = e.rule_id where e.job_id = j.id and e.day = d and e.kind = 'deduction' and e.void_at is null)) order by p.name), '[]')
      from hr_jobs j join hr_people p on p.id = j.person_id left join hr_attendance a on a.job_id = j.id and a.day = d
      where j.branch_id = b and j.status in ('active','ended') and j.start_date <= d and (j.end_date is null or j.end_date >= d)));
end $$;
create function hr_set_day(b uuid, d date, items jsonb) returns void language plpgsql security definer set search_path = public as $$
declare it jsonb; s text; j uuid; r hr_rules; v numeric;
begin
  perform hr_need(hr_is('manager','hr','admin') and hr_branch_ok(b));
  perform hr_need_window(d); perform hr_need_open(b, d);
  for it in select * from jsonb_array_elements(items) loop
    if not exists (select 1 from hr_jobs where id = (it->>'job_id')::uuid and branch_id = b and status in ('active','ended') and start_date <= d and (end_date is null or end_date >= d)) then raise exception 'الموظف ليس في هذا الفرع في هذا اليوم'; end if;
    s := nullif(it->>'status', ''); j := (it->>'job_id')::uuid;
    if s is null then delete from hr_attendance where job_id = (it->>'job_id')::uuid and day = d;
    else
      insert into hr_attendance(job_id, day, branch_id, status, half, t_in, t_out, note, by) values (j, d, b, s, s in ('present','late') and coalesce((it->>'half')::boolean, false),
        case when s in ('present','late') then nullif(it->>'t_in', '')::time end, case when s in ('present','late') then nullif(it->>'t_out', '')::time end, left(coalesce(it->>'note', ''), 300), auth.uid())
      on conflict (job_id, day) do update set status = excluded.status, half = excluded.half, t_in = excluded.t_in, t_out = excluded.t_out, note = excluded.note, by = excluded.by, at = now();
    end if;
    -- عقوبة «غياب بدون إذن» تُضاف وتُلغى تلقائياً مع الحالة، وقيمتها من لائحة HR
    if s is distinct from 'awol' then update hr_entries set void_at = now(), void_by = auth.uid() where job_id = j and day = d and auto and void_at is null;
    elsif not exists (select 1 from hr_entries where job_id = j and day = d and auto and void_at is null) then
      select * into r from hr_rules where auto = 'awol' and active and value > 0;
      v := round(case r.kind when 'amount' then r.value else r.value * hr_day_value(j, d) end, 2);
      if v > 0 then insert into hr_entries(job_id, branch_id, day, kind, rule_id, auto, amount, by) values (j, b, d, 'deduction', r.id, true, v, auth.uid()); end if;
    end if;
  end loop;
  perform hr_add_log('attendance', jsonb_build_object('branch', b, 'day', d, 'items', items));
end $$;

-- الخصم: المدير يختار البند فقط، والقيمة تُحسب من لائحة HR
create function hr_add_entry(j uuid, d date, k text, rule int default null, amt numeric default null, why text default '') returns numeric language plpgsql security definer set search_path = public as $$
declare jb hr_jobs; r hr_rules; v numeric;
begin
  select * into jb from hr_jobs where id = j;
  perform hr_need(hr_branch_ok(jb.branch_id) and case k when 'deduction' then hr_is('manager','hr','admin') when 'advance' then hr_is('accountant','finance','admin') when 'bonus' then hr_is('accountant','finance','admin') else false end);
  if jb.status not in ('active','ended') or d < jb.start_date or d > hr_today() or (k = 'deduction' and d > jb.end_date) then raise exception 'التاريخ خارج فترة عمل الموظف'; end if;
  perform hr_need_open(jb.branch_id, d);
  if k = 'deduction' then
    perform hr_need_window(d);
    select * into r from hr_rules where id = rule and active and value > 0 and auto is null;
    if r.id is null then raise exception 'اختر بند خصم من لائحة HR'; end if;
    v := case r.kind when 'amount' then r.value else r.value * hr_day_value(j, d) end;
  else v := amt; end if;
  v := round(v, 2);
  if coalesce(v, 0) <= 0 then raise exception 'القيمة غير صحيحة'; end if;
  insert into hr_entries(job_id, branch_id, day, kind, rule_id, amount, note, by) values (j, jb.branch_id, d, k, r.id, v, left(coalesce(why, ''), 300), auth.uid());
  perform hr_add_log('entry:' || k, jsonb_build_object('job', j, 'day', d, 'amount', v, 'rule', r.name, 'note', why));
  return v;
end $$;
create function hr_void_entry(eid bigint) returns void language plpgsql security definer set search_path = public as $$
declare e hr_entries;
begin
  select * into e from hr_entries where id = eid and void_at is null for update;
  perform hr_need(hr_branch_ok(e.branch_id) and case e.kind when 'deduction' then hr_is('manager','hr','admin') else hr_is('accountant','finance','admin') end);
  if e.auto then raise exception 'هذا الخصم تلقائي، غيّر حالة الغياب ليُلغى'; end if;
  if e.carry_ym is not null then raise exception 'هذا مبلغ مرحّل من شهر سابق ولا يُلغى يدوياً'; end if;
  if e.kind = 'deduction' then perform hr_need_window(e.day); end if;
  perform hr_need_open(e.branch_id, e.day);
  update hr_entries set void_at = now(), void_by = auth.uid() where id = eid;
  perform hr_add_log('void_entry', to_jsonb(e));
end $$;

-- ===== المرتبات =====
-- الشهري: المرتب ÷ أيام الشهر × أيام العمل، وينقص يوم عن كل غياب ونصف يوم عن نصف الدوام. اليومي: القيمة × أيام الحضور، ونصف الدوام بنصف القيمة.
create function hr_calc(b uuid, m text) returns table (job_id uuid, data jsonb, net numeric) language sql stable security definer set search_path = public as $$
  with r as (select (m || '-01')::date s, ((m || '-01')::date + interval '1 month - 1 day')::date e0),
  js as (select j.*, greatest(j.start_date, r.s) a, least(coalesce(j.end_date, r.e0), r.e0, hr_today()) z, r.s, r.e0 from hr_jobs j, r
    where j.branch_id = b and j.status in ('active','ended') and ((j.start_date <= r.e0 and coalesce(j.end_date, r.e0) >= r.s)
      or exists (select 1 from hr_entries e where e.job_id = j.id and e.void_at is null and e.day between r.s and r.e0))),
  dd as (select js.id, g::date d, a.status st, case when a.half then 0.5 else 1 end fr, y.kind, y.amount, extract(day from js.e0) dim from js cross join lateral generate_series(js.a, js.z, interval '1 day') g
    left join hr_attendance a on a.job_id = js.id and a.day = g::date
    left join lateral (select kind, amount from hr_pay where hr_pay.job_id = js.id and from_date <= g::date order by from_date desc limit 1) y on true),
  w as (select id, round(sum(case when kind = 'daily' then case when st in ('present','late') then amount * fr else 0 end when st in ('absent','awol') then 0 else amount / dim * fr end), 2) earned,
      coalesce(sum(fr) filter (where st in ('present','late')), 0) worked, count(*) filter (where fr < 1) half, count(*) filter (where st = 'awol') awol, count(*) filter (where st = 'late') late, count(*) filter (where st in ('absent','awol')) absent,
      count(*) filter (where st in ('leave','off')) away, count(*) filter (where st is null) missing from dd group by id),
  en as (select e.job_id id, sum(e.amount) filter (where e.kind = 'deduction') ded, sum(e.amount) filter (where e.kind = 'bonus') bon, sum(e.amount) filter (where e.kind = 'advance') adv,
      jsonb_agg(jsonb_build_object('id', e.id, 'day', e.day, 'kind', e.kind, 'amount', e.amount, 'note', e.note, 'rule', ru.name, 'carry', e.carry_ym) order by e.day, e.id) items
    from hr_entries e join js on js.id = e.job_id left join hr_rules ru on ru.id = e.rule_id where e.void_at is null and e.day between js.s and js.e0 group by e.job_id)
  select js.id, jsonb_build_object('name', p.name, 'title', t.name, 'phone', p.phone, 'person_id', p.id, 'kind', pay.kind, 'rate', pay.amount, 'start', js.start_date, 'end', js.end_date, 'earned', coalesce(w.earned, 0),
      'worked', coalesce(w.worked, 0), 'half', coalesce(w.half, 0), 'awol', coalesce(w.awol, 0), 'late', coalesce(w.late, 0), 'absent', coalesce(w.absent, 0), 'away', coalesce(w.away, 0), 'missing', coalesce(w.missing, 0),
      'deductions', coalesce(en.ded, 0), 'bonus', coalesce(en.bon, 0), 'advances', coalesce(en.adv, 0), 'entries', coalesce(en.items, '[]')),
    coalesce(w.earned, 0) + coalesce(en.bon, 0) - coalesce(en.ded, 0) - coalesce(en.adv, 0)
  from js join hr_people p on p.id = js.person_id join hr_titles t on t.id = js.title_id left join w on w.id = js.id left join en on en.id = js.id
  left join lateral (select kind, amount from hr_pay where hr_pay.job_id = js.id order by (from_date <= js.z) desc, case when from_date <= js.z then from_date end desc, from_date limit 1) pay on true $$;

create function hr_payroll(b uuid, m text) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare c hr_months;
begin
  perform hr_need(hr_is('accountant','finance','hr','admin') and hr_branch_ok(b));
  if m !~ '^\d{4}-(0[1-9]|1[0-2])$' then raise exception 'الشهر غير صحيح'; end if;
  select * into c from hr_months where branch_id = b and ym = m;
  return jsonb_build_object('closed', c.ym is not null, 'closed_by', hr_user_name(c.closed_by), 'closed_at', c.closed_at, 'can_close', hr_today() >= ((m || '-01')::date + interval '1 month - 1 day')::date,
    'rows', case when c.ym is not null then (select coalesce(jsonb_agg(data || jsonb_build_object('job_id', job_id, 'net', net, 'slip', id, 'paid_at', paid_at) order by data->>'name'), '[]') from hr_slips where branch_id = b and ym = m)
      else (select coalesce(jsonb_agg(data || jsonb_build_object('job_id', job_id, 'net', net) order by data->>'name'), '[]') from hr_calc(b, m)) end);
end $$;
create function hr_close_month(b uuid, m text) returns void language plpgsql security definer set search_path = public as $$
declare nxt date := ((m || '-01')::date + interval '1 month')::date; s record;
begin
  perform hr_need(hr_is('accountant','finance','admin') and hr_branch_ok(b));
  if hr_today() < nxt - 1 then raise exception 'لا يُعتمد الشهر قبل آخر يوم فيه'; end if;
  perform hr_need_open(b, (m || '-01')::date); perform hr_need_open(b, nxt);
  insert into hr_months(branch_id, ym, closed_by) values (b, m, auth.uid());
  insert into hr_slips(branch_id, ym, job_id, data, net) select b, m, c.job_id, c.data, c.net from hr_calc(b, m) c;
  -- من سحب أكثر من مستحقه يُرحّل الفرق سلفةً على الشهر التالي
  for s in select job_id, net from hr_slips where branch_id = b and ym = m and net < 0 loop
    insert into hr_entries(job_id, branch_id, day, kind, amount, note, carry_ym, by) values (s.job_id, b, nxt, 'advance', -s.net, 'مرحّل من ' || m, m, auth.uid());
  end loop;
  perform hr_add_log('close_month', jsonb_build_object('branch', b, 'ym', m));
end $$;
create function hr_reopen_month(b uuid, m text) returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  if exists (select 1 from hr_slips where branch_id = b and ym = m and paid_at is not null) then raise exception 'صُرفت مرتبات من هذا الشهر، ألغِ الصرف أولاً'; end if;
  perform hr_need_open(b, ((m || '-01')::date + interval '1 month')::date);
  delete from hr_months where branch_id = b and ym = m;
  if not found then raise exception 'الشهر غير معتمد'; end if;
  update hr_entries set void_at = now(), void_by = auth.uid() where branch_id = b and carry_ym = m and void_at is null;
  perform hr_add_log('reopen_month', jsonb_build_object('branch', b, 'ym', m));
end $$;
create function hr_pay_slip(sid bigint, paid boolean) returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('accountant','finance','admin') and hr_branch_ok((select branch_id from hr_slips where id = sid)));
  update hr_slips set paid_at = case when paid then now() end, paid_by = case when paid then auth.uid() end where id = sid and (not paid or (paid_at is null and net > 0));
  if not found then raise exception 'لا يمكن صرف هذا المرتب'; end if;
  perform hr_add_log('pay_slip', jsonb_build_object('slip', sid, 'paid', paid));
end $$;

-- ===== التظلمات =====
create function hr_grievances_list() returns jsonb language plpgsql stable security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  return (select coalesce(jsonb_agg(x), '[]') from (select g.id, g.person_id, p.name, p.phone, b.name branch, g.body, g.at, g.reply, g.replied_at, hr_user_name(g.replied_by) replied_by
    from hr_grievances g join hr_people p on p.id = g.person_id left join hr_branches b on b.id = g.branch_id order by g.replied_at is not null, g.id desc limit 300) x);
end $$;
create function hr_grievance_reply(gid bigint, txt text) returns void language plpgsql security definer set search_path = public as $$
begin
  perform hr_need(hr_is('admin','hr'));
  if btrim(coalesce(txt, '')) = '' then raise exception 'اكتب الرد'; end if;
  update hr_grievances set reply = left(btrim(txt), 2000), replied_at = now(), replied_by = auth.uid() where id = gid;
  if not found then raise exception 'التظلم غير موجود'; end if;
  perform hr_add_log('grievance_reply', jsonb_build_object('id', gid));
end $$;
-- يرسله الموظف من صفحته الخاصة (رابطه السري)
create function hr_grieve(tok text, txt text) returns jsonb language plpgsql security definer set search_path = public as $$
declare p hr_people; j hr_jobs;
begin
  if length(coalesce(tok, '')) = 32 then select * into p from hr_people where token = tok for update; end if;
  if p.id is null then return jsonb_build_object('error', 'الرابط غير صالح، اطلب رابطاً جديداً من HR'); end if;
  select * into j from hr_jobs where person_id = p.id and status in ('active','ended') order by start_date desc, created_at desc limit 1;
  if j.id is null then return jsonb_build_object('error', 'التظلم متاح لموظفي كودو فقط'); end if;
  if length(btrim(coalesce(txt, ''))) < 10 then return jsonb_build_object('error', 'اكتب التظلم بوضوح'); end if;
  if (select count(*) from hr_grievances where person_id = p.id and at > now() - interval '1 day') >= 5 then return jsonb_build_object('error', 'أرسلت عدة تظلمات اليوم، انتظر رد HR'); end if;
  insert into hr_grievances(person_id, branch_id, body) values (p.id, j.branch_id, left(btrim(txt), 3000));
  return jsonb_build_object('ok', true);
end $$;

-- ===== الإعدادات =====
create function hr_config(what text, r jsonb) returns void language plpgsql security definer set search_path = public as $$
declare i int := (r->>'id')::int;
begin
  perform hr_need(hr_is('admin','hr'));
  if what in ('title','rule','field','branch','doc') and btrim(coalesce(r->>'name', r->>'label', '')) = '' then raise exception 'اكتب الاسم'; end if;
  if what = 'title' then
    if i is null then insert into hr_titles(name) values (btrim(r->>'name'));
    else update hr_titles set name = btrim(r->>'name'), active = (r->>'active')::boolean where id = i; end if;
  elsif what = 'branch' then
    if r->>'branch_id' is null then insert into hr_branches(name) values (btrim(r->>'name'));
    else update hr_branches set name = btrim(r->>'name'), active = (r->>'active')::boolean where id = (r->>'branch_id')::uuid; end if;
  elsif what = 'doc' then
    if i is null then insert into hr_doc_types(name, dur, unit, warn_days) values (btrim(r->>'name'), (r->>'dur')::int, r->>'unit', (r->>'warn_days')::int);
    else update hr_doc_types set name = btrim(r->>'name'), dur = (r->>'dur')::int, unit = r->>'unit', warn_days = (r->>'warn_days')::int, active = (r->>'active')::boolean where id = i; end if;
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

-- ===== الرابط العام للباحثين عن عمل (بدون تسجيل دخول) =====
create function hr_form(tok text default null) returns jsonb language plpgsql stable security definer set search_path = public as $$
declare p hr_people;
begin
  if length(coalesce(tok, '')) = 32 then select * into p from hr_people where token = tok and not hidden; end if;
  return jsonb_build_object('titles', (select coalesce(jsonb_agg(jsonb_build_object('id', id, 'name', name) order by sort, id), '[]') from hr_titles where active),
    'fields', (select coalesce(jsonb_agg(jsonb_build_object('key', key, 'label', label, 'type', type, 'options', options, 'required', required) order by sort, id), '[]') from hr_fields where active and on_form),
    'whatsapp', (select whatsapp from hr_settings), 'intro', (select intro from hr_settings),
    'me', case when p.id is not null then jsonb_build_object('name', p.name, 'phone_end', right(p.phone, 3), 'title_id', p.title_id, 'cv_name', case when hr_has_cv(p) then p.cv_name end,
      'extra', hr_clean_extra(p.extra, true), 'ref_code', p.ref_code, 'wa_code', p.wa_code, 'phone_ok', p.phone_ok_at is not null, 'score', hr_score(p), 'employed', (hr_live_job(p.id)).id is not null,
      'worked', exists (select 1 from hr_jobs where person_id = p.id and status in ('active','ended')),
      'grievances', (select coalesce(jsonb_agg(jsonb_build_object('body', body, 'at', at, 'reply', reply) order by id desc), '[]') from hr_grievances where person_id = p.id)) end);
end $$;

create function hr_apply(p jsonb) returns jsonb language plpgsql security definer set search_path = public as $$
declare h json := nullif(current_setting('request.headers', true), '')::json; addr text; o hr_people; x jsonb; ph text; nm text; bd date; miss text; emp boolean := false;
begin
  -- الأخطاء تُعاد كنتيجة لا كاستثناء حتى يبقى عدّاد المحاولات محفوظاً
  addr := md5(coalesce(h->>'cf-connecting-ip', split_part(h->>'x-forwarded-for', ',', 1), '-'));
  delete from hr_hits where at < now() - interval '1 day';
  if (select count(*) from hr_hits where ip = addr and at > now() - interval '1 hour') >= 30 or (select count(*) from hr_hits where at > now() - interval '1 hour') >= 1000 then
    return jsonb_build_object('error', 'محاولات كثيرة، حاول بعد ساعة'); end if;
  insert into hr_hits(ip) values (addr);
  if coalesce(p->>'website', '') <> '' or coalesce((p->>'secs')::numeric, 0) < 4 then return jsonb_build_object('error', 'تعذّر الإرسال، أعد المحاولة'); end if;
  if (p->>'consent')::boolean is not true then return jsonb_build_object('error', 'يجب الموافقة على صحة البيانات'); end if;
  if p->>'token' is not null then
    select * into o from hr_people where token = p->>'token' and not hidden for update;
    if o.id is null then return jsonb_build_object('error', 'الرابط غير صالح، اطلب رابطاً جديداً من HR'); end if;
    emp := (hr_live_job(o.id)).id is not null;
  end if;
  begin
    nm := hr_name(p->>'name'); if o.id is null then ph := hr_phone(p->>'phone'); end if;
  exception when raise_exception then return jsonb_build_object('error', sqlerrm); end;
  if not exists (select 1 from hr_titles where id = (p->>'title_id')::int and active) then return jsonb_build_object('error', 'اختر الوظيفة'); end if;
  x := hr_clean_extra(coalesce(p->'extra', '{}'), true);
  select label into miss from hr_fields where active and on_form and required and coalesce(x->>key, '') = '' order by sort limit 1;
  if miss is not null then return jsonb_build_object('error', 'أكمل حقل: ' || miss); end if;
  if coalesce(x->>'birth', '') <> '' then
    begin bd := (x->>'birth')::date; exception when others then return jsonb_build_object('error', 'تاريخ الميلاد غير صحيح'); end;
    if bd > hr_today() - interval '15 years' or bd < hr_today() - interval '80 years' then return jsonb_build_object('error', 'تاريخ الميلاد غير صحيح'); end if;
  end if;
  if o.id is null then
    if exists (select 1 from hr_people where phone = ph) then return jsonb_build_object('error', 'هذا الرقم مسجل عندنا من قبل. افتح رابط ملفك الخاص لتعديله، أو اطلبه من HR', 'exists', true); end if;
    begin
      insert into hr_people(name, phone, title_id, extra, source, device, ref_by) values (nm, ph, (p->>'title_id')::int, x, 'form', left(nullif(p->>'device', ''), 40), (select id from hr_people where ref_code = p->>'ref')) returning * into o;
    exception when unique_violation then return jsonb_build_object('error', 'هذا الرقم مسجل عندنا من قبل', 'exists', true); end;
  else
    update hr_people set name = case when emp then name else nm end, title_id = case when emp then title_id else (p->>'title_id')::int end, extra = extra || x, reviewed_at = null, updated_at = now() where id = o.id returning * into o;
  end if;
  if coalesce(p->>'cv_name', '') <> '' then update hr_people set cv_key = gen_random_uuid(), cv_name = left(p->>'cv_name', 120), updated_at = now() where id = o.id returning * into o; end if;
  insert into hr_log(user_id, action, details) values (null, 'form', jsonb_build_object('person', o.id, 'name', nm, 'extra', x));
  return jsonb_build_object('ok', true, 'token', o.token, 'cv_key', case when coalesce(p->>'cv_name', '') <> '' then o.cv_key end);
end $$;

-- ===== ملفات السيرة الذاتية (حاوية خاصة) =====
insert into storage.buckets(id, name, public, file_size_limit, allowed_mime_types) values ('hr-cv', 'hr-cv', false, 5242880,
  array['application/pdf','image/jpeg','image/png','image/webp','application/msword','application/vnd.openxmlformats-officedocument.wordprocessingml.document']);
-- الرفع مسموح مرة واحدة خلال 30 دقيقة ولمن أرسل النموذج فعلاً
create function hr_cv_upload_ok(n text) returns boolean language sql stable security definer set search_path = public as $$
  select exists (select 1 from hr_people where cv_key::text = n and updated_at > now() - interval '30 minutes') $$;
create function hr_cv_read_ok(n text) returns boolean language sql stable security definer set search_path = public as $$
  select coalesce((select hr_can_person(id) from hr_people where cv_key::text = n), false) $$;
create policy hr_cv_upload on storage.objects for insert to anon, authenticated with check (bucket_id = 'hr-cv' and hr_cv_upload_ok(name));
create policy hr_cv_read on storage.objects for select to authenticated using (bucket_id = 'hr-cv' and hr_cv_read_ok(name));

-- ===== صلاحيات تنفيذ الدوال =====
do $$ declare f record; begin
  for f in select oid::regprocedure sig, proname from pg_proc where pronamespace = 'public'::regnamespace and proname like 'hr\_%' loop
    execute format('revoke all on function %s from public, anon, authenticated', f.sig);
    if f.proname in ('hr_form','hr_apply','hr_grieve','hr_cv_upload_ok') then execute format('grant execute on function %s to anon, authenticated', f.sig);
    elsif f.proname in ('hr_boot','hr_home','hr_roster','hr_person','hr_save_person','hr_flag','hr_pool','hr_refs','hr_request','hr_decide','hr_cancel','hr_requests_list','hr_propose','hr_answer','hr_day','hr_set_day',
      'hr_add_entry','hr_void_entry','hr_payroll','hr_close_month','hr_reopen_month','hr_pay_slip','hr_config','hr_grievances_list','hr_grievance_reply','hr_cv_read_ok') then execute format('grant execute on function %s to authenticated', f.sig); end if;
  end loop; end $$;

-- ===== بيانات البداية (كلها قابلة للتعديل من الإعدادات) =====
insert into hr_settings(id) values (1);
insert into hr_branches(name) values ('كودو داقدوستا'),('كودو مول ليبيا'),('كودو الرحبه'),('كودو فنيسيا');
insert into hr_titles(name, sort) values ('كاشير',1),('شيف',2),('مساعد شيف',3),('شواية',4),('تجهيز ساندويتشات',5),('مقبلات وبطاطا',6),('نادل / صالة',7),('توصيل',8),('نظافة',9),('مخزن',10),('مشرف وردية',11);
insert into hr_fields(key, label, type, options, on_card, on_form, sort) values
  ('birth','تاريخ الميلاد','date','{}',true,true,1), ('gender','الجنس','select','{ذكر,أنثى}',true,true,2), ('nation','الجنسية','text','{}',true,true,3), ('city','المدينة والمنطقة','text','{}',true,true,4),
  ('exp','سنوات الخبرة','select','{بدون خبرة,أقل من سنة,1-3 سنوات,أكثر من 3 سنوات}',true,true,5), ('last_work','آخر مكان عمل','text','{}',true,true,6),
  ('avail','متى تقدر تبدأ؟','select','{فوراً,خلال أسبوع,خلال شهر}',false,true,7), ('shift','الفترة المناسبة','select','{صباحي,مسائي,أي فترة}',true,true,8),
  ('nid','الرقم الوطني / جواز السفر','text','{}',true,false,20),
  ('emergency','هاتف قريب للطوارئ','text','{}',true,false,23);
-- البنود موقوفة وقيمتها صفر حتى يضع HR القيم ويفعّلها
insert into hr_doc_types(name, dur, unit, sort) values ('الشهادة الصحية',12,'month',1),('بطاقة الحصر',12,'month',2),('الإقامة',12,'month',3);
insert into hr_rules(name, kind, value, active, sort) values ('تأخير أقل من 30 دقيقة','amount',0,false,1),('تأخير أكثر من 30 دقيقة','amount',0,false,2),('انصراف مبكر','amount',0,false,4),('مخالفة الزي أو النظافة','amount',0,false,5);
insert into hr_rules(name, kind, value, active, sort, auto) values ('غياب بدون إذن','days',0,false,3,'awol');
