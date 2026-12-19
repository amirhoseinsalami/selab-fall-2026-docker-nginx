
# پاسخ سؤالات تئوری و تحلیلی

## بخش اول: صحیح و غلط (۲ نمره)

### ۱. Docker Layer و حذف Cache

**گزاره:** با تغییر یک لایه در Dockerfile، تمام لایه‌های قبلی و بعدی بدون استثنا از Cache خارج می‌شوند.

**پاسخ: غلط**

Docker Image از لایه‌های متوالی ساخته می‌شود. هنگام Build، اگر یک لایه یا ورودی‌های مؤثر بر آن تغییر کنند، Cache آن لایه و لایه‌های بعدی که به آن وابسته‌اند ممکن است نامعتبر شوند؛ اما لایه‌های قبل از آن، در صورت ثابت‌بودن ورودی‌ها، قابل استفاده مجدد هستند. استفاده از `--no-cache` باعث می‌شود مراحل Build بدون استفاده از Cache اجرا شوند.

**نکته فنی:** قرار دادن فایل‌های وابستگی و نصب آن‌ها پیش از کپی‌کردن سورس کد، باعث استفاده مجدد بهتر از Cache می‌شود.

### ۲. depends_on و service_healthy

**گزاره:** استفاده از `depends_on` به‌تنهایی تضمین می‌کند سرویس وابسته پس از آماده‌شدن کامل سرویس دیگر اجرا شود.

**پاسخ: غلط**

حالت معمول `depends_on` ترتیب شروع سرویس‌ها را مشخص می‌کند، اما لزوماً آماده‌بودن سرویس وابسته را تضمین نمی‌کند. با استفاده از شرط `condition: service_healthy`، Docker Compose برای شروع سرویس وابسته منتظر موفقیت Healthcheck سرویس موردنظر می‌ماند.

**نکته فنی:** Healthcheck باید وضعیت واقعی آمادگی سرویس را بررسی کند، نه صرفاً فعال‌بودن فرایند آن را.

### ۳. دستور EXPOSE

**گزاره:** دستور `EXPOSE` در Dockerfile به‌تنهایی پورت کانتینر را روی سیستم میزبان منتشر می‌کند.

**پاسخ: غلط**

دستور `EXPOSE` صرفاً پورت مورد استفاده برنامه داخل کانتینر را مستند می‌کند و به‌تنهایی Port Publishing انجام نمی‌دهد. برای انتشار پورت باید از گزینه `-p` در Docker یا بخش `ports` در Docker Compose استفاده شود.

**نکته فنی:** برای سرویس‌هایی که نباید مستقیماً از Host قابل دسترسی باشند، می‌توان از شبکه داخلی Docker استفاده کرد و فقط پورت Reverse Proxy را منتشر کرد.

### ۴. رفتار limit_req و burst

**گزاره:** در Nginx، پارامتر `burst` ظرفیت پذیرش درخواست‌های اضافی را مشخص می‌کند و با فعال‌بودن `nodelay` این درخواست‌ها بدون انتظار پردازش می‌شوند.

**پاسخ: صحیح**

ماژول `limit_req` نرخ درخواست‌ها را بر اساس کلید تعریف‌شده، مانند IP کاربر، محدود می‌کند. پارامتر `burst` امکان پذیرش تعداد مشخصی درخواست بیشتر از نرخ عادی را فراهم می‌کند. با `nodelay` درخواست‌های پذیرفته‌شده در محدوده Burst بدون تأخیر عمدی ارسال می‌شوند؛ درخواست‌های فراتر از ظرفیت مجاز رد خواهند شد.

**نکته فنی:** در تنظیم این پروژه، نرخ محدودیت ۱۰ درخواست در ثانیه، مقدار Burst برابر ۲۰ و کد پاسخ درخواست‌های ردشده 429 است.

---

## بخش دوم: تحلیل فنی (۸ نمره)

### ۱. امنیت اجرای Container با Non-root و لایه‌های دفاعی دیگر

اجرای کانتینر با کاربر Non-root باعث کاهش سطح دسترسی فرایند داخل کانتینر می‌شود. در صورت نفوذ به برنامه، مهاجم به‌سادگی دسترسی Root داخل کانتینر را در اختیار نخواهد داشت.

برای افزایش امنیت می‌توان از موارد زیر استفاده کرد:

- استفاده از Image کوچک و معتبر.
- حذف ابزارها و Packageهای غیرضروری.
- محدودکردن CPU و Memory.
- استفاده از Read-only Filesystem در صورت امکان.
- محدودکردن Linux Capabilities.
- عدم قراردادن رمزها و اطلاعات حساس در Dockerfile یا Image.
- جداسازی شبکه سرویس‌ها و محدودکردن دسترسی پورت‌ها.

**Trade-off:** اعمال محدودیت‌های امنیتی بیشتر ممکن است اجرای برخی برنامه‌ها یا نوشتن فایل‌های موقت را مختل کند؛ بنابراین باید با نیازهای واقعی برنامه آزمایش شوند.

### ۲. محدودیت Scaling، Connection Pool دیتابیس و State داخلی برنامه

افزایش تعداد Backend Instanceها لزوماً به معنای افزایش نامحدود ظرفیت سیستم نیست. هر Instance ممکن است Connection Pool مستقلی برای اتصال به دیتابیس داشته باشد.

برای مثال، اگر سه Instance هرکدام حداکثر ۲۰ اتصال دیتابیس ایجاد کنند، مجموع ظرفیت بالقوه اتصال آن‌ها ۶۰ اتصال خواهد بود. این مقدار باید با ظرفیت PostgreSQL و سایر مصرف‌کنندگان اتصال هماهنگ باشد.

همچنین اگر Session یا اطلاعات موقت کاربران فقط در حافظه یک Instance ذخیره شود، درخواست بعدی کاربر ممکن است به Instance دیگری برسد و به آن اطلاعات دسترسی نداشته باشد.

راهکارها:

- استفاده از دیتابیس مشترک برای داده‌های پایدار.
- استفاده از Redis یا ذخیره‌ساز مشترک برای Session و Cache موردنیاز.
- تنظیم Connection Pool متناسب با ظرفیت دیتابیس.
- استفاده از Stateless Backend تا حد امکان.

**Trade-off:** افزایش تعداد Instanceها توان پردازش را بالا می‌برد، اما مصرف منابع، تعداد اتصالات دیتابیس و پیچیدگی مدیریت State را نیز افزایش می‌دهد.

### ۳. تفاوت Liveness و Readiness و اثر قطعی دیتابیس

Liveness مشخص می‌کند آیا فرایند برنامه زنده است و امکان ادامه فعالیت دارد یا خیر. اگر Liveness ناموفق شود، سیستم مدیریت کانتینر ممکن است برنامه را Restart کند.

Readiness مشخص می‌کند آیا برنامه در شرایط فعلی آماده دریافت درخواست است یا خیر. اگر Readiness ناموفق شود، بهتر است درخواست جدیدی به آن Instance ارسال نشود.

در صورت قطع دیتابیس:

- اگر Liveness صرفاً زنده‌بودن فرایند را بررسی کند، برنامه لزوماً Restart نمی‌شود.
- اگر Readiness وابستگی دیتابیس را بررسی کند، Instance از دریافت درخواست‌های جدید خارج می‌شود.
- پس از بازگشت دیتابیس و موفق‌شدن بررسی آمادگی، Instance دوباره آماده سرویس‌دهی می‌شود.

**Trade-off:** وابسته‌کردن Liveness به دیتابیس ممکن است در زمان قطعی دیتابیس باعث Restart مکرر تمام Instanceها شود. بنابراین بررسی سلامت فرایند و آمادگی سرویس باید از یکدیگر تفکیک شوند.

### ۴. ضعف‌های Rate Limiting مبتنی بر IP و راهکارهای جایگزین

محدودسازی درخواست‌ها بر اساس IP ساده و کم‌هزینه است، اما محدودیت‌هایی دارد:

- چند کاربر ممکن است پشت یک IP مشترک یا NAT قرار داشته باشند.
- کاربر می‌تواند با تغییر IP یا استفاده از شبکه‌های مختلف محدودیت را دور بزند.
- در معماری چندسروری، محدودیت محلی هر سرور ممکن است سهمیه مشترک و دقیقی ایجاد نکند.
- اعتماد نادرست به `X-Forwarded-For` می‌تواند باعث شناسایی اشتباه IP شود.

راهکارهای جایگزین یا تکمیلی:

- محدودسازی بر اساس API Key یا شناسه کاربر.
- استفاده از Redis برای نگهداری شمارنده مشترک بین چند Instance.
- اعمال محدودیت جداگانه برای هر Endpoint.
- استفاده از Quota روزانه یا ماهانه.
- محدودیت هم‌زمانی درخواست‌ها.
- استفاده از WAF برای مقابله با الگوهای مخرب.

**Trade-off:** محدودیت مبتنی بر IP پیاده‌سازی ساده‌تری دارد؛ در مقابل، محدودیت مبتنی بر کاربر یا API Key کنترل دقیق‌تری ایجاد می‌کند، اما به احراز هویت و زیرساخت ذخیره و مدیریت سهمیه نیاز دارد.





# گزارش آزمایش پنجم: Docker و Nginx Reverse Proxy

## ۱. هدف و معماری کلی

هدف این آزمایش، کانتینرسازی برنامه، راه‌اندازی زیرساخت چندسرویسی با Docker Compose و PostgreSQL، استفاده از Nginx به‌عنوان تنها نقطه ورود، و بررسی Scaling و Load Balancing در Backend است.

معماری پیاده‌سازی‌شده شامل اجزای زیر است:

- **Frontend:** فایل‌های استاتیک برنامه که داخل Image مربوط به Nginx قرار می‌گیرند.
- **Nginx:** سرویس ورودی؛ ارائه فایل‌های Frontend، هدایت درخواست‌های `/api/` به Backend، اعمال محدودیت درخواست و ثبت Access Log.
- **Backend:** برنامه Spring Boot با پورت داخلی `8080`.
- **PostgreSQL:** پایگاه داده نسخه ۱۶ با ذخیره‌سازی پایدار از طریق Named Volume.

شبکه‌ها به این شکل از هم جدا شده‌اند:

- `edge`: ارتباط Nginx و Backend.
- `data`: ارتباط Backend و PostgreSQL؛ این شبکه داخلی است و Nginx عضو آن نیست.

در تنظیم فعلی Compose، پورت Nginx روی `127.0.0.1:18080` در میزبان منتشر می‌شود؛ Backend و PostgreSQL پورت مستقیمی روی میزبان منتشر نمی‌کنند.

## ۲. مرحله دوم: Docker Compose و PostgreSQL 

### ۲-۱. سرویس‌ها و تنظیمات زیرساخت

فایل `docker-compose.yml` شامل سه سرویس `nginx`، `backend` و `db` است. سرویس پایگاه داده از Image `postgres:16-alpine` استفاده می‌کند.

تنظیمات اصلی پیاده‌سازی:

| مورد | تنظیم انجام‌شده |
|---|---|
| پایگاه داده | `postgres:16-alpine` |
| ذخیره‌سازی پایدار | Named Volume با نام `postgres_data` در مسیر `/var/lib/postgresql/data` |
| انتشار پورت PostgreSQL روی Host | انجام نشده است |
| Healthcheck دیتابیس | `pg_isready` به‌همراه اجرای `SELECT 1` |
| وابستگی Backend | `depends_on` با شرط `service_healthy` برای دیتابیس |
| حافظه Backend | `512m` |
| CPU Backend | `1.0` |
| `container_name` برای Backend | تعریف نشده است تا امکان Scale وجود داشته باشد |
| شبکه Backend | هر دو شبکه `edge` و `data` |
| شبکه PostgreSQL | فقط `data` با ویژگی `internal: true` |
| شبکه Nginx | فقط `edge` |
| اطلاعات حساس | از متغیرهای محیطی و فایل `.env` |

رمز عبور پایگاه داده در Dockerfile قرار نگرفته و فایل `.env` نباید به Git اضافه شود. فایل نمونه تنظیمات باید با نام `.env.example` در مخزن موجود باشد.

### ۲-۲. بررسی پیکربندی و وضعیت سرویس‌ها

دستور اعتبارسنجی فایل Compose:

```powershell
docker compose config --quiet
```

**خروجی واقعی:**

```text
«بدون خطا»
```

دستور مشاهده وضعیت سرویس‌ها:

```powershell
docker compose ps
```

**خروجی واقعی:**

```text
NAME                                     IMAGE                                  COMMAND                  SERVICE   CREATED        STATUS                             PORTS
selab-fall-2026-docker-nginx-backend-1   selab-fall-2026-docker-nginx-backend   "java -jar /app/app.…"   backend   39 hours ago   Up 25 seconds (health: starting)   8080/tcp
selab-fall-2026-docker-nginx-db-1        postgres:16-alpine                     "docker-entrypoint.s…"   db        41 hours ago   Up 31 seconds (healthy)            5432/tcp
selab-fall-2026-docker-nginx-nginx-1     selab-nginx:latest                     "/docker-entrypoint.…"   nginx     39 hours ago   Up 9 seconds                       127.0.0.1:18080->8080/tcp
```

### ۲-۳. بررسی اتصال Backend به PostgreSQL

برای بررسی اتصال واقعی برنامه به پایگاه داده، وضعیت Health مربوط به Backend و دیتابیس بررسی شد.

دستورهای اجراشده:

```powershell
docker compose ps
# در صورت فعال بودن endpoint سلامت:
curl.exe -i http://localhost:18080/actuator/health
```


### ۲-۴. بررسی ماندگاری داده‌ها با Named Volume

برای بررسی ماندگاری داده، ابتدا یک رکورد آزمایشی با API برنامه ایجاد شد و سپس سرویس‌ها بدون حذف Volume متوقف و دوباره اجرا شدند.

دستورهای مورد استفاده:

```powershell
docker compose down
docker compose up -d
```

پس از راه‌اندازی مجدد، همان رکورد از API خوانده شد.

برای بررسی حذف داده‌ها همراه با Volume، دستور زیر فقط در محیط آزمایش و پس از اطمینان از قابل حذف بودن داده‌ها اجرا شد:

```powershell
docker compose down -v
```


## ۳. مرحله سوم: Nginx به‌عنوان Reverse Proxy 

### ۳-۱. نقش Nginx و مسیر درخواست‌ها

Nginx به‌عنوان تنها نقطه ورود برنامه تنظیم شده است:

- درخواست‌های `/api/` به Backend روی پورت داخلی `8080` هدایت می‌شوند.
- سایر مسیرها برای ارائه فایل‌های استاتیک Frontend استفاده می‌شوند.
- پورت منتشرشده Nginx روی میزبان `127.0.0.1:18080` است.
- فایل‌های Frontend هنگام Build در Image مربوط به Nginx کپی می‌شوند.

فایل‌ها و تنظیمات مرتبط:

```text
nginx/Dockerfile
nginx/default.conf
docker-compose.yml
```

### ۳-۲. اجرای Nginx با کاربر Non-root و قرارگیری Frontend در Image

Image پایه Nginx:

```text
nginx/nginx-unprivileged:stable-alpine
```

فایل Frontend از Build Context به مسیر زیر در Image کپی می‌شود:

```text
/usr/share/nginx/html/
```

دستور بررسی کاربر اجراکننده:

```powershell
$nginxId = docker compose ps -q nginx
docker inspect $nginxId --format 'ConfiguredUser={{.Config.User}}'
docker compose exec nginx id
```

**خروجی واقعی کاربر Nginx:**

```text
ConfiguredUser=101
uid=101(nginx) gid=101(nginx) groups=101(nginx),101(nginx)
```



### ۳-۳. بررسی Reverse Proxy و ارائه Frontend

دستورهای تست:

```powershell
# صفحه اصلی Frontend
curl.exe -i http://localhost:18080/

# یک API واقعی موجود در برنامه
curl.exe -i http://localhost:18080/api/courses
```

**نتیجه واقعی بارگذاری Frontend:**

```text
HTTP/1.1 200 OK
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:21:36 GMT
Content-Type: text/html
Content-Length: 1001
Last-Modified: Wed, 16 Dec 2026 06:55:26 GMT
Connection: keep-alive
ETag: "6b2235de-3e9"
Cache-Control: no-cache
Accept-Ranges: bytes

<!doctype html>
<html lang="fa" dir="rtl">
<head>
  <meta charset="utf-8">
  <meta name="viewport" content="width=device-width, initial-scale=1">
  <title>سامانه مدیریت درس و تکلیف</title>
  <link rel="stylesheet" href="assets/styles.css">
</head>
<body>
  <header class="app-header">
    <div class="brand">
      <h1>سامانه مدیریت درس و تکلیف</h1>
      <p class="subtitle">آزمایشگاه مهندسی نرم‌افزار دانشگاه شریف</p>
    </div>
    <div class="user-bar">
      <label for="demo-user">کاربر آزمایشی</label>
      <select id="demo-user"></select>
    </div>
  </header>

  <nav id="main-nav" class="main-nav" aria-label="ناوبری اصلی"></nav>

  <main id="app" class="app-main" aria-live="polite"></main>

  <footer class="app-footer">
    <span>نسخه آموزشی آزمایشی</span>
  </footer>

  <script type="module" src="src/main.js"></script>
</body>
</html>
```

**نتیجه واقعی هدایت API به Backend:**

```text
HTTP/1.1 400 
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:01 GMT
Content-Type: application/json
Transfer-Encoding: chunked
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: SAMEORIGIN

{"message":"کاربر آزمایشی انتخاب نشده است"}
```

### ۳-۴. مسدودسازی مسیرهای داخلی

مسیرهای مدیریتی و مستندات داخلی نباید از طریق Nginx در دسترس عمومی باشند. در تنظیمات، مسیرهای Actuator، Swagger، API Docs و H2 Console مسدود شده‌اند.

دستورهای تست:

```powershell
curl.exe -i http://localhost:18080/actuator/health
curl.exe -i http://localhost:18080/swagger-ui/index.html
curl.exe -i http://localhost:18080/v3/api-docs
curl.exe -i http://localhost:18080/h2-console
```

**خروجی واقعی تست مسیرهای داخلی:**

```text
HTTP/1.1 404 Not Found
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:20 GMT
Content-Type: text/html
Content-Length: 153
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: SAMEORIGIN

<html>
<head><title>404 Not Found</title></head>
<body>
<center><h1>404 Not Found</h1></center>
<hr><center>nginx/1.30.9</center>
</body>
</html>
HTTP/1.1 404 Not Found
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:20 GMT
Content-Type: text/html
Content-Length: 153
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: SAMEORIGIN

<html>
<head><title>404 Not Found</title></head>
<body>
<center><h1>404 Not Found</h1></center>
<hr><center>nginx/1.30.9</center>
</body>
</html>
HTTP/1.1 404 Not Found
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:21 GMT
Content-Type: text/html
Content-Length: 153
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: SAMEORIGIN

<html>
<head><title>404 Not Found</title></head>
<body>
<center><h1>404 Not Found</h1></center>
<hr><center>nginx/1.30.9</center>
</body>
</html>
HTTP/1.1 404 Not Found
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:21 GMT
Content-Type: text/html
Content-Length: 153
Connection: keep-alive
X-Content-Type-Options: nosniff
X-Frame-Options: SAMEORIGIN

<html>
<head><title>404 Not Found</title></head>
<body>
<center><h1>404 Not Found</h1></center>
<hr><center>nginx/1.30.9</center>
</body>
</html>
```

### ۳-۵. بررسی Security Headers

دو Header امنیتی زیر پیکربندی شده‌اند:

- `X-Content-Type-Options: nosniff`
- `X-Frame-Options: SAMEORIGIN`

دستور تست:

```powershell
curl.exe -I http://localhost:18080/
curl.exe -I http://localhost:18080/index.html
```

**خروجی واقعی Headerها:**

```text
HTTP/1.1 200 OK
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:47 GMT
Content-Type: text/html
Content-Length: 1001
Last-Modified: Wed, 16 Dec 2026 06:55:26 GMT
Connection: keep-alive
ETag: "6b2235de-3e9"
Cache-Control: no-cache
Accept-Ranges: bytes

HTTP/1.1 200 OK
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:22:47 GMT
Content-Type: text/html
Content-Length: 1001
Last-Modified: Wed, 16 Dec 2026 06:55:26 GMT
Connection: keep-alive
ETag: "6b2235de-3e9"
Cache-Control: no-cache
Accept-Ranges: bytes
```

### ۳-۶. بررسی Gzip و Cache

Gzip برای پاسخ‌های متنی و JSON فعال شده و حداقل اندازه پاسخ برای فشرده‌سازی در تنظیم فعلی `1024` بایت است.

دستور تست:

```powershell
curl.exe -I -H "Accept-Encoding: gzip" http://localhost:18080/
```

برای نتیجه قطعی، باید یک پاسخ متنی یا JSON با اندازه بیشتر از حداقل تعیین‌شده نیز آزمایش شود.

**نتیجه واقعی Gzip و مقدار Content-Encoding:**

```text
HTTP/1.1 200 OK
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:23:24 GMT
Content-Type: text/html
Content-Length: 1001
Last-Modified: Wed, 16 Dec 2026 06:55:26 GMT
Connection: keep-alive
ETag: "6b2235de-3e9"
Cache-Control: no-cache
Accept-Ranges: bytes
```

سیاست Cache:

- `index.html`: بدون Cache طولانی‌مدت (`no-cache`).
- فایل‌های استاتیک: Cache با مدت هفت روز.

دستورهای تست:

```powershell
curl.exe -I http://localhost:18080/index.html
```

**نتیجه واقعی Cache-Control و Expires:**

```text
HTTP/1.1 200 OK
Server: nginx/1.30.9
Date: Sat, 19 Dec 2026 07:23:52 GMT
Content-Type: text/html
Content-Length: 1001
Last-Modified: Wed, 16 Dec 2026 06:55:26 GMT
Connection: keep-alive
ETag: "6b2235de-3e9"
Cache-Control: no-cache
Accept-Ranges: bytes
```

### ۳-۷. بررسی Rate Limiting

محدودیت درخواست فقط روی مسیر `/api/` اعمال شده است:

| تنظیم | مقدار |
|---|---|
| نرخ مجاز | ۱۰ درخواست در ثانیه برای هر IP |
| Burst | ۲۰ درخواست |
| حالت Burst | `nodelay` |
| کد پاسخ درخواست‌های ردشده | `429` |

دستور نمونه برای ایجاد درخواست‌های هم‌زمان در PowerShell 7:

```powershell
1..50 | ForEach-Object -Parallel {
    curl.exe -s -o NUL -w "%{http_code}`n" http://localhost:18080/api/courses
} -ThrottleLimit 50
```


### ۳-۸. بررسی Access Log

قالب Access Log اطلاعات زیر را ثبت می‌کند:

- IP درخواست‌دهنده (`remote_addr`)
- آدرس Upstream پاسخ‌دهنده (`upstream_addr`)
- زمان کل درخواست (`request_time`)
- زمان پاسخ Upstream (`upstream_response_time`)
- کد وضعیت HTTP

دستور مشاهده Log:

```powershell
docker compose exec nginx sh -c "tail -n 30 /var/log/nginx/access.log"
```



## ۴. مرحله چهارم: Scaling و Load Balancing 

### ۴-۱. ایجاد Endpoint شناسایی Instance

Endpoint زیر برای شناسایی Backend پاسخ‌دهنده اضافه شده است:

```http
GET /api/whoami
```

پارامتر اختیاری `delayMs` امکان تأخیر کنترل‌شده در پاسخ را فراهم می‌کند:

```http
GET /api/whoami?delayMs=1000
```

شناسه Instance در پاسخ باید امکان تشخیص کانتینر پاسخ‌دهنده را فراهم کند.

### ۴-۲. اجرای سه Backend Instance

دستور Scale:

```powershell
docker compose up -d --build --scale backend=3
```

**خروجی واقعی `docker compose ps`:**

```text
NAME                                     IMAGE                                  COMMAND                  SERVICE   CREATED              STATUS                        PORTS
selab-fall-2026-docker-nginx-backend-1   selab-fall-2026-docker-nginx-backend   "java -jar /app/app.…"   backend   39 hours ago         Up 12 minutes (healthy)       8080/tcp
selab-fall-2026-docker-nginx-backend-2   selab-fall-2026-docker-nginx-backend   "java -jar /app/app.…"   backend   About a minute ago   Up About a minute (healthy)   8080/tcp
selab-fall-2026-docker-nginx-backend-3   selab-fall-2026-docker-nginx-backend   "java -jar /app/app.…"   backend   About a minute ago   Up About a minute (healthy)   8080/tcp
selab-fall-2026-docker-nginx-db-1        postgres:16-alpine                     "docker-entrypoint.s…"   db        41 hours ago         Up 12 minutes (healthy)       5432/tcp
selab-fall-2026-docker-nginx-nginx-1     selab-nginx:latest                     "/docker-entrypoint.…"   nginx     39 hours ago         Up 12 minutes                 127.0.0.1:18080->8080/tcp
```

### ۴-۳. آزمایش Round Robin

در حالت Round Robin، Nginx درخواست‌ها را بین Backendهای تعریف‌شده در Upstream توزیع می‌کند. برای آزمایش، چند درخواست واقعی به Endpoint `/api/whoami` ارسال شد و شناسه Instance پاسخ‌دهنده ثبت گردید.

دستور نمونه:

```powershell
1..30 | ForEach-Object {
    curl.exe -s http://localhost:18080/api/whoami
    Start-Sleep -Milliseconds 150
}
```

**خروجی واقعی :**

```text 
{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}{"delayMs":0,"instanceId":"de788c4b029a"}
```

### ۴-۴. آزمایش Least Connections

برای آزمایش الگوریتم Least Connections، دستور `least_conn;` در بلوک `upstream` Nginx قرار داده شد. با استفاده از پارامتر `delayMs` درخواست‌های دارای زمان پاسخ طولانی‌تر ایجاد شدند تا رفتار الگوریتم در شرایط وجود اتصال‌های هم‌زمان بررسی شود.

نمونه سناریو در PowerShell 7:

```powershell
1..15 | ForEach-Object -Parallel {
    curl.exe -s "http://localhost:18080/api/whoami?delayMs=2000"
} -ThrottleLimit 15
```

