-- Supabase يرفض UPDATE بدون WHERE في طلبات الواجهة (إضافة safeupdate)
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
    update hr_settings set whatsapp = case when coalesce(r->>'whatsapp', '') = '' then '' else hr_phone(r->>'whatsapp') end, edit_days = (r->>'edit_days')::int, intro = left(coalesce(r->>'intro', ''), 400) where id = 1;
  else raise exception 'عملية غير معروفة'; end if;
  perform hr_add_log('config:' || what, r);
exception when unique_violation then raise exception 'الاسم موجود مسبقاً';
end $$;
