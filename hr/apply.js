// نموذج الباحثين عن عمل: ?r=رمز من أرسل الرابط · #u=الرابط الخاص بصاحب الملف
const T0 = Date.now(), store = { get: k => { try { return localStorage.getItem(k); } catch { return null; } }, set: (k, v) => { try { v == null ? localStorage.removeItem(k) : localStorage.setItem(k, v); } catch { } } };
const ref = new URLSearchParams(location.search).get("r") || "", MAX_CV = 5 * 1024 * 1024;
const CV_TYPES = { pdf: "application/pdf", jpg: "image/jpeg", jpeg: "image/jpeg", png: "image/png", webp: "image/webp", doc: "application/msword", docx: "application/vnd.openxmlformats-officedocument.wordprocessingml.document" };
let token = (location.hash.match(/^#u=([0-9a-f]{32})$/) || [])[1] || "", F;
if (!store.get("hr_dev")) store.set("hr_dev", Math.random().toString(36).slice(2) + Date.now().toString(36));
const baseUrl = location.origin + location.pathname;

async function load() {
  try { F = await api("hr_form", { tok: token || null }); } catch (e) { $("#main").innerHTML = `<div class="card"><div class="empty"><strong>تعذّر التحميل</strong><p>${esc(e.message)}</p><button class="btn primary" onclick="location.reload()">إعادة المحاولة</button></div></div>`; return; }
  if (F.intro) $("#hText").textContent = F.intro;
  if (token && !F.me) { token = ""; toast("الرابط غير صالح، يمكنك التسجيل من جديد"); }
  F.me?.worked ? home() : form();
}
// صفحة موظف كودو: التظلم وتعديل البيانات
function home() {
  const me = F.me;
  $("#hTitle").innerHTML = `أهلاً <b>${esc(me.name.split(" ")[0])}</b>`; $("#hText").textContent = "صفحتك الخاصة في كودو.";
  $("#main").innerHTML = `${me.stars.length ? `<div class="card"><div class="pad"><h2 class="sec">★ كنت نجم الأسبوع ${me.stars.length > 1 ? `<span class="num">${me.stars.length}</span> مرات` : ""}<small>آخرها أسبوع <span class="num">${esc(me.stars[0].split("-").reverse().join("/"))}</span></small></h2></div></div>` : ""}<div class="card"><form class="pad stack" id="gf"><h2 class="sec">تقديم تظلم<small>يصل إلى إدارة HR مباشرة، ولا يراه مدير الفرع.</small></h2>
    <label class="f">اكتب التظلم<textarea id="gb" rows="6" maxlength="3000" required placeholder="ماذا حدث؟ ومتى؟"></textarea></label><div class="err" id="ge" role="alert"></div><button class="btn primary big">إرسال إلى HR</button></form></div>
    ${me.grievances.length ? `<div class="card"><h3>تظلماتي السابقة</h3>${me.grievances.map(g => `<div class="rq"><div class="top2"><span class="sub num">${esc(g.at.slice(0, 10).split("-").reverse().join("/"))}</span><span class="chip ${g.reply ? "good" : "warn"}">${g.reply ? "تم الرد" : "قيد المراجعة"}</span></div><div style="white-space:pre-wrap">${esc(g.body)}</div>${g.reply ? `<div class="cand"><div style="white-space:pre-wrap"><b>رد HR:</b> ${esc(g.reply)}</div></div>` : ""}</div>`).join("")}</div>` : ""}
    <div class="card"><div class="pad toolbar"><button class="btn" id="ed">تعديل بياناتي</button><button class="btn" id="sh">مشاركة رابط التوظيف</button></div></div>`;
  $("#ed").onclick = form; $("#sh").onclick = () => share("كودو يستقبل طلبات العمل. سجّل بياناتك من هنا:", baseUrl + "?r=" + me.ref_code);
  $("#gf").onsubmit = async e => {
    e.preventDefault(); const b = $("#gf .primary"); b.disabled = true;
    try { const r = await api("hr_grieve", { tok: token, txt: $("#gb").value }); if (r.error) throw new Error(r.error); F = await api("hr_form", { tok: token }); home(); toast("وصل تظلمك إلى HR"); }
    catch (x) { $("#ge").textContent = x.message; b.disabled = false; }
  };
}
function form() {
  const me = F.me, d = me ? { name: me.name, title_id: me.title_id, extra: me.extra } : JSON.parse(store.get("hr_draft") || "{}"), ex = d.extra || {};
  if (me) { $("#hTitle").innerHTML = `أهلاً <b>${esc(me.name.split(" ")[0])}</b>`; $("#hText").textContent = "حدّث بياناتك هنا في أي وقت."; }
  $("#main").innerHTML = `<form class="card" id="f" novalidate><div class="meter"><p><span id="mTxt"></span><span id="mPct" class="num"></span></p><div class="bar"><i id="mBar"></i></div></div>
  <div class="pad stack">
    <h2 class="sec">البيانات الأساسية<small>أقل من دقيقة</small></h2>
    <label class="f">الاسم الثلاثي كما في الوثيقة الرسمية<input id="name" type="text" autocomplete="name" maxlength="80" value="${esc(d.name)}" ${me?.employed ? "disabled" : ""}></label>
    ${me ? `<div class="sub">رقم الهاتف المسجل ينتهي بـ <b class="num">${esc(me.phone_end)}</b></div>` : `<div class="f"><label class="f" for="phone">رقم الهاتف (واتساب إن وجد)، أي دولة</label>${phoneInput("phone")}<div class="sub">لكل شخص ملف واحد برقم واحد.</div></div>`}
    <label class="f">الوظيفة التي تريدها<select id="title" ${me?.employed ? "disabled" : ""}><option value="">— اختر —</option>${F.titles.map(t => `<option value="${t.id}" ${t.id === +d.title_id ? "selected" : ""}>${esc(t.name)}</option>`).join("")}</select></label>
    ${F.fields.length ? `<h2 class="sec">عرّفنا بنفسك أكثر<small>الملفات المكتملة تظهر أولاً عند مدير التوظيف.</small></h2><div class="grid2">${F.fields.map(f => `<label class="f">${esc(f.key === "birth" ? "سنة الميلاد" : f.label)}${f.required ? " *" : ""}${fieldInput({ ...f, yearOnly: true }, ex[f.key])}</label>`).join("")}</div>` : ""}
    <h2 class="sec">السيرة الذاتية (اختياري)<small>ملف PDF أو Word، أو صورة واضحة للورقة. الحد 5 ميغا.</small></h2>
    ${me?.cv_name ? `<div class="sub">الملف الحالي: ${esc(me.cv_name)}</div>` : ""}<input id="cv" type="file" aria-label="السيرة الذاتية" accept=".pdf,.doc,.docx,.jpg,.jpeg,.png,.webp">
    <div class="hp" aria-hidden="true"><input id="website" tabindex="-1" autocomplete="off"></div>
    <label class="chk"><input type="checkbox" id="consent"> أقرّ أن بياناتي صحيحة، وأوافق أن يحفظها كودو ويستعملها للتوظيف فقط.</label>
    <div class="err" id="err" role="alert"></div>
    <button class="btn primary big" id="go">${me ? "حفظ التحديث" : "أرسل طلبي"}</button>
  </div></form>`;
  const f = $("#f"), read = () => ({ name: $("#name").value, title_id: $("#title").value, extra: readFields(f) });
  const meter = () => {
    const v = read(), n = F.fields.length, filled = F.fields.filter(x => v.extra[x.key]).length;
    const ph = me || phoneValue("phone") ? 1 : 0, p = Math.round(100 * ((v.name.trim().includes(" ") ? 1 : 0) + ph + (v.title_id ? 1 : 0) + filled + ($("#cv").files[0] || me?.cv_name ? 2 : 0)) / (5 + n));
    $("#mBar").style.width = p + "%"; $("#mPct").textContent = p + "%";
    $("#mTxt").textContent = p < 40 ? "ابدأ ملفك" : p < 80 ? "ممتاز، كمّل ليظهر ملفك قبل غيرك" : p < 100 ? "باقي القليل" : "ملفك مكتمل 100%";
    if (!me) store.set("hr_draft", JSON.stringify(v));
  };
  f.addEventListener("input", meter); f.addEventListener("change", meter); meter();
  f.onsubmit = e => { e.preventDefault(); send(read()); };
}
async function send(v) {
  const err = t => { $("#err").textContent = t; }, me = F.me, cv = $("#cv").files[0]; err("");
  const phone = me ? null : phoneValue("phone");
  if (!/^\S{2,}.* \S{2,}$/.test(v.name.trim())) return err("اكتب الاسم الثلاثي");
  if (!me && !phone) return err("رقم الهاتف غير صحيح، تأكد من الدولة والرقم");
  if (!v.title_id) return err("اختر الوظيفة");
  const miss = F.fields.find(f => f.required && !v.extra[f.key]); if (miss) return err("أكمل حقل: " + (miss.key === "birth" ? "سنة الميلاد" : miss.label));
  const type = cv && CV_TYPES[cv.name.split(".").pop().toLowerCase()];
  if (cv && !type) return err("نوع ملف السيرة الذاتية غير مدعوم"); if (cv && cv.size > MAX_CV) return err("حجم الملف أكبر من 5 ميغا");
  if (!$("#consent").checked) return err("ضع علامة على الإقرار بصحة البيانات");
  const b = $("#go"); b.disabled = true; b.textContent = "جارٍ الإرسال…";
  try {
    const r = await api("hr_apply", { p: { ...v, title_id: +v.title_id, phone, token: token || null, ref, cv_name: cv ? cv.name : "", consent: true, device: store.get("hr_dev"), website: $("#website").value, secs: Math.round((Date.now() - T0) / 1000) } });
    if (r.error) { err(r.error); if (r.exists && F.whatsapp) $("#err").insertAdjacentHTML("beforeend", ` <a href="${waLink(F.whatsapp, "السلام عليكم، أريد رابط ملفي لتحديث بياناتي.")}" target="_blank" rel="noopener">اطلب الرابط عبر واتساب</a>`); return; }
    token = r.token; store.set("hr_draft", null); history.replaceState(null, "", "#u=" + token);
    let cvFail = false;
    if (cv) { const up = await sb.storage.from("hr-cv").upload(r.cv_key, cv, { contentType: type }); cvFail = !!up.error; }
    F = await api("hr_form", { tok: token }); done(cvFail);
  } catch (e) { err(e.message); } finally { if (b.isConnected) { b.disabled = false; b.textContent = me ? "حفظ التحديث" : "أرسل طلبي"; } }
}
function done(cvFail) {
  const me = F.me, my = baseUrl + "#u=" + token, pub = baseUrl + "?r=" + me.ref_code;
  $("#hTitle").innerHTML = "وصلنا <b>ملفك</b>"; $("#hText").textContent = "إدارة التوظيف تشوفه الآن مع كل طلبات الفروع.";
  $("#main").innerHTML = `<div class="card"><div class="meter"><p><span>اكتمال ملفك</span><span class="num">${me.score}%</span></p><div class="bar"><i style="width:${me.score}%"></i></div></div><div class="pad stack">
    ${cvFail ? `<div class="banner">بياناتك محفوظة، لكن السيرة الذاتية لم تُرفع. افتح «تعديل ملفي» وحاول مرة أخرى.</div>` : ""}
    ${!me.phone_ok && F.whatsapp ? `<h2 class="sec">أكّد رقمك الآن<small>الأرقام المؤكدة تظهر قبل غيرها. أرسل الرمز من نفس الرقم الذي سجلت به.</small></h2><a class="btn primary big" target="_blank" rel="noopener" href="${waLink(F.whatsapp, "تأكيد رقمي في كودو. الرمز: " + me.wa_code)}">إرسال الرمز ${esc(me.wa_code)} عبر واتساب</a>` : ""}
    <h2 class="sec">تعرف أحد يبحث عن عمل؟<small>أرسل له الرابط. اسمك يظهر عندنا كمن رشّحه.</small></h2><button class="btn big" id="sh">مشاركة الرابط</button>
    <h2 class="sec">رابطك الخاص<small>احفظه لتعديل بياناتك لاحقاً، ولا ترسله لأحد.</small></h2><div class="toolbar"><button class="btn" id="cp">نسخ رابطي الخاص</button><button class="btn" id="ed">تعديل ملفي</button></div>
  </div></div>`;
  scrollTo(0, 0);
  $("#sh").onclick = () => share("كودو يستقبل طلبات العمل. سجّل بياناتك من هنا:", pub);
  $("#cp").onclick = async () => { try { await navigator.clipboard.writeText(my); toast("نُسخ الرابط"); } catch { prompt("انسخ الرابط:", my); } };
  $("#ed").onclick = form;
}
load();
