// منظومة الموارد البشرية: صفحة الإدارة. كل الصلاحيات مفروضة في قاعدة البيانات، والواجهة تخفي فقط ما لا يخص الدور.
let B, view, S = {}, seq = 0;
const ROLE = { admin: "المدير", hr: "مدير HR", manager: "مدير الفرع", accountant: "محاسب الفرع", finance: "محاسب عام" };
const ST = { present: "حاضر", late: "متأخر", absent: "غائب", leave: "إجازة", off: "راحة" }, KIND = { monthly: "شهري", daily: "يومي" };
const RQ = { hire: "تعيين", terminate: "إبطال من القوة العمومية", pay: "تغيير مرتب", staff: "طلب موظفين" }, RS = { pending: ["قيد الانتظار", "warn"], approved: ["معتمد", "good"], rejected: ["مرفوض", "bad"], cancelled: ["ملغى", "neutral"] };
const I = { home: '<path d="M3 11l9-8 9 8v10H3z"/>', att: '<circle cx="12" cy="12" r="9"/><path d="M12 7v5l3 3"/>', staff: '<circle cx="9" cy="8" r="4"/><path d="M2 21c0-4 3-7 7-7s7 3 7 7M17 5a4 4 0 010 7M22 21c0-3-1-5-3-6"/>', req: '<path d="M5 3h14v18H5zM9 9h6M9 13h6"/>', pool: '<circle cx="11" cy="11" r="7"/><path d="M16 16l5 5"/>', pay: '<rect x="3" y="6" width="18" height="12" rx="2"/><circle cx="12" cy="12" r="3"/>', set: '<path d="M4 7h16M4 12h16M4 17h16"/>' };
const TABS = { home: "الرئيسية", att: "الحضور", staff: "العاملون", req: "الطلبات", pool: "الباحثون", pay: "المرتبات", set: "الإعدادات" };
const ALLOW = { admin: Object.keys(TABS), hr: Object.keys(TABS), manager: ["home", "att", "staff", "req"], accountant: ["home", "staff", "pay", "req"], finance: ["home", "staff", "pay", "req"] };
const isHR = () => ["admin", "hr"].includes(B.role), is = (...r) => r.includes(B.role);
const title = id => B.titles.find(t => t.id === id)?.name || "—", branch = id => B.branches.find(b => b.id === id)?.name || "—";
const money = n => `<span class="num">${Number(n || 0).toLocaleString("en-US", { maximumFractionDigits: 2 })}</span>`, date = d => d ? `<span class="num">${String(d).slice(0, 10).split("-").reverse().join("/")}</span>` : "—";
const payText = p => p ? `${money(p.amount)} د.ل ${KIND[p.kind]}` : "—", chip = (t, c = "neutral") => `<span class="chip ${c}">${esc(t)}</span>`;
const mini = s => `<span class="mini"><span class="bar"><i style="width:${+s}%"></i></span><span class="num">${+s}%</span></span>`;
const opts = (a, sel, all) => (all ? `<option value="">${all}</option>` : "") + a.map(([v, t]) => `<option value="${esc(v)}" ${String(v) === String(sel ?? "") ? "selected" : ""}>${esc(t)}</option>`).join("");
const titleOpts = (sel, all) => opts(B.titles.filter(t => t.active || t.id === sel).map(t => [t.id, t.name]), sel, all), branchOpts = (sel, all) => opts(B.branches.map(b => [b.id, b.name]), sel, all);
const norm = s => latin(s).toLowerCase().replace(/[ً-ْـ]/g, "").replace(/[أإآ]/g, "ا").replace(/ة/g, "ه").replace(/ى/g, "ي");
const head = (t, p, tools = "") => `<div class="view-head"><div><h2>${t}</h2>${p ? `<p>${p}</p>` : ""}</div><div class="toolbar noprint">${tools}</div></div>`;
const empty = (t, p = "") => `<div class="empty"><strong>${t}</strong>${p}</div>`;
const applyUrl = (ref, tok) => new URL("apply.html", location.href.split(/[?#]/)[0]).href + (ref ? "?r=" + ref : "") + (tok ? "#u=" + tok : "");

// ===== الدخول =====
function login() {
  B = null; document.body.classList.remove("authed"); $("#tabs").innerHTML = $("#mnav").innerHTML = $("#who").innerHTML = $("#panelRoot").innerHTML = "";
  $("#main").innerHTML = `<form class="login stack" id="lg"><h2>تسجيل الدخول</h2><label class="f">رقم الهاتف<input id="lp" type="tel" dir="ltr" autocomplete="username" placeholder="0912345678" required></label>
    <label class="f">كلمة المرور<input id="lw" type="password" dir="ltr" autocomplete="current-password" required></label><div class="err" id="le" role="alert"></div><button class="btn primary">دخول</button><button type="button" class="link" id="first">إعداد المنظومة لأول مرة</button></form>`;
  $("#first").onclick = () => panel("إنشاء حساب المدير الأول", `<label class="f">رمز الإعداد<input id="sk" type="text" dir="ltr" autocomplete="off" required></label><label class="f">الاسم<input id="mn" type="text" required></label><label class="f">رقم الهاتف الليبي<input id="mp" type="tel" dir="ltr" placeholder="0912345678" required></label><label class="f">كلمة المرور (8 أحرف على الأقل)<input id="mw" type="password" dir="ltr" minlength="8" autocomplete="new-password" required></label>`, "إنشاء", async () => { await members({ action: "bootstrap", code: val("sk"), full_name: val("mn"), phone: val("mp"), password: $("#mw").value }); return "أُنشئ الحساب، سجّل الدخول"; });
  $("#lg").onsubmit = async e => {
    e.preventDefault(); const p = latin($("#lp").value).replace(/\D/g, "").replace(/^(00)?218/, "").replace(/^0+/, "");
    if (!/^9\d{8}$/.test(p)) return $("#le").textContent = "اكتب رقم هاتف ليبي صحيح، مثل 0912345678";
    const { error } = await sb.auth.signInWithPassword({ email: p + "@phone.kodo.ly", password: $("#lw").value });
    if (error) $("#le").textContent = /invalid/i.test(error.message) ? "رقم الهاتف أو كلمة المرور غير صحيحة" : "تعذّر الدخول، حاول مرة أخرى"; else start();
  };
}
async function start() {
  try { B = await api("hr_boot"); } catch (e) { return $("#main").innerHTML = empty("تعذّر التحميل", `<p>${esc(e.message)}</p><button class="btn" onclick="location.reload()">إعادة المحاولة</button>`); }
  if (!B.role) { $("#main").innerHTML = empty("هذا الحساب ليس له صلاحية في منظومة الموظفين", '<p>راجع المدير.</p><button class="btn" data-a="logout">خروج</button>'); return; }
  S = { b: B.branch_id || B.branches[0]?.id, day: B.today, ym: B.today.slice(0, 7), fb: B.branch_id || "" };
  document.body.classList.add("authed");
  $("#who").innerHTML = `<span class="me"><b>${esc(B.name)}</b> <span class="role">${ROLE[B.role]}</span></span><button data-a="logout">خروج</button>`;
  const h = location.hash.slice(1); go(ALLOW[B.role].includes(h) ? h : "home");
}
function go(v) {
  view = v; history.replaceState(null, "", "#" + v); const T = ALLOW[B.role];
  $("#tabs").innerHTML = T.map(t => `<button data-go="${t}" aria-selected="${t === v}">${TABS[t]}</button>`).join("");
  const main = T.length > 5 ? T.slice(0, 4) : T, more = T.length > 5;
  $("#mnav").innerHTML = main.map(t => `<button data-go="${t}" ${t === v ? 'aria-current="page"' : ""}><svg viewBox="0 0 24 24">${I[t]}</svg><span>${TABS[t]}</span></button>`).join("") + (more ? `<button data-a="more" ${main.includes(v) ? "" : 'aria-current="page"'}><svg viewBox="0 0 24 24">${I.set}</svg><span>المزيد</span></button>` : "");
  $("#main").innerHTML = empty("جارٍ التحميل…"); render(); scrollTo(0, 0);
}
async function render() {
  if (!B) return;
  const n = ++seq, v = view;
  try { const h = await V[v](); if (n === seq) $("#main").innerHTML = h; } catch (e) { if (n === seq) $("#main").innerHTML = empty("تعذّر التحميل", `<p>${esc(e.message)}</p><button class="btn" data-a="refresh">إعادة المحاولة</button>`); }
  if (n === seq) V2[v]?.();
}

// ===== النافذة الجانبية =====
function panel(t, body, ok, onOk, extra = "") {
  $("#panelRoot").innerHTML = `<div class="scrim" data-a="close"></div><form class="panel" role="dialog" aria-label="${esc(t)}"><div class="panel-head"><h3>${esc(t)}</h3><button type="button" class="x" data-a="close" aria-label="إغلاق">×</button></div>
    <div class="panel-body">${body}<div class="err" id="pe" role="alert"></div></div><div class="panel-foot">${extra}<button type="button" class="btn" data-a="close">إغلاق</button>${ok ? `<button class="btn primary">${ok}</button>` : ""}</div></form>`;
  const f = $("#panelRoot form");
  f.onsubmit = async e => { e.preventDefault(); if (!onOk) return; const b = $(".panel-foot .primary", f); b.disabled = true; $("#pe").textContent = ""; try { const m = await onOk(f); close(); toast(typeof m === "string" ? m : "حُفظ"); render(); } catch (x) { if (f.isConnected) { $("#pe").textContent = x.message; b.disabled = false; } } };
  return f;
}
const close = () => { $("#panelRoot").innerHTML = ""; };
const need = (c, m) => { if (!c) throw new Error(m); }, val = id => $("#" + id).value.trim();
// زر حساس: الضغطة الأولى تطلب التأكيد
function sure(b) { if (b.dataset.sure) return true; b.dataset.sure = 1; const t = b.textContent; b.textContent = "اضغط مرة أخرى للتأكيد"; b.classList.add("confirm-btn"); setTimeout(() => { if (b.isConnected) { delete b.dataset.sure; b.textContent = t; b.classList.remove("confirm-btn"); } }, 4000); return false; }

// ===== الشاشات =====
const V = {
  async home() {
    const h = await api("hr_home"), sum = k => h.branches.reduce((a, b) => a + b[k], 0);
    return head("الرئيسية", "حضور اليوم وما ينتظر قرارك.", isHR() ? `<button class="btn primary" data-a="sharePub">مشاركة رابط التوظيف</button>` : "") + `<div class="tiles">
      <div class="tile"><div class="k">العاملون</div><div class="v num">${sum("staff")}</div></div><div class="tile"><div class="k">على رأس العمل اليوم</div><div class="v num">${sum("present") + sum("late")}</div><div class="s">منهم ${sum("late")} متأخر</div></div>
      <div class="tile"><div class="k">طلبات قيد الانتظار</div><div class="v num">${h.pending}</div><button class="link" data-go="req">عرض الطلبات</button></div>
      ${h.pool != null ? `<div class="tile"><div class="k">باحثون عن عمل</div><div class="v num">${h.pool}</div><button class="link" data-go="pool">${h.pool_new} لم يُراجع بعد</button></div>` : ""}</div>
      <div class="bcards">${h.branches.map(b => `<div class="bcard"><div class="t"><b>${esc(b.name)}</b>${b.staff && !b.missing ? chip("سُجّل الحضور", "good") : b.staff ? chip(b.missing + " لم يُسجّل", "warn") : ""}</div>
        <div class="r"><span>العاملون</span><span class="num">${b.staff}</span></div><div class="r"><span>حاضر</span><span class="num">${b.present + b.late}</span></div><div class="r"><span>غائب</span><span class="num">${b.absent}</span></div><div class="r"><span>إجازة أو راحة</span><span class="num">${b.away}</span></div></div>`).join("")}</div>`;
  },
  async staff() {
    S.staff = await api("hr_roster", { b: S.fb || null });
    return head("العاملون", "القوة العمومية في الفروع. أي تعيين أو إبطال يعتمده HR.", `<button class="btn primary" data-a="hire">إضافة موظف</button>`)
      + `<div class="ctx">${B.branches.length > 1 ? `<label>الفرع<select data-f="fb">${branchOpts(S.fb, "كل الفروع")}</select></label>` : ""}<label>بحث<input type="search" id="q" placeholder="الاسم أو الهاتف" value="${esc(S.q)}"></label></div><div id="list"></div>`;
  },
  async att() {
    const [d, boot] = await Promise.all([api("hr_day", { b: S.b, d: S.day }), api("hr_boot")]); S.att = d; B = boot; // الخصومات قد يغيّرها HR في أي لحظة
    const can = d.can && !d.locked, left = d.rows.filter(r => !r.status).length, rules = B.rules.filter(r => r.active && r.value > 0);
    return head("الحضور والانصراف", "يُحفظ كل اختيار مباشرة.", can && left ? `<button class="btn primary" data-a="allIn">تسجيل الباقي حاضر (${left})</button>` : "")
      + `<div class="ctx">${B.branches.length > 1 ? `<label>الفرع<select data-f="b">${branchOpts(S.b)}</select></label>` : ""}<label>اليوم<input type="date" data-f="day" max="${B.today}" value="${S.day}"></label></div>`
      + (d.locked ? `<div class="banner info">مرتبات هذا الشهر معتمدة، والحضور مقفل.</div>` : !d.can ? `<div class="banner info">انتهت مدة تعديل هذا اليوم. للتصحيح راجع HR.</div>` : "")
      + (can && !rules.length ? `<div class="banner">لائحة الخصومات فارغة. ${isHR() ? "ضع القيم وفعّلها من الإعدادات." : "بانتظار أن يضع HR القيم."}</div>` : "")
      + `<div class="card">${d.rows.map(r => `<div class="att" data-j="${r.job_id}"><div><b>${esc(r.name)}</b><div class="sub">${esc(title(r.title_id))}</div></div>
        <div class="st">${Object.entries(ST).map(([k, t]) => `<button data-a="st" data-s="${k}" class="${r.status === k ? "on " + k : ""}" aria-pressed="${r.status === k}" ${can ? "" : "disabled"}>${t}</button>`).join("")}</div>
        <div class="tm">${["present", "late"].includes(r.status) ? `<label>دخول <input type="time" data-t="t_in" value="${r.t_in || ""}" ${can ? "" : "disabled"}></label><label>خروج <input type="time" data-t="t_out" value="${r.t_out || ""}" ${can ? "" : "disabled"}></label>${can && !r.t_out && S.day === B.today ? `<button class="btn small" data-a="out">انصراف الآن</button>` : ""}` : ""}</div>
        <div class="ded">${r.entries.map(e => `<span class="chip bad">${esc(e.name)}: ${money(e.amount)} د.ل${e.note ? " · " + esc(e.note) : ""}${can ? `<button data-a="void" data-id="${e.id}" aria-label="إلغاء الخصم">×</button>` : ""}</span>`).join("")}${can && rules.length ? `<button class="btn small" data-a="ded">خصم</button>` : ""}</div></div>`).join("") || empty("لا يوجد عاملون في هذا الفرع", "<p>أضف العاملين من شاشة «العاملون».</p>")}</div>`;
  },
  async req() {
    const L = S.req = await api("hr_requests_list"), pend = L.filter(r => r.status === "pending"), old = L.filter(r => r.status !== "pending");
    const row = r => { const p = r.payload, w = r.status === "pending"; return `<div class="rq" data-id="${r.id}"><div class="top2"><div><b>${RQ[r.kind]}</b> · ${esc(r.branch)}</div>${chip(...RS[r.status])}</div>
      <div>${r.kind === "staff" ? `${esc(title(r.title_id))} · العدد <b class="num">${+p.count}</b>` : `<button class="link" data-a="person" data-id="${r.person_id}">${esc(r.name)}</button> · ${esc(title(r.title_id))}`}
      ${r.kind === "hire" ? ` · ${payText(p)} · من ${date(p.start)}` : r.kind === "pay" ? ` · من ${payText(r.pay)} إلى <b>${payText(p)}</b> ابتداءً من ${date(p.from)}` : r.kind === "terminate" ? ` · آخر يوم ${date(p.date)}<br>السبب: ${esc(p.reason)}` : ""}</div>
      ${r.kind === "hire" && p.typed_name && norm(p.typed_name).replace(/\s/g, "") !== norm(r.name).replace(/\s/g, "") ? `<div class="banner">الرقم مسجل من قبل باسم «${esc(r.name)}»، والفرع كتب «${esc(p.typed_name)}». تأكد قبل الاعتماد.</div>` : ""}
      ${r.note ? `<div class="sub">ملاحظة: ${esc(r.note)}</div>` : ""}<div class="sub">${esc(r.by)} · ${date(r.at)}${r.decided_by && !w ? ` · القرار: ${esc(r.decided_by)}` : ""}${r.decided_note ? " · " + esc(r.decided_note) : ""}</div>
      ${(r.candidates || []).map(c => `<div class="cand" data-p="${c.person_id}"><div><button class="link" data-a="person" data-id="${c.person_id}">${esc(c.name)}</button> ${c.phone_ok ? chip("رقم مؤكد", "good") : ""}<div class="sub">${esc([title(c.title_id), c.extra.exp, c.extra.city].filter(Boolean).join(" · "))}${c.note ? " · " + esc(c.note) : ""}</div></div><div class="toolbar">${chip(...{ proposed: ["بانتظار مدير الفرع", "warn"], accepted: ["وافق مدير الفرع", "good"], rejected: ["غير مناسب", "bad"], hired: ["عُيّن", "good"] }[c.status])}
        ${w && is("manager", "admin") && c.status === "proposed" ? `<button class="btn small primary" data-a="ans" data-ok="1">مناسب</button><button class="btn small" data-a="ans">غير مناسب</button>` : ""}${w && isHR() && c.status === "accepted" ? `<button class="btn small primary" data-a="hireCand">تعيين</button>` : ""}</div></div>`).join("")}
      ${w ? `<div class="toolbar">${isHR() ? (r.kind === "staff" ? `<button class="btn small primary" data-a="find">ترشيح من القائمة</button><button class="btn small" data-a="dec">إغلاق الطلب</button>` : `<button class="btn small primary" data-a="ok">اعتماد</button><button class="btn small danger" data-a="dec">رفض</button>`) : r.mine ? `<button class="btn small" data-a="cancel">إلغاء الطلب</button>` : ""}</div>` : ""}</div>`; };
    return head("الطلبات", "التعيين والإبطال وتغيير المرتب وطلبات الموظفين.", is("manager", "admin", "hr") ? `<button class="btn primary" data-a="staffReq">طلب موظف من HR</button>` : "")
      + (isHR() && pend.filter(r => r.kind === "hire").length > 1 ? `<div class="toolbar" style="margin-bottom:14px"><button class="btn" data-a="okAll">اعتماد كل طلبات التعيين (${pend.filter(r => r.kind === "hire").length})</button></div>` : "")
      + `<div class="card"><h3>قيد الانتظار</h3>${pend.map(row).join("") || empty("لا توجد طلبات")}</div>${old.length ? `<div class="card"><h3>السابقة</h3>${old.map(row).join("")}</div>` : ""}`;
  },
  async pool() {
    const show = S.pshow || "open", rq = S.forReq; S.pool = await api("hr_pool", { title: +S.pt || null, show });
    return head("الباحثون عن عمل", "المسجلون من الرابط، ومن أُبطلوا من الفروع. الرقم المؤكد ثم الملف الأكمل أولاً.", `<button class="btn primary" data-a="sharePub">مشاركة الرابط</button><button class="btn" data-a="refs">من رشّح أكثر</button>`)
      + (rq ? `<div class="banner info">ترشيح لطلب ${esc(rq.branch)}: ${esc(title(rq.title_id))} <button class="btn small" data-a="endReq">إنهاء الترشيح</button></div>` : "")
      + `<div class="ctx"><label>الوظيفة<select data-f="pt">${titleOpts(+S.pt, "كل الوظائف")}</select></label><label>عرض<select data-f="pshow">${opts([["open", "المتاحون"], ["blocked", "الموقوفون عن التوظيف"], ["hidden", "المخفيون"]], show)}</select></label><label>بحث<input type="search" id="q" placeholder="الاسم، الهاتف، المدينة، رمز التأكيد" value="${esc(S.q)}"></label></div><div id="list"></div>`;
  },
  async pay() {
    const p = S.pay = await api("hr_payroll", { b: S.b, m: S.ym }), R = p.rows, sum = k => R.reduce((a, r) => a + Number(r[k] || 0), 0), miss = sum("missing"), edit = is("accountant", "finance", "admin");
    return head("المرتبات", "الشهري: ينقص أجر يوم عن كل غياب. اليومي: يُحسب عن أيام الحضور فقط.", `<button class="btn" data-a="csv">تنزيل Excel</button><button class="btn" data-a="print">طباعة</button>`)
      + `<div class="ctx">${B.branches.length > 1 ? `<label>الفرع<select data-f="b">${branchOpts(S.b)}</select></label>` : ""}<label>الشهر<input type="month" data-f="ym" max="${B.today.slice(0, 7)}" value="${S.ym}"></label></div>
      <h3>${esc(branch(S.b))} · <span class="num">${S.ym.split("-").reverse().join("/")}</span> ${p.closed ? chip("معتمد ومقفل", "good") : chip(p.can_close ? "غير معتمد" : "الشهر جارٍ، محسوب حتى اليوم", "warn")}</h3>
      ${p.closed ? "" : miss ? `<div class="banner">${miss} يوم بدون تسجيل حضور. تُحسب للشهري كأيام عمل، ولا تُحسب لليومي.</div>` : ""}
      <div class="tbl-wrap"><table><thead><tr><th>الاسم</th><th>الأجر</th><th class="n">حضور</th><th class="n">غياب</th><th class="n">المستحق</th><th class="n">مكافآت</th><th class="n">خصومات</th><th class="n">سلف ودفعات</th><th class="n">الصافي</th><th class="noprint"></th></tr></thead>
      <tbody>${R.map((r, i) => `<tr><td><button class="link" data-a="slip" data-i="${i}">${esc(r.name)}</button><div class="sub">${esc(r.title)}${r.end ? " · انتهى " + date(r.end) : ""}</div></td><td>${payText({ kind: r.kind, amount: r.rate })}</td><td class="n">${r.worked}${r.missing && !p.closed ? `<div class="sub">${r.missing} غير مسجل</div>` : ""}</td><td class="n">${r.absent}</td><td class="n">${money(r.earned)}</td><td class="n">${money(r.bonus)}</td><td class="n">${money(r.deductions)}</td><td class="n">${money(r.advances)}</td><td class="n"><b>${money(r.net)}</b></td>
        <td class="noprint">${p.closed ? (r.paid_at ? chip("صُرف", "good") : r.net > 0 && edit ? `<button class="btn small primary" data-a="paid" data-i="${i}">صرف</button>` : r.net < 0 ? chip("مرحّل", "warn") : "") : `<button class="btn small" data-a="entry" data-i="${i}">${edit ? "سلفة" : "مكافأة"}</button>`}</td></tr>`).join("") || `<tr><td colspan="10">${empty("لا يوجد عاملون في هذا الشهر")}</td></tr>`}</tbody>
      ${R.length ? `<tfoot><tr><td colspan="4">المجموع</td>${["earned", "bonus", "deductions", "advances", "net"].map(k => `<td class="n">${money(sum(k))}</td>`).join("")}<td class="noprint"></td></tr></tfoot>` : ""}</table></div>
      <div class="toolbar noprint" style="margin-top:14px">${!p.closed && p.can_close && edit && R.length ? `<button class="btn primary" data-a="closeM">اعتماد مرتبات الشهر</button>` : ""}${p.closed && isHR() ? `<button class="btn warn" data-a="openM">إعادة فتح الشهر</button>` : ""}</div>`;
  },
  async set() {
    B = await api("hr_boot"); const s = B.settings, off = x => x.active ? "" : " " + chip("موقوف");
    const table = (t, k, hd, rows) => `<div class="card"><h3>${t}<button class="btn small primary" data-a="cfg" data-k="${k}">إضافة</button></h3><div class="tbl-wrap"><table><thead><tr>${hd.map(h => `<th>${h}</th>`).join("")}<th></th></tr></thead><tbody>${rows}</tbody></table></div></div>`, ed = (k, i) => `<td><button class="btn small" data-a="cfg" data-k="${k}" data-id="${i}">تعديل</button></td>`;
    return head("الإعدادات", "كل تغيير هنا يظهر مباشرة في البطاقات والنموذج.") + table("لائحة الخصومات", "rule", ["البند", "القيمة"], B.rules.map(r => `<tr><td>${esc(r.name)}${off(r)}</td><td>${r.kind === "amount" ? money(r.value) + " د.ل" : money(r.value) + " من أجر اليوم"}</td>${ed("rule", r.id)}</tr>`).join(""))
      + table("حقول بطاقة الموظف ونموذج الباحثين", "field", ["الحقل", "بطاقة الموظف", "نموذج الباحثين"], B.fields.map(f => `<tr><td>${esc(f.label)}${off(f)}</td><td>${f.on_card ? "نعم" : "—"}</td><td>${f.on_form ? (f.required ? "إجباري" : "نعم") : "—"}</td>${ed("field", f.id)}</tr>`).join(""))
      + table("الوظائف", "title", ["الوظيفة"], B.titles.map(t => `<tr><td>${esc(t.name)}${off(t)}</td>${ed("title", t.id)}</tr>`).join(""))
      + `<div class="card"><h3>عام</h3><form class="pad stack" id="gen"><div class="f"><label class="f" for="wa">واتساب HR لتأكيد أرقام الباحثين</label>${phoneInput("wa", s.whatsapp)}<div class="sub">بدون هذا الرقم لا تظهر خطوة تأكيد الهاتف.</div></div><label class="f">كم يوم للخلف يستطيع مدير الفرع تعديل الحضور والخصم<input id="ed" type="number" min="0" max="31" value="${s.edit_days}"></label><label class="f">جملة الترحيب في صفحة التوظيف (اختياري)<textarea id="intro" maxlength="400" rows="2">${esc(s.intro)}</textarea></label><div class="err" id="ge"></div><button class="btn primary">حفظ</button></form></div>`
      + table("الفروع", "branch", ["الفرع"], B.all_branches.map(b => `<tr><td>${esc(b.name)}${off(b)}</td>${ed("branch", b.id)}</tr>`).join(""))
      + (B.members ? `<div class="card"><h3>الحسابات<button class="btn small primary" data-a="mem">إضافة</button></h3>${B.members.map(m => `<div class="alert-row"><b>${esc(m.full_name)}</b><span class="num">0${esc(m.phone)}</span><span>${ROLE[m.role]}${m.branch_id ? " · " + esc(B.all_branches.find(b => b.id === m.branch_id)?.name) : ""}</span>${m.active ? chip("نشط", "good") : chip("موقوف")}<button class="btn small" data-a="mem" data-id="${m.user_id}">تعديل</button><button class="btn small" data-a="memPass" data-id="${m.user_id}">كلمة مرور جديدة</button><button class="btn small" data-a="memTog" data-id="${m.user_id}">${m.active ? "إيقاف" : "تفعيل"}</button></div>`).join("")}</div>` : "");
  }
};
const V2 = {
  staff() {
    const q = norm(S.q || ""), L = S.staff.filter(r => !q || norm(r.name + " " + r.phone).includes(q.replace(/^0/, "")));
    $("#list").innerHTML = L.length ? `<div class="tbl-wrap"><table><thead><tr><th>الاسم</th><th>الوظيفة</th>${S.fb ? "" : "<th>الفرع</th>"}<th>المرتب</th><th class="hide-s">الهاتف</th><th class="hide-s">المباشرة</th></tr></thead><tbody>${L.map(r => `<tr><td><button class="link" data-a="person" data-id="${r.person_id}">${esc(r.name)}</button> ${r.status === "pending" ? chip("بانتظار اعتماد HR", "warn") : ""}${r.ending ? chip("طلب إبطال", "bad") : ""}${r.paying ? chip("طلب تغيير مرتب", "warn") : ""}</td><td>${esc(title(r.title_id))}</td>${S.fb ? "" : `<td>${esc(branch(r.branch_id))}</td>`}<td>${payText(r.pay)}</td><td class="hide-s">${showPhone(r.phone)}</td><td class="hide-s">${date(r.start)}</td></tr>`).join("")}</tbody></table></div><p class="sub">العدد: <span class="num">${L.length}</span></p>` : `<div class="card">${empty(S.staff.length ? "لا نتائج للبحث" : "لا يوجد عاملون بعد", S.staff.length ? "" : "<p>ابدأ بإضافة أول موظف.</p>")}</div>`;
  },
  pool() {
    const q = norm(S.q || ""), L = S.pool.filter(p => !q || norm([p.name, p.phone, p.wa_code, ...Object.values(p.extra)].join(" ")).includes(q.replace(/^0(?=9)/, "")));
    $("#list").innerHTML = L.length ? `<div class="tbl-wrap"><table><thead><tr><th>الاسم</th><th>الوظيفة</th><th>الخبرة والمدينة</th><th>اكتمال الملف</th><th>المصداقية</th>${S.forReq ? "<th></th>" : ""}</tr></thead><tbody>${L.map(p => `<tr><td><button class="link" data-a="person" data-id="${p.id}">${esc(p.name)}</button>${p.reviewed || p.source !== "form" ? "" : '<span class="dot-n">جديد</span>'}<div class="sub">${showPhone(p.phone)}${p.last ? `<br>موظف سابق في ${esc(p.last.branch)}: ${esc(p.last.reason)}` : ""}</div></td><td>${esc(title(p.title_id))}</td><td>${esc([p.extra.exp, p.extra.city].filter(Boolean).join(" · ") || "—")}</td><td>${mini(p.score)}${p.cv ? " " + chip("CV", "info") : ""}</td>
      <td>${p.phone_ok ? chip("رقم مؤكد", "good") : chip("رقم غير مؤكد", "warn")} ${p.dup_nid ? chip("وثيقة مكررة", "bad") : ""}${p.dup_name ? chip("اسم مكرر", "bad") : ""}${p.dup_dev ? chip("عدة ملفات من جهاز واحد", "bad") : ""}</td>${S.forReq ? `<td>${S.forReq.candidates.some(c => c.person_id === p.id) ? chip("مرشّح", "good") : `<button class="btn small primary" data-a="prop" data-id="${p.id}">ترشيح</button>`}</td>` : ""}</tr>`).join("")}</tbody></table></div><p class="sub">العدد: <span class="num">${L.length}</span></p>` : `<div class="card">${empty("لا توجد نتائج", "<p>شارك الرابط ليصل للباحثين عن عمل.</p>")}</div>`;
  },
  set() {
    $("#gen").onsubmit = async e => { e.preventDefault(); try { const w = val("wa") ? phoneValue("wa") : ""; need(!val("wa") || w, "رقم الواتساب غير صحيح"); await api("hr_config", { what: "settings", r: { whatsapp: w, edit_days: +val("ed"), intro: val("intro") } }); toast("حُفظ"); } catch (x) { $("#ge").textContent = x.message; } };
    $("#wa").required = false;
  }
};

// ===== النماذج =====
const payInputs = (p = {}) => `<div class="grid2"><label class="f">نوع المرتب<select id="pk">${opts(Object.entries(KIND), p.kind || "monthly")}</select></label><label class="f">القيمة (د.ل)<input id="pa" type="text" inputmode="decimal" dir="ltr" value="${esc(p.amount)}" required></label></div>`;
const readPay = () => { const a = Number(val("pa").replace("٫", ".").replace(/,/g, "")); need(a > 0, "اكتب قيمة المرتب"); return { kind: val("pk"), amount: a }; };
const askHR = () => isHR() ? "حفظ واعتماد" : "إرسال إلى HR للاعتماد", sent = () => isHR() ? "تم الاعتماد" : "أُرسل الطلب إلى HR";
function hirePanel(c, rq) {
  panel(c ? "تعيين " + c.name : "إضافة موظف", `${c ? "" : `<label class="f">الاسم الكامل<input id="hn" type="text" maxlength="80" required></label><div class="f"><label class="f" for="hp">رقم الهاتف</label>${phoneInput("hp")}</div>`}
    <div class="grid2"><label class="f">الفرع<select id="hb" ${B.branch_id || rq ? "disabled" : ""}>${branchOpts(rq?.branch_id || S.fb || S.b)}</select></label><label class="f">الوظيفة<select id="ht" required>${titleOpts(rq?.title_id || c?.title_id, "— اختر —")}</select></label></div>${payInputs()}
    <label class="f">تاريخ المباشرة<input id="hs" type="date" value="${B.today}" required></label>${c ? "" : B.fields.filter(f => f.active && f.on_card).map(f => `<label class="f">${esc(f.label)}${fieldInput({ ...f, required: false })}</label>`).join("")}`, askHR(), async f => {
    const phone = c ? null : phoneValue("hp"); need(c || phone, "رقم الهاتف غير صحيح");
    await api("hr_request", { k: "hire", p: { branch_id: val("hb"), title_id: +val("ht"), start: val("hs"), ...readPay(), ...(c ? { person_id: c.id, name: c.name } : { name: val("hn"), phone, extra: readFields(f) }), ...(rq ? { request_id: rq.id } : {}) } }); return sent();
  });
}
async function personPanel(id) {
  const p = await api("hr_person", { pid: id }), j = p.jobs.find(x => ["active", "pending"].includes(x.status)), h = isHR(), can = h || (j && !is("x")), F = B.fields.filter(f => f.active && (f.on_card || (h && f.on_form)));
  if (h && !p.reviewed && p.source === "form") api("hr_flag", { pid: id, act: "reviewed" }).catch(() => { });
  const f = panel(p.name, `<div class="toolbar">${j ? chip(j.status === "active" ? "على رأس العمل" : "بانتظار الاعتماد", j.status === "active" ? "good" : "warn") : chip("باحث عن عمل", "info")}${p.phone_ok ? chip("رقم مؤكد", "good") : chip("رقم غير مؤكد", "warn")}${p.blocked ? chip("موقوف عن التوظيف", "bad") : ""}${p.hidden ? chip("مخفي") : ""} ${mini(p.score)}</div>
    ${p.blocked ? `<div class="banner bad">سبب الإيقاف: ${esc(p.blocked)}</div>` : ""}
    <div class="toolbar"><a class="btn small" target="_blank" rel="noopener" href="${waLink(p.phone, "السلام عليكم " + p.name.split(" ")[0] + "، معك كودو.")}">واتساب</a><a class="btn small" href="tel:+${esc(p.phone)}">اتصال</a>${p.cv ? `<button type="button" class="btn small" data-a="cv" data-k="${p.cv}">السيرة الذاتية</button>` : ""}<button type="button" class="btn small" data-a="refShare" data-r="${p.ref_code}">رابط توظيف باسمه (${p.refs})</button></div>
    ${h ? `<div class="grid2"><label class="f">الاسم<input id="en" type="text" value="${esc(p.name)}" required></label><label class="f">الوظيفة<select id="et">${titleOpts(j?.title_id || p.title_id)}</select></label></div><div class="f"><label class="f" for="ep">الهاتف</label>${phoneInput("ep", p.phone)}</div>` : `<div class="kv"><div><span>الهاتف</span>${showPhone(p.phone)}</div><div><span>الوظيفة</span>${esc(title(j?.title_id || p.title_id))}</div></div>`}
    ${can ? `<div class="grid2">${F.map(x => `<label class="f">${esc(x.label)}${fieldInput({ ...x, required: false }, p.extra[x.key])}</label>`).join("")}</div>` : `<div class="kv">${B.fields.filter(x => x.active && p.extra[x.key] && x.on_form).map(x => `<div><span>${esc(x.label)}</span>${esc(p.extra[x.key])}</div>`).join("")}</div>`}
    ${h ? `<label class="f">ملاحظة خاصة بـ HR<textarea id="eh" rows="2">${esc(p.hr_note)}</textarea></label>` : ""}
    ${p.jobs.length ? `<div><b>سجل العمل</b>${p.jobs.map(x => `<div class="alert-row" style="padding-inline:0"><span>${esc(x.branch)} · ${esc(title(x.title_id))}<br><span class="sub">${date(x.start)}${x.end ? " إلى " + date(x.end) : ""}${x.reason ? " · " + esc(x.reason) : ""}</span>${x.pay.map(y => `<br><span class="sub">${payText(y)} منذ ${date(y.from_date)}</span>`).join("")}</span></div>`).join("")}</div>` : ""}
    ${h && p.ref_name ? `<div class="sub">رشّحه: ${esc(p.ref_name)}</div>` : ""}
    <div class="toolbar">${j?.status === "active" ? `<button type="button" class="btn small" data-x="pay">تغيير المرتب</button>${is("accountant", "finance") ? "" : `<button type="button" class="btn small danger" data-x="end">إبطال من القوة</button>`}` : ""}
    ${h ? `${j || p.blocked ? "" : `<button type="button" class="btn small primary" data-x="hire">تعيين</button>`}<button type="button" class="btn small" data-x="${p.phone_ok ? "phone_no" : "phone_ok"}">${p.phone_ok ? "إلغاء تأكيد الرقم" : "تأكيد الرقم (الرمز " + esc(p.wa_code) + ")"}</button><button type="button" class="btn small" data-x="link">إرسال رابط تعديل ملفه</button><button type="button" class="btn small" data-x="${p.blocked ? "unblock" : "block"}">${p.blocked ? "السماح بتوظيفه" : "إيقاف عن التوظيف"}</button>${j ? "" : `<button type="button" class="btn small" data-x="${p.hidden ? "unhide" : "hide"}">${p.hidden ? "إظهار" : "إخفاء"}</button>`}` : ""}</div>`,
    can ? "حفظ" : "", async f => { const ph = h ? phoneValue("ep") : ""; need(!h || ph, "رقم الهاتف غير صحيح"); await api("hr_save_person", { pid: id, p: { extra: readFields(f), ...(h ? { name: val("en"), phone: ph, title_id: +val("et") || null, hr_note: val("eh") } : {}) } }); });
  f.addEventListener("click", async e => {
    const x = e.target.closest("[data-x]")?.dataset.x; if (!x) return;
    if (x === "hire") return hirePanel(p);
    if (x === "link") return window.open(waLink(p.phone, "هذا رابطك الخاص لتعديل بياناتك في كودو، لا ترسله لأحد:\n" + applyUrl("", p.token)), "_blank");
    if (x === "pay") return panel("تغيير مرتب " + p.name, `<div class="sub">الحالي: ${payText(j.pay[0])}</div>${payInputs(j.pay[0])}<label class="f">يسري من<input id="pf" type="date" value="${B.today}" required></label><label class="f">السبب<input id="pn" type="text"></label>`, askHR(), async () => { await api("hr_request", { k: "pay", p: { job_id: j.id, from: val("pf"), ...readPay(), note: val("pn") } }); return sent(); });
    if (x === "end") return panel("إبطال " + p.name, `<div class="banner">بعد ${isHR() ? "الحفظ" : "اعتماد HR"} يخرج من قائمة الفرع وينتقل إلى قائمة الباحثين عن عمل.</div><label class="f">آخر يوم عمل<input id="xd" type="date" max="${B.today}" value="${B.today}" required></label><label class="f">السبب<input id="xr" type="text" required></label>`, askHR(), async () => { await api("hr_request", { k: "terminate", p: { job_id: j.id, date: val("xd"), reason: val("xr") } }); return sent(); });
    if (x === "block") return panel("إيقاف " + p.name + " عن التوظيف", `<label class="f">السبب (يظهر لـ HR فقط)<input id="xr" type="text" required></label>`, "إيقاف", () => api("hr_flag", { pid: id, act: "block", val: val("xr") }));
    try { await api("hr_flag", { pid: id, act: x }); toast("حُفظ"); await personPanel(id); render(); } catch (er) { toast(er.message); }
  });
}
function cfgPanel(k, id) {
  const x = { rule: B.rules, field: B.fields, title: B.titles, branch: B.all_branches }[k].find(r => String(r.id) === id) || { active: true, on_card: true, on_form: false, type: "text", kind: "amount", options: [] }, chk = (i, t, c) => `<label class="chk"><input type="checkbox" id="${i}" ${c ? "checked" : ""}> ${t}</label>`;
  const body = ["title", "branch"].includes(k) ? "" : k === "rule" ? `<div class="grid2"><label class="f">طريقة الحساب<select id="ck">${opts([["amount", "مبلغ ثابت (د.ل)"], ["days", "من أجر اليوم (0.5 = نصف يوم)"]], x.kind)}</select></label><label class="f">القيمة<input id="cv" type="text" inputmode="decimal" dir="ltr" value="${esc(x.value || "")}" required></label></div>`
    : `<label class="f">النوع<select id="ck">${opts([["text", "نص"], ["number", "رقم"], ["date", "تاريخ"], ["select", "قائمة خيارات"]], x.type)}</select></label><label class="f">الخيارات (كل خيار في سطر، للقائمة فقط)<textarea id="co" rows="4">${esc(x.options.join("\n"))}</textarea></label>${chk("c1", "يظهر في بطاقة الموظف", x.on_card)}${chk("c2", "يظهر في نموذج الباحثين عن عمل", x.on_form)}${chk("c3", "إجباري في نموذج الباحثين", x.required)}`;
  panel(id ? "تعديل" : "إضافة", `<label class="f">الاسم<input id="cn" type="text" maxlength="80" value="${esc(x.name || x.label)}" required></label>${body}${id ? chk("ca", "مفعّل", x.active || (k === "rule" && !x.value)) : ""}`, "حفظ", async () => {
    const r = { ...(k === "branch" ? { branch_id: id || null } : { id: id ? +id : null }), active: id ? $("#ca").checked : true };
    if (k === "field") Object.assign(r, { label: val("cn"), type: val("ck"), options: val("co").split("\n").map(s => s.trim()).filter(Boolean), on_card: $("#c1").checked, on_form: $("#c2").checked, required: $("#c3").checked }); else r.name = val("cn");
    if (k === "rule") { r.kind = val("ck"); r.value = Number(val("cv")); need(r.value > 0, "اكتب قيمة الخصم"); }
    await api("hr_config", { what: k, r }); B = await api("hr_boot");
  });
}
async function members(body) {
  const { data, error } = await sb.functions.invoke("hr-users", { body });
  if (error) { let m = "تعذّر التنفيذ"; try { m = (await error.context.json()).error || m; } catch { } throw new Error(m); }
  if (data?.error) throw new Error(data.error);
}
function csv() {
  // أول حرف = + - @ قد ينفَّذ كمعادلة في Excel، والأسماء تأتي من نموذج عام
  const c = v => typeof v === "number" ? v : `"${String(v ?? "").replace(/^([=+\-@\t\r])/, "'$1").replace(/"/g, '""')}"`;
  const H = ["الاسم", "الوظيفة", "النوع", "الأجر", "أيام الحضور", "تأخير", "غياب", "إجازة وراحة", "غير مسجل", "المستحق", "مكافآت", "خصومات", "سلف ودفعات", "الصافي", "صُرف"];
  const L = S.pay.rows.map(r => [r.name, r.title, KIND[r.kind], +r.rate, r.worked, r.late, r.absent, r.away, r.missing, +r.earned, +r.bonus, +r.deductions, +r.advances, +r.net, r.paid_at ? "نعم" : ""]);
  const a = document.createElement("a"); a.href = URL.createObjectURL(new Blob(["\ufeff" + [H, ...L].map(r => r.map(c).join(",")).join("\r\n")], { type: "text/csv;charset=utf-8" })); a.download = `مرتبات-${branch(S.b)}-${S.ym}.csv`; a.click(); setTimeout(() => URL.revokeObjectURL(a.href), 5000);
}
const setAtt = (j, o) => { const r = S.att.rows.find(x => x.job_id === j), n = { job_id: j, status: r.status, t_in: r.t_in, t_out: r.t_out, note: r.note, ...o }; return api("hr_set_day", { b: S.b, d: S.day, items: [n] }); };
const now = () => S.day === B.today ? new Date().toLocaleTimeString("en-GB", { timeZone: "Africa/Tripoli", hour: "2-digit", minute: "2-digit" }) : "";

// ===== الأزرار =====
const A = {
  logout: async () => { await sb.auth.signOut(); }, close, refresh: render, print: () => window.print(), csv,
  more: () => { const T = ALLOW[B.role]; $("#panelRoot").innerHTML = `<div class="scrim" data-a="close"></div><div class="sheet"><div class="sheet-grip"></div><div class="sheet-who"><b>${esc(B.name)}</b><span class="sub">${ROLE[B.role]}</span></div>${T.slice(4).map(t => `<button class="sheet-item" data-go="${t}"><svg viewBox="0 0 24 24">${I[t]}</svg>${TABS[t]}</button>`).join("")}<button class="sheet-item danger" data-a="logout">خروج</button></div>`; },
  hire: () => hirePanel(), person: b => personPanel(b.dataset.id),
  sharePub: () => share("كودو يستقبل طلبات العمل. سجّل بياناتك من هنا:", applyUrl()), refShare: b => share("كودو يستقبل طلبات العمل. سجّل بياناتك من هنا:", applyUrl(b.dataset.r)),
  cv: async b => { const w = window.open("", "_blank"); const { data, error } = await sb.storage.from("hr-cv").createSignedUrl(b.dataset.k, 120); if (error) { w?.close(); throw new Error("تعذّر فتح الملف"); } if (w) { w.opener = null; w.location = data.signedUrl; } else location.href = data.signedUrl; },
  refs: async () => { const L = await api("hr_refs"); panel("من رشّح أكثر", L.length ? `<table><thead><tr><th>الاسم</th><th class="n">سجّلوا</th><th class="n">رقم مؤكد</th><th class="n">عُيّنوا</th></tr></thead><tbody>${L.map(r => `<tr><td>${esc(r.name)}</td><td class="n">${r.total}</td><td class="n">${r.ok}</td><td class="n">${r.hired}</td></tr>`).join("")}</tbody></table>` : empty("لا توجد ترشيحات بعد")); },
  // الحضور
  st: async b => { const j = b.closest("[data-j]").dataset.j, r = S.att.rows.find(x => x.job_id === j), s = b.dataset.s; await setAtt(j, r.status === s ? { status: "" } : { status: s, t_in: ["present", "late"].includes(s) ? r.t_in || now() : null }); render(); },
  out: async b => { await setAtt(b.closest("[data-j]").dataset.j, { t_out: now() }); render(); },
  allIn: async () => { await api("hr_set_day", { b: S.b, d: S.day, items: S.att.rows.filter(r => !r.status).map(r => ({ job_id: r.job_id, status: "present", t_in: now() })) }); render(); },
  ded: b => { const j = b.closest("[data-j]").dataset.j, r = S.att.rows.find(x => x.job_id === j); panel("خصم على " + r.name, `<label class="f">البند<select id="dr" required>${opts(B.rules.filter(x => x.active && x.value > 0).map(x => [x.id, `${x.name} (${x.kind === "amount" ? +x.value + " د.ل" : +x.value + " من أجر اليوم"})`]), "", "— اختر —")}</select></label><label class="f">ملاحظة<input id="dn" type="text" maxlength="300"></label>`, "تسجيل الخصم", async () => { need(val("dr"), "اختر البند"); const v = await api("hr_add_entry", { j, d: S.day, k: "deduction", rule: +val("dr"), why: val("dn") }); return `سُجّل خصم ${v} د.ل`; }); },
  void: async b => { if (!sure(b)) return; await api("hr_void_entry", { eid: +b.dataset.id }); toast("أُلغي"); close(); render(); },
  // الطلبات
  ok: async b => { await api("hr_decide", { rid: rid(b), ok: true }); toast("اعتُمد"); render(); },
  okAll: async b => { if (!sure(b)) return; const bad = []; for (const r of S.req.filter(r => r.status === "pending" && r.kind === "hire")) try { await api("hr_decide", { rid: r.id, ok: true }); } catch (e) { bad.push(r.name + ": " + e.message); } bad.length ? panel("طلبات لم تُعتمد", bad.map(x => `<div>${esc(x)}</div>`).join("")) : toast("اعتُمدت كل الطلبات"); render(); },
  dec: b => { const id = rid(b); panel("رفض أو إغلاق الطلب", `<label class="f">السبب<input id="dw" type="text" required></label>`, "تأكيد", () => api("hr_decide", { rid: id, ok: false, why: val("dw") })); },
  cancel: async b => { if (!sure(b)) return; await api("hr_cancel", { rid: rid(b) }); render(); },
  staffReq: () => panel("طلب موظف من HR", `${B.branch_id ? "" : `<label class="f">الفرع<select id="sb">${branchOpts(S.b)}</select></label>`}<div class="grid2"><label class="f">الوظيفة<select id="sj" required>${titleOpts(null, "— اختر —")}</select></label><label class="f">العدد<input id="sc" type="number" min="1" max="50" value="1" required></label></div><label class="f">المواصفات أو الوردية المطلوبة<textarea id="sn" rows="3" maxlength="500"></textarea></label>`, "إرسال الطلب", async () => { await api("hr_request", { k: "staff", p: { branch_id: B.branch_id || val("sb"), title_id: +val("sj"), count: +val("sc"), note: val("sn") } }); return "أُرسل الطلب إلى HR"; }),
  find: b => { S.forReq = S.req.find(r => r.id === rid(b)); S.pt = S.forReq.title_id; S.pshow = "open"; S.q = ""; go("pool"); }, endReq: () => { S.forReq = null; go("req"); },
  prop: async b => { await api("hr_propose", { rid: S.forReq.id, pid: b.dataset.id }); S.forReq.candidates.push({ person_id: b.dataset.id }); toast("أُرسل الترشيح لمدير الفرع"); V2.pool(); },
  ans: async b => { await api("hr_answer", { rid: rid(b), pid: b.closest("[data-p]").dataset.p, ok: !!b.dataset.ok }); render(); },
  hireCand: b => { const r = S.req.find(x => x.id === rid(b)), c = r.candidates.find(x => x.person_id === b.closest("[data-p]").dataset.p); hirePanel({ ...c, id: c.person_id }, r); },
  // المرتبات
  entry: b => { const r = S.pay.rows[b.dataset.i], adv = is("accountant", "finance"), dd = S.ym === B.today.slice(0, 7) ? B.today : S.ym + "-" + String(new Date(Date.UTC(+S.ym.slice(0, 4), +S.ym.slice(5), 0)).getUTCDate()); panel(r.name, `<label class="f">النوع<select id="xk">${opts([...(is("hr") ? [] : [["advance", "سلفة أو دفعة من المرتب"]]), ...(adv ? [] : [["bonus", "مكافأة"]])])}</select></label><div class="grid2"><label class="f">المبلغ (د.ل)<input id="xa" type="text" inputmode="decimal" dir="ltr" required></label><label class="f">التاريخ<input id="xd" type="date" value="${r.end && r.end < dd && r.end.startsWith(S.ym) ? r.end : dd}" min="${S.ym}-01" max="${dd}" required></label></div><label class="f">ملاحظة<input id="xn" type="text" maxlength="300"></label>`, "حفظ", async () => { const a = Number(val("xa")); need(a > 0, "اكتب المبلغ"); await api("hr_add_entry", { j: r.job_id, d: val("xd"), k: val("xk"), amt: a, why: val("xn") }); }); },
  slip: b => { const r = S.pay.rows[b.dataset.i], K = { deduction: "خصم", bonus: "مكافأة", advance: "سلفة" }, line = (t, v) => `<div><span>${t}</span>${v}</div>`; panel("كشف " + r.name, `<div class="kv">${line("الأجر", payText({ kind: r.kind, amount: r.rate }))}${line("أيام الحضور", r.worked)}${line("تأخير", r.late)}${line("غياب", r.absent)}${line("إجازة وراحة", r.away)}${line("غير مسجل", r.missing)}${line("المستحق", money(r.earned))}${line("الصافي", `<b>${money(r.net)} د.ل</b>`)}</div>${r.entries.map(e => `<div class="alert-row" style="padding-inline:0"><span>${date(e.day)}</span><b>${K[e.kind]}</b><span>${esc(e.rule || "")} ${esc(e.note)}</span><span>${money(e.amount)}</span>${!S.pay.closed && !e.carry && (e.kind === "advance" ? !is("hr") : isHR()) ? `<button type="button" class="btn small" data-a="void" data-id="${e.id}">إلغاء</button>` : ""}</div>`).join("")}`, "", null, r.paid_at && !is("hr") ? `<button type="button" class="btn warn" data-a="unpay" data-i="${b.dataset.i}">إلغاء الصرف</button>` : ""); },
  paid: async b => { if (!sure(b)) return; await api("hr_pay_slip", { sid: S.pay.rows[b.dataset.i].slip, paid: true }); render(); },
  unpay: async b => { if (!sure(b)) return; await api("hr_pay_slip", { sid: S.pay.rows[b.dataset.i].slip, paid: false }); close(); render(); },
  closeM: async b => { if (!sure(b)) return; await api("hr_close_month", { b: S.b, m: S.ym }); toast("اعتُمدت المرتبات"); render(); }, openM: async b => { if (!sure(b)) return; await api("hr_reopen_month", { b: S.b, m: S.ym }); render(); },
  // الإعدادات
  cfg: b => cfgPanel(b.dataset.k, b.dataset.id),
  mem: b => {
    const m = B.members.find(x => x.user_id === b.dataset.id);
    panel(m ? "تعديل الحساب" : "حساب جديد", `<label class="f">الاسم<input id="mn" type="text" value="${esc(m?.full_name)}" required></label>${m ? "" : `<label class="f">رقم الهاتف الليبي<input id="mp" type="tel" dir="ltr" placeholder="0912345678" required></label><label class="f">كلمة المرور (8 أحرف على الأقل)<input id="mw" type="text" dir="ltr" minlength="8" required></label>`}
      <label class="f">الدور<select id="mr">${opts(Object.entries(ROLE), m?.role || "manager")}</select></label><label class="f">الفرع (لمدير الفرع ومحاسب الفرع فقط)<select id="mb">${branchOpts(m?.branch_id, "— اختر —")}</select></label>`, "حفظ", () => {
      const br = ["manager", "accountant"].includes(val("mr")); need(!br || val("mb"), "حدد الفرع");
      return members({ action: m ? "update" : "create", user_id: m?.user_id, full_name: val("mn"), role: val("mr"), branch_id: br ? val("mb") : null, ...(m ? {} : { phone: val("mp"), password: $("#mw").value }) }).then(() => { });
    });
  },
  memPass: b => panel("كلمة مرور جديدة", `<label class="f">كلمة المرور<input id="mw" type="text" dir="ltr" minlength="8" required></label>`, "حفظ", () => members({ action: "set_password", user_id: b.dataset.id, password: $("#mw").value })),
  memTog: async b => { if (!sure(b)) return; await members({ action: "toggle", user_id: b.dataset.id }); render(); }
};
const rid = b => +b.closest(".rq").dataset.id;
document.addEventListener("click", async e => {
  const g = e.target.closest("[data-go]"); if (g) { close(); S.q = ""; if (g.dataset.go !== "pool") S.forReq = null; return go(g.dataset.go); }
  const b = e.target.closest("[data-a]"); if (!b) return;
  if (b.tagName === "BUTTON" && b.type === "submit" && b.closest("form")) e.preventDefault();
  if (b.dataset.busy) return; b.dataset.busy = 1;
  try { await A[b.dataset.a](b); } catch (x) { toast(x.message); } finally { delete b.dataset.busy; }
});
document.addEventListener("change", async e => {
  const f = e.target.dataset.f; if (f) { if (["day", "ym"].includes(f) && !e.target.value) return; S[f] = e.target.value; return render(); }
  const t = e.target.dataset.t; if (t) try { await setAtt(e.target.closest("[data-j]").dataset.j, { [t]: e.target.value }); render(); } catch (x) { toast(x.message); render(); }
});
document.addEventListener("input", e => { if (e.target.id === "q") { S.q = e.target.value; V2[view]?.(); } });
document.addEventListener("keydown", e => { if (e.key === "Escape") close(); });
sb.auth.onAuthStateChange(ev => { if (ev === "SIGNED_OUT") login(); });
sb.auth.getSession().then(({ data }) => data.session ? start() : login());
