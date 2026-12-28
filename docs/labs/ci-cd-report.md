# گزارش آزمایش  — CI/CD با GitHub Actions و استقرار خودکار

- نام و نام خانوادگی: امیرحسین سلامی
- شماره دانشجویی: 401106052
- مخزن پروژه کانتینری: [selab-fall-2026-docker-nginx](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx)
- شاخه آزمایش: `experiment/ci-cd`
- مخزن وب‌سایت استاتیک: [selab-ci-cd-pages](https://github.com/amirhoseinsalami/selab-ci-cd-pages)


## ۱. راه‌اندازی و بررسی وضعیت پایه (۵ نمره)

### ایجاد شاخه و اجرای پروژه آزمایش پنجم

شاخه `experiment/ci-cd` از شاخه `experiment/docker-nginx` ایجاد شد. ساختار پروژه شامل Backend جاوا، Frontend، PostgreSQL و Nginx است. ابتدا وضعیت پروژه پیش از اضافه کردن پایپ‌لاین بررسی شد.

- خروجی واقعی و `docker compose ps`، شامل وضعیت سرویس‌ها: ![docker ps](ci-cd-images/docker-ps.png)

### تست‌های پایه و رگرسیون

دستورهای اجراشده و خلاصه واقعی خروجی تست‌ها (تعداد تست‌ها، شکست‌ها و خطاها):

![base tests result](ci-cd-images/base-tests-result.png)


### تفاوت با آزمایش پنجم

در آزمایش پنجم، ساخت Imageها، اجرای تست‌ها و بالا آوردن سرویس‌ها با دستورات محلی انجام می‌شد. در آزمایش ششم هدف این است که بررسی کیفیت کد، تست‌ها، ساخت Imageها، انتشار در GHCR، استقرار نسخه مشخص، بررسی سلامت و در صورت شکست بازگشت به نسخه سالم در روند CI/CD خودکار شوند.


## ۲. طراحی پایپ‌لاین Continuous Integration (۲۰ نمره)

فایل [ci.yml](../../.github/workflows/ci.yml) با رخداد Push روی `experiment/ci-cd` و ایجاد یا به‌روزرسانی Pull Request به مقصد همین شاخه اجرا می‌شود.

### ۲.۱. بررسی کیفیت کد (Lint)

Job به نام `lint` با Checkstyle برای Java و ESLint برای JavaScript پیاده‌سازی شد. برای بررسی عملکرد Lint، موقتاً دستور `debugger;` در فایل `frontend/src/ci-lint-probe.js` اضافه شد. قاعده `no-debugger` باید خطا را تشخیص دهد. سپس فایل آزمایشی حذف شد تا Lint دوباره موفق شود.

- [اجرای ناموفق Lint](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52078173444)
- [اجرای موفق پس از رفع خطا](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52078423267)
- خطای واقعی گزارش‌شده:  [Error:   1:1  error  Unexpected 'debugger' statement  no-debugger]

![تشخیص خطای عمدی Lint] ![lint-unsucc](ci-cd-images/lint-unsucc.png) 
![اجرای موفق Lint پس از اصلاح] ![lint-succ](ci-cd-images/lint-succ.png) 

### ۲.۲. تست Backend

Job به نام `test-backend` تست‌های پایه، Regression، مجموعه تست‌های آزمایش‌های پیشین و تست یکپارچه جدید را اجرا می‌کند. در تست یکپارچه `PostgresCourseIntegrationTest`، PostgreSQL واقعی با Docker Compose بالا می‌آید و پس از موفقیت بررسی آمادگی و اجرای `SELECT 1`، تست اجرا می‌شود.

این تست یک درس را ذخیره می‌کند، با `saveAndFlush` آن را به دیتابیس می‌فرستد، کش سطح اول JPA را پاک می‌کند و سپس درس را از دیتابیس می‌خواند و فیلدهای آن را بررسی می‌کند. همچنین نوع دیتابیس را PostgreSQL بررسی می‌کند.


![خروجی تست Backend و PostgreSQL] ![backend-test](ci-cd-images/backend-test.png) 

**نمونه خطایی که تست واحد به‌تنهایی نمی‌بیند:** اگر Mapping نام ستون یا نوع داده یک Entity با PostgreSQL سازگار نباشد، تست واحدی که Repository را Mock کرده است ممکن است موفق باشد، اما اجرای SQL واقعی در مرحله ذخیره یا خواندن داده شکست می‌خورد. تست یکپارچه برای تشخیص چنین خطاهایی ضروری است.

### ۲.۳. تست Frontend

در `test-frontend`، تست‌های واحد با `node:test` در فایل `ci/frontend-unit.test.mjs` برای توابع مستقل `formatDateTime`، `gradeLabel` و `courseStatusLabel` اجرا می‌شوند.

تست Playwright در `ci/course.e2e.spec.mjs` با Backend و PostgreSQL واقعی و Frontend برنامه اجرا می‌شود. در سناریو، یک درس آزمایشی از UI ایجاد و مشاهده می‌شود، از پیش‌نویس به منتشرشده تغییر وضعیت می‌دهد و سپس حذف می‌شود. چون برنامه پایه قابلیت حذف درس در UI اصلی ندارد، حذف از صفحه و Endpoint مخصوص محیط تست (`ci-e2e`) انجام می‌شود که روی Repository واقعی کار می‌کند و در نسخه منتشرشده برنامه وجود ندارد. پاسخ APIها Mock نمی‌شود.

![نتیجه تست‌های واحد Frontend و نتیجه Playwright E2E](./ci-cd-images/frontend-test.png) 

لینک جاب : https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52077673541


### ۲.۴. ساختار و وابستگی Jobها

نمودار زیر ساختار نهایی پایپ‌لاین پس از تکمیل بخش‌های ۳ و ۴ را نشان می‌دهد.

```mermaid
flowchart TD
    L[lint] --> G[ci-gate]
    B[test-backend] --> G
    F[test-frontend] --> G
    G --> I[build]
    I -->|"فقط Push شاخه آزمایش"| P[push]
    P --> D[deploy]
```

سه Job اول مستقل هستند و می‌توانند هم‌زمان اجرا شوند. `ci-gate` با `needs` به هر سه وابسته است. اگر یکی شکست بخورد، Jobهای مستقل دیگر همچنان می‌توانند اجرا شوند، ولی `ci-gate` و مراحل وابسته `build`، `push` و `deploy` اجرا نمی‌شوند. در Pull Request، بررسی‌های CI و Build در صورت موفقیت اجرا می‌شوند، اما انتشار و استقرار مجاز نیستند.

![نمودار Jobهای اجرای موفق GitHub Actions] ![job-succ](ci-cd-images/job-succ.png)

## ۳. ساخت و انتشار Docker Image (۱۵ نمره)

### ۳.۱. ساخت خودکار Image و اندازه‌گیری Cache

Job `build` پس از موفقیت `ci-gate` اجرا می‌شود. اسکریپت `ci/build-images.sh` با Docker Buildx و Dockerfileهای Backend و Nginx، هر Image را ابتدا با `--no-cache` و سپس با Cache موجود روی همان Runner و از همان Commit می‌سازد. خروجی زمان‌ها در `timings.csv` و خلاصه مقایسه در `cache-summary.txt` ثبت می‌شود. زمان اندازه‌گیری شامل Build و بارگذاری محلی Image است.

- [اجرای اندازه‌گیری Build](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52079149074)
- SHA کامیت: (1b5102d0da0a92e1891ddfdee6d4ce46a0dd57f8)
- نوع Runner: Hosted Compute Agent
- منبع اعداد: Artifact به نام `docker-build-report` در اجرای بالا.

backend: no-cache=38.180s cached=0.960s reduction=97.49%
nginx: no-cache=2.501s cached=0.365s reduction=85.41%
TOTAL: no-cache=40.681s cached=1.325s reduction=96.74%

فایل `docker-build-report` در پوشه ی ci-cd-images ضمیمه میشود.


### ۳.۲. انتشار در GitHub Container Registry

Job `push` فقط پس از موفقیت `build` و فقط برای Push شاخه آزمایش اجرا می‌شود. Imageهای ساخته‌شده با `docker image save` در فایل `images.tar.gz` قرار می‌گیرند و به‌همراه SHA-256 آرشیو و Image IDها به صورت Artifact به Job بعد منتقل می‌شوند. در Job انتشار، صحت آرشیو بررسی می‌شود؛ Imageها با `docker image load` بارگذاری شده و ID آن‌ها با ID ثبت‌شده هنگام Build مقایسه می‌شود. بنابراین همان Imageها بدون Build مجدد منتشر می‌شوند.

- [اجرای انتشار](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52079685072)
- آدرس Imageهای Backend و Nginx: `ghcr.io/amirhoseinsalami/selab-fall-2026-docker-nginx/backend` و `ghcr.io/amirhoseinsalami/selab-fall-2026-docker-nginx/nginx`

| Image | تگ SHA کامیت | تگ شناور |
| --- | --- | --- |
| Backend | 692ed2f7552debd4b8a16dbf301a05cf1eef6b1a | latest |
| Nginx | 692ed2f7552debd4b8a16dbf301a05cf1eef6b1a | latest |

```text
backend: expected=sha256:756766d4c3ee40312e9ea74bd3227851481decf1209688287649482b66d19685 actual=sha256:756766d4c3ee40312e9ea74bd3227851481decf1209688287649482b66d19685
nginx: expected=sha256:0430f9d84580cee591897d8cbde81e4979e55438b31523c7e1fbd49300ef3a73 actual=sha256:0430f9d84580cee591897d8cbde81e4979e55438b31523c7e1fbd49300ef3a73
Both image IDs match the build artifacts.
```

![تگ‌های Backend در GHCR](./ci-cd-images/03-ghcr-backend.png) 
![تگ‌های Nginx در GHCR](./ci-cd-images/03-ghcr-nginx.png) 

### ۳.۳. مدیریت مجوز و امنیت

در سطح Workflow مجوز `contents: read` تعریف شده است. تنها Job `push` برای انتشار به `packages: write` نیاز دارد؛ Job `deploy` از `packages: read` برای دریافت Image استفاده می‌کند. احراز هویت GHCR داخل GitHub Actions با `GITHUB_TOKEN` خودکار و `docker login --password-stdin` انجام می‌شود و به PAT یا Secret دستی برای انتشار نیاز نیست. دادن مجوز نوشتن Packages به همه Jobها سطح دسترسی غیرضروری ایجاد می‌کند؛ برای مثال، در صورت مشکل در یک ابزار تست، ممکن است امکان تغییر Imageهای رجیستری به وجود آید. رمزهای دیتابیس و توکن‌ها در گزارش یا مخزن ثبت نمی‌شوند.

## ۴. استقرار خودکار و بازگشت به آخرین نسخه سالم (۲۵ نمره)

### ۴.۱. آماده‌سازی محیط استقرار

فایل `docker-compose.prod.yml` از Imageهای GHCR با تگ مشخص به‌جای Build محلی استفاده می‌کند. نسخه‌ها با `IMAGE_BASE`، `BACKEND_TAG` و `NGINX_TAG` تعیین می‌شوند. Nginx تنها نقطه ورودی محیط استقرار است؛ PostgreSQL در شبکه داده قرار دارد و با Volume نام‌دار `postgres_data` داده‌های خود را حفظ می‌کند. آمادگی PostgreSQL با Healthcheck و آمادگی Backend با مسیر Actuator بررسی می‌شود. نمونه‌های Backend با Scale برابر ۳ اجرا می‌شوند. در پاسخ `/api/whoami`، شناسه نمونه و شناسه نسخه ساخته‌شده از Commit نمایش داده می‌شود و پارامتر `delayMs` باقی مانده است.

- تگ نسخه سالم اولیه (V1): 3b8ceafcd7dbd21dc4316c83cb5cc0e14f8759a8
- تگ نسخه جدید برای استقرار موفق (V2): 90f52f1b4c9961bc2728a8e92591ff2a67f4213b
- [اجرای استقرار موفق](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52083562724) 

| نسخه | SHA تگ Backend | SHA تگ Nginx | version در پاسخ whoami |
| --- | --- | --- | --- |
| V1 | 037bcda8891d75793280c2d42d3d1cf7562aed26  | 037bcda8891d75793280c2d42d3d1cf7562aed26  | 037bcda8891d75793280c2d42d3d1cf7562aed26 |
| V2 | b6f9aab9c9c15eaf1607f83a344cf259a7403db1  | b6f9aab9c9c15eaf1607f83a344cf259a7403db1  | b6f9aab9c9c15eaf1607f83a344cf259a7403db1 |

**اجرای بدون سورس:** Job استقرار فقط Artifact به نام `deployment-config` را در یک مسیر موقت دریافت می‌کند که شامل `docker-compose.prod.yml` و اسکریپت‌های استقرار و اندازه‌گیری است. سورس برنامه و Dockerfile در این مسیر لازم نیستند؛ Imageها از GHCR Pull می‌شوند و Compose با `--no-build` سرویس‌ها را اجرا می‌کند.

```text
- deployment-config (ID: 17968057118, Size: 6837, Expected Digest: sha256:136f01f8d342aef872108b28e44e2f039f96c20b07dcd226aa7189605a25212c)

Source-free deployment directory: /home/runner/work/_temp/selab-deploy

Deployment succeeded: b6f9aab9c9c15eaf1607f83a344cf259a7403db1
```

![اجرای سه نمونه با Imageهای منتشرشده](./ci-cd-images/04-source-free-deploy.png) 

### ۴.۲. استقرار خودکار با GitHub Actions

Job `deploy` پس از موفقیت `push` اجرا می‌شود و در اسکریپت `ci/deploy.sh`، تگ‌های SHA متناظر با Commit را دریافت می‌کند؛ تگ `latest` لزوماً آخرین نسخه سالم نیست. برای نمایش به‌روزرسانی در Runner موقت، ابتدا نسخه قبلی با تگ مشخص راه‌اندازی و بررسی می‌شود و تنظیمات سالم آن ذخیره می‌شوند. قبل از شروع نسخه جدید هر سه نمونه قبلی Backend متوقف می‌شوند. PostgreSQL و Volume آن حفظ می‌شوند. با تنظیم `concurrency` و `cancel-in-progress: false` از اجرای هم‌زمان یا نیمه‌کاره ماندن یک استقرار در اثر Push بعدی جلوگیری می‌شود.

### ۴.۳. بررسی سلامت و Smoke Test

در اسکریپت استقرار، برای آماده شدن سه نمونه Backend مهلت ۱۸۰ ثانیه و فاصله بررسی ۳ ثانیه تعریف شده است. هر سه باید Running و Healthy باشند. سپس نسخه هر نمونه بررسی می‌شود و از طریق Nginx پاسخ HTTP 200 با شناسه نسخه مورد انتظار کنترل می‌شود؛ پاسخ 200 از نسخه قبلی به‌تنهایی پذیرفته نیست. یک داده آزمایشی درس از API عمومی ایجاد می‌شود و بعد از به‌روزرسانی همان داده خوانده و فیلدهای آن با داده اولیه تطبیق داده می‌شود. نام Volume نیز بررسی می‌شود و نسخه جدید فقط پس از موفقیت همه بررسی‌ها به عنوان آخرین نسخه سالم ثبت می‌شود.

```text
2026-12-27T09:50:53Z Replica version verified: {"version":"b6f9aab9c9c15eaf1607f83a344cf259a7403db1","instanceId":"83658396e847","delayMs":0}
2026-12-27T09:50:53Z Replica version verified: {"delayMs":0,"instanceId":"0da08885a9dc","version":"b6f9aab9c9c15eaf1607f83a344cf259a7403db1"}
2026-12-27T09:50:53Z Replica version verified: {"delayMs":0,"version":"b6f9aab9c9c15eaf1607f83a344cf259a7403db1","instanceId":"81aca0cb99d2"}
```

![Smoke Test نسخه جدید و حفظ داده](./ci-cd-images/04-smoke-success.png)

### ۴.۴. شکست استقرار و Rollback خودکار

در یک اجرای جداگانه، تنظیم نادرست نشانی دیتابیس فقط در محیط استقرار نسخه جدید اعمال می‌شود (`invalid-db.invalid`). بنابراین تست‌ها، ساخت و انتشار Image می‌توانند موفق باشند، اما نمونه جدید به علت مشکل اتصال به دیتابیس آماده نمی‌شود. اسکریپت باید آخرین تگ‌های سالم و تنظیم قبلی را بدون Build مجدد بازگرداند، Smoke Test را تکرار کند و داده قبلی را دوباره از API عمومی بخواند. حتی در صورت موفقیت بازیابی، نتیجه Job `deploy` باید Failed باقی بماند.

- [Workflow شکست استقرار و بازیابی](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52086875154)
- [اجرای موفق پس از حذف تنظیم اشتباه](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52087382987)

![تست‌ها و انتشار موفق، Deploy ناموفق](./ci-cd-images/04-deploy-failed.png) 

![بازگشت خودکار به نسخه سالم و خواندن داده قبلی](./ci-cd-images/04-rollback-data.png) 

### ۴.۵. اندازه‌گیری قطعی و تحلیل نتیجه

قبل از توقف سه نمونه نسخه اول، اسکریپت `ci/measure-downtime.py` ارسال درخواست به `/api/whoami` از مسیر Nginx را شروع می‌کند و تا آماده شدن نسخه دوم ادامه می‌دهد. نرخ تعریف‌شده در اسکریپت ۲ درخواست در ثانیه و Timeout یک ثانیه است، که کمتر از محدودیت ۱۰ درخواست بر ثانیه Nginx است. HTTP غیر از 200، خطای اتصال و Timeout شکست محسوب می‌شوند.

- [اجرای موفق مورد استفاده برای اندازه‌گیری](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52089299795)
- گزارش اصلی: `deploy-evidence-1` شامل `requests.csv`، `downtime-summary.json` و `deployment-duration.json`. 
به پوشه ci-cd-images ضمیمه میشود



**تحلیل:** درصد شکست از تقسیم تعداد درخواست ناموفق بر تعداد کل درخواست‌ها و ضرب در ۱۰۰ به دست می‌آید. مدت قطعی از فاصله بین زمان اولین درخواست ناموفق هر بازه و اولین درخواست موفق بعد از آن تخمین زده می‌شود. 

**راه کاهش قطعی:** به‌جای توقف هم‌زمان هر سه نمونه، نمونه‌ها را به‌تدریج جایگزین می‌کنیم؛ در هر مرحله ابتدا آماده بودن نمونه جدید را بررسی می‌کنیم، سپس ترافیک را به آن منتقل می‌کنیم و نمونه قدیمی را پس از اتمام درخواست‌های جاری کنار می‌گذاریم. این روش شبیه Rolling Update است و به حفظ ظرفیت پاسخ‌گویی کمک می‌کند.

## ۵. جلوگیری از انتشار نسخه معیوب در CI (۱۰ نمره)

### ۵.۱. باگ عمدی و تست جدید (Red)

برای ایجاد خطای منطقی، در کنترلر `WhoAmIController` پاسخ یک درخواست GET معتبر به `/api/whoami` به‌صورت عمدی از HTTP 200 به HTTP 201 تغییر داده شد. تست جدید `WhoAmIHttpContractTest` از طریق یک درخواست HTTP واقعی بررسی می‌کند که کد پاسخ 200 باشد.


- [اجرای ناموفق GitHub Actions](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52091543949)

```text
[ERROR]   WhoAmIHttpContractTest.whoamiReturnsHttp200ForValidRequest:37 [GET /api/whoami must return HTTP 200 OK] 
expected: 200
but was: 201
```

![شکست تست و Skip شدن Build، Push و Deploy](./ci-cd-images/05-red-ci.png) 

| Image | Digest تگ latest قبل از اجرای ناموفق | Digest تگ latest بعد از اجرای ناموفق |
| --- | --- | --- |
| Backend | sha256:464768b67041b8c7982f32b1d6317977902d1cece90ff7bb21878c5092f6e338 | sha256:464768b67041b8c7982f32b1d6317977902d1cece90ff7bb21878c5092f6e338 |
| Nginx | sha256:6e0db0c463db073a863843227c35019275e31f34d994ce47696fa32fd4e09c78 | sha256:6e0db0c463db073a863843227c35019275e31f34d994ce47696fa32fd4e09c78 |

با مقایسه Digestهای تگ latest قبل و بعد از اجرای ناموفق پایپ‌لاین مشخص شد که شناسه هیچ‌یک از دو Image تغییر نکرده است. بنابراین شکست تست Backend مانع اجرای Jobهای Build، Push و Deploy شده و نسخه معیوب در GHCR منتشر نشده است.


### ۵.۲. اصلاح باگ بدون تغییر تست (Green)

تغییر نادرست کد وضعیت برطرف شد. تست جدید بدون حذف یا تغییر باقی ماند تا از تکرار خطا جلوگیری کند.

- [اجرای موفق GitHub Actions پس از اصلاح](https://github.com/amirhoseinsalami/selab-fall-2026-docker-nginx/actions/runs/52092476691)

![پایپ‌لاین موفق بعد از اصلاح](./ci-cd-images/05-green-ci.png)

```text
[INFO] Tests run: 1, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 6.889 s -- in ir.ac.sharif.selab.web.WhoAmIHttpContractTest
```

### ۵.۳. رابطه با TDD و مقایسه شکست‌های بخش ۴ و ۵

اگر تست مرتبط وجود نداشته باشد، سبز شدن سایر تست‌ها تضمین نمی‌کند که این رفتار برنامه صحیح باشد. ممکن است باگ از CI عبور کند و Image منتشر شود؛ اگر Smoke Test آن را در استقرار ببیند، تشخیص در مرحله دیرتری اتفاق می‌افتد. در چرخه Red-Green ابتدا تستی داریم که با رفتار نادرست شکست می‌خورد (Red)، سپس رفتار صحیح را بدون تغییر تست پیاده‌سازی می‌کنیم تا تست سبز شود (Green).

در بخش ۴ هدف تشخیص خطا پس از انتشار و بازگرداندن سرویس به وضعیت سالم بود؛ در بخش ۵ هدف این بود که خطا زودتر در تست تشخیص داده شود تا اصلاً نسخه معیوب ساخته و منتشر نشود.

## ۶. استقرار وب‌سایت استاتیک با GitHub Pages (۱۰ نمره)

### ۶.۱. ساخت وب‌سایت

وب‌سایت راهنمای CI/CD در مخزنی جداگانه با React و Vite ساخته شد. مسیرهای خانه، پایپ‌لاین و استقرار دارد و از دو کامپوننت قابل استفاده مجدد `SiteHeader` و `InfoCard` استفاده می‌کند. مقدار `base` در Vite برابر `/selab-ci-cd-pages/` است و با HashRouter مسیریابی سمت کاربر انجام می‌شود. خروجی `dist` کاملاً استاتیک است و برای اجرا نیازی به Backend یا دیتابیس ندارد.

- مخزن: https://github.com/amirhoseinsalami/selab-ci-cd-pages
- وب‌سایت: https://amirhoseinsalami.github.io/selab-ci-cd-pages/

![صفحه خانه](./ci-cd-images/06-home.png) 

![صفحه پایپ‌لاین](./ci-cd-images/06-pipeline.png) 

![صفحه استقرار](./ci-cd-images/06-deployment.png) 

### ۶.۲. تست وب‌سایت

تست‌های Vitest دو کامپوننت `SiteHeader` و `InfoCard` را بررسی می‌کنند. Playwright پیمایش بین سه صفحه، محتوای آن‌ها و بارگذاری مجدد صفحه را می‌سنجد. تست E2E بعد از Build و با `vite preview` روی خروجی واقعی `dist` اجرا می‌شود.

```text

 ✓ tests/unit/SiteHeader.test.jsx (1 test) 67ms
 ✓ tests/unit/InfoCard.test.jsx (1 test) 70ms

 Test Files  2 passed (2)
      Tests  2 passed (2)
   Start at  07:57:23
   Duration  664ms (environment 65%, tests 12%, setup 12%, transform 7%, import 3%, worker 1%)


Run npm run test:e2e

> selab-ci-cd-pages@1.0.0 test:e2e
> playwright test


Running 1 test using 1 worker
·
  1 passed (1.1s)

```

![نتیجه تست‌های وب‌سایت](./ci-cd-images/06-tests.png) 

### ۶.۳. پایپ‌لاین استقرار

فایل `.github/workflows/pages.yml` در مخزن وب‌سایت با هر Push به شاخه `main` اجرا می‌شود:

```mermaid
flowchart LR
    B["build: lint + unit tests + build + E2E + upload artifact"] --> D["deploy: actions/deploy-pages"]
```

Job استقرار با `needs: build` تنها پس از موفقیت مرحله Build و تست‌ها اجرا می‌شود و مجوزهای `pages: write` و `id-token: write` را برای محیط `github-pages` دارد. منبع انتشار در تنظیمات Pages روی GitHub Actions قرار داده شده است.

- [اجرای موفق انتشار اولیه](https://github.com/amirhoseinsalami/selab-ci-cd-pages/actions/runs/52252158466)

![تنظیمات GitHub Pages](./ci-cd-images/06-pages-settings.png) 

![Workflow موفق Pages](./ci-cd-images/06-pages-workflow.png)  
 
### ۶.۴. بررسی استقرار و انتشار خودکار تغییر

در نسخه بعد، یک جمله قابل مشاهده به توضیحات صفحه اصلی اضافه شد: «تنها پس از موفقیت تست‌ها، نسخه جدید منتشر می‌شود.» با Push تغییر به `main`، Workflow دوباره اجرا شد. 

- [اجرای موفق Workflow بعد از تغییر](https://github.com/amirhoseinsalami/selab-ci-cd-pages/actions/runs/52252788963)

![قبل از تغییر سایت](./ci-cd-images/06-home-before.png) 

![بعد از انتشار خودکار تغییر](./ci-cd-images/06-home-after.png) 

## ۷. سوالات تئوری

### ۷.۱. صحیح یا غلط

1. **غلط — Continuous Delivery:** در تحویل پیوسته، هر تغییر موفق آماده استقرار در Production می‌شود، اما تصمیم انتشار نهایی می‌تواند نیازمند تأیید انسانی باشد. استقرار خودکار تمام تغییرات تأییدشده بدون دخالت انسان، Continuous Deployment است.

2. **صحیح — GITHUB_TOKEN:** گیت‌هاب برای هر Job به‌صورت خودکار یک توکن موقت با مجوزهای مربوط به همان Workflow فراهم می‌کند؛ بنابراین نیازی نیست آن را دستی در Secrets تعریف کنیم. ([مستندات](https://docs.github.com/en/actions/concepts/security/github_token))

3. **غلط — ترتیب اجرای Jobها:** Jobهای مستقل می‌توانند هم‌زمان اجرا شوند و ترتیب نوشتن آن‌ها در YAML ترتیب اجرا را تعیین نمی‌کند. برای تعیین وابستگی و انتظار برای موفقیت Job قبلی، از `needs` استفاده می‌کنیم. ([مستندات](https://docs.github.com/en/actions/reference/workflows-and-actions/workflow-syntax#jobsjob_idneeds))

4. **غلط — تگ latest:** تگ `latest` با انتشار نسخه جدید می‌تواند به Image دیگری اشاره کند و به‌تنهایی نسخه قبلی را مشخص نمی‌کند. برای ردیابی و Rollback باید شناسه دقیق نسخه، مانند تگ SHA کامیت (بدون بازنویسی آن) یا Digest تغییرناپذیر Image را ثبت کنیم.

5. **غلط — زنده بودن نمونه در Rolling Update:** اجرای فرایند به معنی آماده بودن برنامه برای پاسخ‌گویی نیست؛ ممکن است اتصال به دیتابیس یا راه‌اندازی داخلی هنوز کامل نشده باشد. قبل از ارسال ترافیک باید Readiness آن تأیید شود.

6. **غلط — تضمین نبود قطعی در Rolling Update:** Rolling Update به‌تنهایی قطع نشدن درخواست‌ها را تضمین نمی‌کند. انتقال ترافیک به نمونه آماده، حفظ ظرفیت کافی، خارج کردن نمونه قبلی از مسیر ترافیک و تکمیل درخواست‌های در حال اجرا نیز لازم‌اند؛ با این حال همچنان احتمال خطا وجود دارد.

7. **غلط — API در GitHub Pages:** GitHub Pages فقط فایل‌های استاتیک را ارائه می‌دهد و محیط اجرای کد سمت سرور Next.js نیست. برای API پویا باید Backend جداگانه داشته باشیم و Next.js را برای Pages به صورت Static Export بسازیم. ([مستندات](https://docs.github.com/en/pages/getting-started-with-github-pages/creating-a-github-pages-site))

8. **صحیح — مجوز id-token: write:** این مجوز امکان درخواست توکن OIDC را به Job می‌دهد. در استقرار رسمی Pages همراه با مجوز `pages: write` برای انتشار استفاده می‌شود و به تعریف دستی Secret برای احراز هویت Pages نیاز نیست. ([مستندات](https://docs.github.com/en/pages/getting-started-with-github-pages/using-custom-workflows-with-github-pages))

### ۷.۲. سوالات تحلیلی

#### ۱. مقایسه Rolling Update، Blue-Green و Canary Deployment

| معیار | Rolling Update | Blue-Green Deployment | Canary Deployment |
| --- | --- | --- | --- |
| مصرف منابع | معمولاً کم تا متوسط؛ فقط بخشی از نمونه‌ها هم‌زمان جایگزین می‌شوند. | زیاد؛ دو محیط کامل قدیم و جدید هم‌زمان نگهداری می‌شوند. | معمولاً متوسط و وابسته به سهم ترافیک و ظرفیت نمونه‌های جدید. |
| زمان استقرار | تدریجی؛ وابسته به تعداد نمونه‌ها و زمان آماده شدن هرکدام. | آماده‌سازی محیط جدید زمان می‌برد، اما تغییر مسیر ترافیک سریع است. | معمولاً طولانی‌تر؛ افزایش سهم ترافیک به‌صورت مرحله‌ای و همراه با پایش انجام می‌شود. |
| سرعت Rollback | متوسط؛ نمونه‌های نسخه قبلی باید دوباره آماده شوند. | سریع؛ در صورت سالم و سازگار بودن محیط قبلی، ترافیک به آن برمی‌گردد. | سریع در مرحله آزمایشی؛ با قطع ترافیک نسخه جدید، کاربران به نسخه قدیم برمی‌گردند. |
| ریسک انتشار نسخه معیوب | با پیشرفت استقرار ممکن است کاربران بیشتری تحت تأثیر قرار بگیرند. | امکان تست محیط جدید پیش از انتشار وجود دارد، اما پس از تغییر یکباره ترافیک، همه کاربران ممکن است تحت تأثیر قرار بگیرند. | معمولاً کمتر؛ ابتدا درصد کمی از کاربران در معرض نسخه جدید قرار می‌گیرند و در صورت مشاهده خطا گسترش متوقف می‌شود. |

- **Rolling Update:** مناسب یک سرویس چندنمونه‌ای معمولی با منابع محدود، که نسخه‌های قدیم و جدید آن با یکدیگر سازگارند.
- **Blue-Green Deployment:** مناسب یک سامانه حساس و دارای ظرفیت کافی، که بازگشت سریع به محیط قبلی اهمیت زیادی دارد.
- **Canary Deployment:** مناسب انتشار یک قابلیت پرریسک در سرویسی با کاربران زیاد و امکان پایش نرخ خطا و زمان پاسخ، تا ابتدا اثر آن بر تعداد کمی از کاربران بررسی شود.

#### ۲. تغییر ناسازگار ساختار پایگاه داده در Rolling Update

در زمان اجرای هم‌زمان دو نسخه، حذف ستونی که نسخه قدیمی هنوز به آن وابسته است باعث شکست Queryهای آن نسخه و احتمال شکست پردازش درخواست‌ها می‌شود.

برای جلوگیری از این وضعیت می‌توان از روش Expand and Contract استفاده کرد: ابتدا تغییر سازگار مانند اضافه کردن ستون جدید را اعمال می‌کنیم و ستون قبلی را حفظ می‌کنیم. سپس داده‌های موجود را منتقل کرده و خواندن و نوشتن داده‌ها را در دوره گذار با هر دو ساختار سازگار نگه می‌داریم. پس از استقرار کامل نسخه جدید و پایان بازه‌ای که نیاز به Rollback داریم، وابستگی و ستون قدیمی را حذف می‌کنیم.

بازگرداندن Image قبلی به‌تنهایی کافی نیست؛ زیرا ساختار یا داده‌های دیتابیس ممکن است دیگر با نسخه قبلی سازگار نباشند. برای بازگشت امن باید سازگاری Migration حفظ شود یا برنامه بازیابی جداگانه برای دیتابیس، با توجه به داده‌هایی که بعد از استقرار ثبت شده‌اند، وجود داشته باشد.

#### ۳. جلوگیری از تغییر مخرب وابستگی Job انتشار در Pull Request

با حذف وابستگی انتشار به تست‌ها، ممکن است Job انتشار قبل از اتمام تست‌ها یا حتی با شکست آن‌ها، نسخه معیوب را در Registry منتشر کند. در نتیجه CI دیگر نقش دروازه کنترل کیفیت را ندارد و ممکن است نسخه معیوب به محیط استقرار برسد.

دو روش برای جلوگیری از ادغام چنین تغییری عبارت‌اند از:

1. **Branch Protection یا Ruleset و Required Status Checks:** شاخه مقصد را محافظت می‌کنیم، ادغام از طریق Pull Request را الزامی کرده و موفقیت بررسی‌های CI (مانند تست‌ها و کنترل وابستگی‌های Workflow) را شرط ادغام قرار می‌دهیم. بررسی کنترل وابستگی باید از تعریف مورد اعتماد و مستقل از تغییر پیشنهادی PR استفاده کند. محدودیت: اگر بررسی‌ها در همان Workflow قابل تغییر باشند، صرف سبز بودن آن‌ها تضمین نمی‌کند که تست‌ها واقعاً اجرا شده‌اند؛ امکان دور زدن قواعد نیز نباید به توسعه‌دهندگان عادی داده شود. ([مستندات](https://docs.github.com/en/repositories/configuring-branches-and-merges-in-your-repository/managing-protected-branches/about-protected-branches))
2. **CODEOWNERS و بازبینی اجباری:** برای مسیر `.github/workflows/` و خود فایل CODEOWNERS مالک مشخص می‌کنیم و تأیید مالک کد را برای ادغام PR الزامی قرار می‌دهیم. با باطل کردن تأییدهای قبلی پس از Push جدید، تغییرات بعدی نیز بازبینی می‌شوند. محدودیت: بازبینی انسانی زمان‌بر و مستعد اشتباه است و به‌تنهایی صحت عملکرد CI را ثابت نمی‌کند. ([مستندات](https://docs.github.com/en/repositories/managing-your-repositorys-settings-and-features/customizing-your-repository/about-code-owners))

استفاده هم‌زمان از بررسی خودکار و بازبینی فایل Workflow، احتمال ورود چنین تغییری را کاهش می‌دهد.

#### ۴. مقایسه GitHub Pages و استقرار کانتینری پشت Nginx

| معیار | GitHub Pages | کانتینر پشت Nginx |
| --- | --- | --- |
| هزینه | برای مخزن عمومی در پلن رایگان GitHub، به سرور اختصاصی نیاز ندارد. | نیازمند زیرساخت اجرا، منابع پردازشی و ذخیره‌سازی است و ممکن است هزینه میزبانی ایجاد کند. |
| نگهداری | میزبانی و مدیریت زیرساخت توسط GitHub انجام می‌شود. | نگهداری میزبان، Docker، Nginx، به‌روزرسانی امنیتی، TLS و پایش بر عهده تیم است. |
| کنترل زیرساخت | کنترل محدود روی تنظیمات سرور و نحوه پردازش درخواست‌ها. | کنترل بیشتر بر Reverse Proxy، مسیرهای API، تنظیمات شبکه، کش و سیاست‌های استقرار. |
| محدودیت اجرایی | فقط خروجی استاتیک؛ امکان اجرای Backend یا دیتابیس در Pages وجود ندارد. | علاوه بر فایل‌های استاتیک، می‌توان Backend و دیتابیس را به‌عنوان سرویس‌های جداگانه اجرا کرد. |

برای سایت نیازمند احراز هویت و ذخیره داده، معماری کانتینری مناسب‌تر است: Nginx فایل‌های Frontend را ارائه می‌دهد و درخواست‌های `/api` را به Backend هدایت می‌کند. Backend احراز هویت، کنترل دسترسی و عملیات دیتابیس را انجام می‌دهد و به PostgreSQL دارای فضای ذخیره‌سازی ماندگار متصل می‌شود. دیتابیس از اینترنت مستقیماً قابل دسترسی نیست و ارتباط کاربر با برنامه از طریق HTTPS برقرار می‌شود. در صورت جدا کردن Frontend استاتیک روی Pages، همچنان باید Backend و دیتابیس را در یک محیط مستقل میزبانی کرد.
