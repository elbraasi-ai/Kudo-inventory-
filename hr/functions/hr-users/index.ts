import { createClient } from "npm:@supabase/supabase-js@2";

// حسابات مدير HR: ينشئها المدير العام فقط. نفس طريقة دخول منظومة الجرد (رقم الهاتف + كلمة مرور).
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  const { data: u, error: ue } = await db.auth.getUser((req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, ""));
  if (ue || !u?.user) return json({ error: "يجب تسجيل الدخول" }, 401);
  const { data: me } = await db.from("profiles").select("role,active").eq("user_id", u.user.id).maybeSingle();
  if (!me?.active || me.role !== "admin") return json({ error: "هذه العملية للمدير العام فقط" }, 403);

  // deno-lint-ignore no-explicit-any
  let body: any; try { body = await req.json(); } catch { return json({ error: "طلب غير صالح" }, 400); }
  const password = String(body.password || "");
  if (body.action !== "toggle" && password.length < 8) return json({ error: "كلمة المرور 8 أحرف على الأقل" }, 400);

  if (body.action === "create") {
    const phone = String(body.phone || "").replace(/\D/g, "").replace(/^00218|^218/, "").replace(/^0+/, "");
    const full_name = String(body.full_name || "").trim();
    if (!/^9\d{8}$/.test(phone)) return json({ error: "رقم هاتف غير صحيح، مثال: 0912345678" }, 400);
    if (!full_name) return json({ error: "أدخل الاسم" }, 400);
    const { data: c, error } = await db.auth.admin.createUser({ email: `${phone}@phone.kodo.ly`, password, email_confirm: true, user_metadata: { full_name, phone } });
    if (error || !c?.user) return json({ error: /already|exists|registered/i.test(error?.message || "") ? "رقم الهاتف مسجّل مسبقاً" : "تعذّر إنشاء الحساب" }, 400);
    const { error: e } = await db.from("hr_members").insert({ user_id: c.user.id, full_name, phone });
    if (e) { await db.auth.admin.deleteUser(c.user.id); return json({ error: e.message }, 400); }
    return json({ ok: true });
  }
  // التعديل على حسابات HR فقط، لا على حسابات الجرد
  const { data: m } = await db.from("hr_members").select("user_id,active").eq("user_id", String(body.user_id || "")).maybeSingle();
  if (!m) return json({ error: "الحساب غير موجود" }, 404);
  if (body.action === "set_password") {
    const { error } = await db.auth.admin.updateUserById(m.user_id, { password });
    return error ? json({ error: error.message }, 400) : json({ ok: true });
  }
  if (body.action === "toggle") {
    const { error } = await db.from("hr_members").update({ active: !m.active }).eq("user_id", m.user_id);
    return error ? json({ error: error.message }, 400) : json({ ok: true });
  }
  return json({ error: "عملية غير معروفة" }, 400);
});
