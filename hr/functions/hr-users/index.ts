import { createClient } from "npm:@supabase/supabase-js@2";

// حسابات منظومة HR. الدخول برقم الهاتف + كلمة المرور؛ يُحفظ الرقم كعنوان داخلي <9 أرقام>@phone.kodo.ly
const cors = { "Access-Control-Allow-Origin": "*", "Access-Control-Allow-Headers": "authorization, x-client-info, apikey, content-type", "Access-Control-Allow-Methods": "POST, OPTIONS" };
const json = (b: unknown, s = 200) => new Response(JSON.stringify(b), { status: s, headers: { ...cors, "Content-Type": "application/json" } });
const ROLES = ["admin", "hr", "manager", "accountant", "finance"], BRANCH_ROLES = ["manager", "accountant"];

Deno.serve(async (req) => {
  if (req.method === "OPTIONS") return new Response("ok", { headers: cors });
  if (req.method !== "POST") return json({ error: "method" }, 405);
  const db = createClient(Deno.env.get("SUPABASE_URL")!, Deno.env.get("SUPABASE_SERVICE_ROLE_KEY")!, { auth: { persistSession: false } });
  // deno-lint-ignore no-explicit-any
  let body: any; try { body = await req.json(); } catch { return json({ error: "طلب غير صالح" }, 400); }
  const first = body.action === "bootstrap";
  let callerId = "";
  if (first) {
    const { count, error } = await db.from("hr_members").select("user_id", { count: "exact", head: true });
    if (error || count !== 0) return json({ error: "تم إعداد المدير مسبقاً" }, 403);
    const { data: s } = await db.from("hr_settings").select("setup_code").eq("id", 1).single();
    if (!s?.setup_code || String(body.code || "").trim() !== s.setup_code) return json({ error: "رمز الإعداد غير صحيح" }, 403);
  } else {
    const { data: u, error } = await db.auth.getUser((req.headers.get("Authorization") || "").replace(/^Bearer\s+/i, ""));
    if (error || !u?.user) return json({ error: "يجب تسجيل الدخول" }, 401);
    callerId = u.user.id;
    const { data: me } = await db.from("hr_members").select("role,active").eq("user_id", callerId).maybeSingle();
    if (!me?.active || me.role !== "admin") return json({ error: "هذه العملية للمدير العام فقط" }, 403);
  }

  const password = String(body.password || ""), full_name = String(body.full_name || "").trim(), role = first ? "admin" : String(body.role || "");
  const branch_id = BRANCH_ROLES.includes(role) ? body.branch_id || null : null;
  if ((first || ["create", "set_password"].includes(body.action)) && password.length < 8) return json({ error: "كلمة المرور 8 أحرف على الأقل" }, 400);
  if (first || ["create", "update"].includes(body.action)) {
    if (!full_name) return json({ error: "أدخل الاسم" }, 400);
    if (!ROLES.includes(role)) return json({ error: "دور غير صالح" }, 400);
    if (BRANCH_ROLES.includes(role) && !branch_id) return json({ error: "حدد الفرع" }, 400);
  }
  if (first || body.action === "create") {
    const phone = String(body.phone || "").replace(/\D/g, "").replace(/^00218|^218/, "").replace(/^0+/, "");
    if (!/^9\d{8}$/.test(phone)) return json({ error: "رقم هاتف غير صحيح، مثال: 0912345678" }, 400);
    const { data: c, error } = await db.auth.admin.createUser({ email: `${phone}@phone.kodo.ly`, password, email_confirm: true, user_metadata: { full_name } });
    if (error || !c?.user) return json({ error: /already|exists|registered/i.test(error?.message || "") ? "رقم الهاتف مسجّل مسبقاً" : "تعذّر إنشاء الحساب" }, 400);
    const { error: e } = await db.from("hr_members").insert({ user_id: c.user.id, full_name, phone, role, branch_id });
    if (e) { await db.auth.admin.deleteUser(c.user.id); return json({ error: "تعذّر إنشاء الحساب" }, 400); }
    if (first) await db.from("hr_settings").update({ setup_code: null }).eq("id", 1);
    return json({ ok: true });
  }

  const { data: m } = await db.from("hr_members").select("user_id,active,role").eq("user_id", String(body.user_id || "")).maybeSingle();
  if (!m) return json({ error: "الحساب غير موجود" }, 404);
  if (body.action === "set_password") {
    const { error } = await db.auth.admin.updateUserById(m.user_id, { password });
    return error ? json({ error: "تعذّر تغيير كلمة المرور" }, 400) : json({ ok: true });
  }
  // المدير لا يوقف حسابه ولا يغيّر دوره بنفسه حتى لا تبقى المنظومة بلا مدير
  if (m.user_id === callerId && (body.action === "toggle" || role !== "admin")) return json({ error: "لا يمكنك إيقاف حسابك أو تغيير دورك" }, 400);
  const change = body.action === "toggle" ? { active: !m.active } : body.action === "update" ? { full_name, role, branch_id } : null;
  if (!change) return json({ error: "عملية غير معروفة" }, 400);
  const { error } = await db.from("hr_members").update(change).eq("user_id", m.user_id);
  return error ? json({ error: "تعذّر الحفظ" }, 400) : json({ ok: true });
});
