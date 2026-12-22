// أدوات مشتركة بين صفحة الإدارة ونموذج الباحثين عن عمل
const $ = (s, r = document) => r.querySelector(s), $$ = (s, r = document) => [...r.querySelectorAll(s)];
const esc = v => String(v ?? "").replace(/[&<>"']/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;" })[c]);
const latin = v => String(v ?? "").replace(/[٠-٩]/g, c => c.charCodeAt(0) - 1632).replace(/[۰-۹]/g, c => c.charCodeAt(0) - 1776);
// أرقام لاتينية دائماً أثناء الكتابة
document.addEventListener("input", e => {
  const t = e.target;
  if (t.matches("input[type=text],input[type=tel],input[type=search],input:not([type]),textarea") && /[٠-٩۰-۹]/.test(t.value)) { const p = t.selectionStart; t.value = latin(t.value); t.setSelectionRange(p, p); }
}, true);
if (!HR_CONFIG.url) { $("#main").innerHTML = '<div class="empty"><strong>لم تُربط قاعدة البيانات بعد</strong></div>'; throw new Error("HR_CONFIG"); }
const sb = window.supabase.createClient(HR_CONFIG.url, HR_CONFIG.key);
async function api(fn, args) {
  const { data, error } = await sb.rpc(fn, args);
  if (error) throw new Error(/fetch|network/i.test(error.message) ? "لا يوجد اتصال، حاول مرة أخرى" : error.message);
  return data;
}

const DIAL = "LY218 EG20 TN216 DZ213 MA212 SD249 SY963 PS970 JO962 LB961 IQ964 SA966 AE971 QA974 KW965 BH973 OM968 YE967 TR90 MR222 NE227 TD235 ML223 NG234 GH233 SN221 CM237 CI225 BF226 GM220 GN224 GW245 SL232 LR231 TG228 BJ229 ET251 ER291 SO252 DJ253 KE254 UG256 TZ255 RW250 BI257 SS211 CF236 CG242 CD243 GA241 GQ240 AO244 ZM260 ZW263 MZ258 MW265 MG261 NA264 BW267 ZA27 LS266 SZ268 MU230 SC248 KM269 CV238 ST239 BD880 IN91 PK92 AF93 LK94 NP977 BT975 MV960 PH63 ID62 MY60 SG65 TH66 VN84 MM95 KH855 LA856 CN86 HK852 MO853 TW886 JP81 KR82 KP850 MN976 IR98 KZ7 RU7 UZ998 TJ992 KG996 TM993 AZ994 AM374 GE995 UA380 BY375 MD373 GB44 IE353 FR33 DE49 IT39 ES34 PT351 NL31 BE32 LU352 CH41 AT43 MT356 GR30 CY357 AL355 MK389 XK383 RS381 ME382 BA387 HR385 SI386 HU36 SK421 CZ420 PL48 RO40 BG359 SE46 NO47 DK45 FI358 IS354 EE372 LV371 LT370 MC377 AD376 SM378 LI423 US1 CA1 MX52 GT502 BZ501 SV503 HN504 NI505 CR506 PA507 CU53 HT509 DO1 JM1 TT1 BB1 BS1 CO57 VE58 EC593 PE51 BO591 CL56 AR54 UY598 PY595 BR55 GY592 SR597 AU61 NZ64 FJ679 PG675 SB677 VU678 WS685 TO676 KI686 TL670 BN673 IL972".split(" ").map(x => [x.slice(0, 2), x.slice(2)]);
const country = (() => { try { const d = new Intl.DisplayNames(["ar"], { type: "region" }); return c => d.of(c); } catch { return c => c; } })();
const flag = c => String.fromCodePoint(...[...c].map(x => 127397 + x.charCodeAt(0)));
function phoneInput(id, full = "") {
  const m = full && DIAL.filter(([, d]) => full.startsWith(d)).sort((a, b) => b[1].length - a[1].length)[0];
  return `<div class="phone" dir="ltr"><select id="${id}-cc" aria-label="الدولة">${DIAL.map(([c, d]) => `<option value="${c}" data-d="${d}" ${(m ? m[0] : "LY") === c ? "selected" : ""}>${flag(c)} +${d} ${esc(country(c))}</option>`).join("")}</select>
    <input id="${id}" type="tel" inputmode="tel" autocomplete="tel-national" placeholder="91 234 5678" value="${esc(m ? full.slice(m[1].length) : full)}" required></div>`;
}
// يرجع الرقم كاملاً مع مفتاح الدولة، أو "" لو كان خطأ
function phoneValue(id) {
  const raw = latin($("#" + id).value).trim(), d = $(`#${id}-cc`).selectedOptions[0].dataset.d;
  let n = raw.replace(/\D/g, "");
  if (/^(\+|00)/.test(raw)) n = n.replace(/^00/, "");
  else n = d + (d === "39" ? n : n.replace(/^0+/, ""));
  if (!/^[1-9]\d{6,14}$/.test(n) || (n.startsWith("218") && !/^2189\d{8}$/.test(n))) return "";
  return n;
}
const showPhone = p => `<span class="num" dir="ltr">+${esc(p)}</span>`;
const waLink = (phone, text) => `https://wa.me/${phone || ""}?text=${encodeURIComponent(text)}`;
function fieldInput(f, v, cls = "xf") {
  const a = `class="${cls}" data-key="${esc(f.key)}" ${f.required ? "required" : ""}`;
  if (f.key === "birth") return birthInput(v, cls, f.yearOnly);
  if (f.type === "select") return `<select ${a}><option value="">—</option>${[...new Set([...f.options, ...(v && !f.options.includes(v) ? [v] : [])])].map(o => `<option ${o === v ? "selected" : ""}>${esc(o)}</option>`).join("")}</select>`;
  return `<input ${a} type="${f.type === "date" ? "date" : "text"}" ${f.type === "number" ? 'inputmode="decimal"' : ""} maxlength="500" value="${esc(v)}">`;
}
// الميلاد: السنة فقط في نموذج الباحثين، ومعها يوم وشهر اختياريان في بطاقة الموظف. يُحفظ «1998» أو «1998-02-05»
const MONTHS = ["يناير", "فبراير", "مارس", "أبريل", "مايو", "يونيو", "يوليو", "أغسطس", "سبتمبر", "أكتوبر", "نوفمبر", "ديسمبر"];
function birthInput(v, cls, yearOnly) {
  const [y, m, d] = /^\d{4}(-\d\d-\d\d)?$/.test(v || "") ? v.split("-").map(Number) : [], top = new Date().getFullYear() - 15, Y = Array.from({ length: 65 }, (_, i) => top - i);
  if (y && !Y.includes(y)) Y.unshift(y);
  // إن كان عند HR تاريخ كامل لنفس السنة فلا يضيع عند تعديل الباحث لملفه
  if (yearOnly) return `<select class="${cls}" data-key="birth"><option value="">— اختر السنة —</option>${Y.map(n => `<option value="${n === y ? esc(v) : n}" ${n === y ? "selected" : ""}>${n}</option>`).join("")}</select>`;
  const sel = (k, t, L, cur) => `<select class="bd" data-b="${k}" aria-label="${t} الميلاد"><option value="">${t}</option>${L.map(([n, x]) => `<option value="${n}" ${n === cur ? "selected" : ""}>${x}</option>`).join("")}</select>`;
  return `<span class="bdate"><input type="hidden" class="${cls}" data-key="birth" value="${y ? esc(v) : ""}">${sel("d", "يوم", Array.from({ length: 31 }, (_, i) => [i + 1, i + 1]), d)}${sel("m", "شهر", MONTHS.map((x, i) => [i + 1, `${i + 1} ${x}`]), m)}${sel("y", "سنة", Y.map(n => [n, n]), y)}</span>`;
}
document.addEventListener("change", e => {
  if (!e.target.matches?.(".bd")) return;
  const box = e.target.closest(".bdate"), g = k => box.querySelector(`[data-b=${k}]`), pad = n => String(n).padStart(2, "0"), d = +g("d").value, m = +g("m").value, y = +g("y").value;
  const all = d && m && y, only = y && !d && !m, bad = m && d > new Date(y || 2000, m, 0).getDate();
  box.querySelector("input").value = only ? String(y) : all && !bad ? `${y}-${pad(m)}-${pad(d)}` : "";
  g("d").setCustomValidity(bad ? "هذا اليوم غير موجود في الشهر المختار" : (d || m) && !all ? "أكمل اليوم والشهر والسنة، أو اختر السنة فقط" : "");
}, true);
const readFields = (root, cls = "xf") => Object.fromEntries($$("." + cls, root).map(i => [i.dataset.key, i.value.trim()]));
function toast(t) { const r = $("#toastRoot"); r.innerHTML = `<div class="toast" role="status">${esc(t)}</div>`; clearTimeout(toast.t); toast.t = setTimeout(() => r.innerHTML = "", 3500); }
async function share(text, url) {
  if (navigator.share) { try { await navigator.share({ text, url }); } catch { } return; }
  window.open(waLink("", text + "\n" + url), "_blank");
}
