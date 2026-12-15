# قواعد الأداء — تُطبَّق في كل موقع أو نظام نبنيه
# Performance rules — apply to every site or system we build

Before building or changing any web page, app or backend, go through this list.
Apply each rule that fits the task. When planning, say which ones apply and which
don't (and why). Remind the user of any rule they seem to be skipping.

## الواجهة / Frontend
1. **Skeleton بدل الشاشة الفاضية** — show skeleton placeholders with the final
   layout while data loads, never a blank screen or a lone spinner.
2. **الصور بصيغة WebP أو AVIF** — serve images as WebP/AVIF (with a fallback),
   sized for where they are shown.
3. **Lazy-load الصور** — load images only when they near the viewport
   (`loading="lazy"`, IntersectionObserver); eager-load only the first visible one.
4. **Debounce للبحث** — debounce search and autocomplete inputs (~300 ms) so
   typing doesn't fire a request per keystroke.
5. **Optimistic UI** — update the UI immediately on user actions (like, save,
   toggle), then sync with the server and roll back on failure.
6. **Streaming لردود الـ AI** — stream AI responses word by word instead of
   waiting for the full answer.

## الطلبات / Network
7. **منع الـ API call المكرر** — dedupe identical requests: components that need
   the same data share one request (shared cache / single fetch).
8. **الطلبات المستقلة تشتغل مع بعض** — run independent requests in parallel
   (`Promise.all`), not one after another.
9. **قسّم النتائج صفحات** — paginate (or virtualize) long lists; never load
   thousands of rows at once.

## الخادم وقاعدة البيانات / Backend & database
10. **المهام الثقيلة في background job** — PDFs, emails, image resizing, exports
    go to a queue/worker; the user gets "queued" and keeps working.
11. **صلّح الـ N+1 queries** — fetch related data with joins or batched `IN (...)`
    queries, not one query per row.
12. **خزّن الداتا المتكررة في cache (Redis)** — cache frequently-read,
    rarely-changed data (categories, settings) with sensible expiry/invalidation.
13. **هات الـ columns اللي محتاجها بس** — no `SELECT *`; select only needed
    columns, and never send secrets (password hashes, tokens) to the client.
14. **ضيف indexes للداتابيز** — index columns used in `WHERE`, `JOIN` and
    `ORDER BY` (e.g. email, foreign keys) to avoid full scans.

## الاختبار / Testing
15. **جرّب على موبايل ونت بطيء** — test with Slow 4G + 4× CPU throttling and
    check Lighthouse (mobile) before calling a page done.
