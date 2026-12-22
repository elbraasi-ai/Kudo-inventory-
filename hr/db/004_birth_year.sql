-- سنة الميلاد وحدها مقبولة (1998)، والتاريخ الكامل (1998-02-05) يبقى مقبولاً
do $m$ declare d text := pg_get_functiondef('public.hr_apply(jsonb)'::regprocedure); o text := $q$bd := (x->>'birth')::date;$q$;
begin
  if position(o in d) = 0 then raise exception 'hr_apply: السطر غير موجود'; end if;
  execute replace(d, o, $q$bd := (case when x->>'birth' ~ '^\d{4}$' then (x->>'birth') || '-01-01' else x->>'birth' end)::date;$q$);
end $m$;
