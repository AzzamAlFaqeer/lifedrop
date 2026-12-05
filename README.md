# قطرة حياة (LifeDrop)

تطبيق تطوعي يربط طالبي التبرع بالدم بالمتبرعين المتاحين في مدينتهم، مع حماية خصوصية المتبرع أولاً. مشروع شخصي غير ربحي.

**English:** LifeDrop is a non-profit community blood-donation app: seekers post urgent needs, donors control their availability and privacy, and contact happens inside the app with explicit consent. Flutter client + Node/PostgreSQL API.

## الحالة

مشروع تحت التطوير النشط. الحالة الدقيقة وما تم التحقق منه (اختبارات منفذة، وما لم يُختبر بعد) في [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md).

## البنية

| المسار | الوصف |
| --- | --- |
| `app/` | تطبيق Flutter (عربي RTL، فاتح/داكن) |
| `api/` | واجهة REST API: Node.js + Express + PostgreSQL |
| `docs/` | المعمارية، الخصوصية، الحالة، قرارات التصميم، النشر، لقطات الشاشة |
| `.github/workflows/` | CI جاهز (اختبارات API وفحص واختبارات Flutter) — مكتوب وموثق، يعمل تلقائياً عند الرفع لـ GitHub |
| `docker-compose.yml` | PostgreSQL محلي للتطوير |

## التشغيل محلياً

المتطلبات: Node.js 22+ وFlutter 3.50+ (للتطبيق). Docker اختياري (لقاعدة بيانات حقيقية).

أسرع طريق (أمر واحد، API في الذاكرة ببيانات تجريبية + تطبيق الويب، دون Docker):

```bash
./scripts/dev.sh                  # أو: bash scripts/dev.sh — API على :3111، الويب على :8081
```

أو بالخطوات (بقاعدة PostgreSQL حقيقية):

```bash
docker compose up -d              # PostgreSQL على المنفذ 5432
cd api
cp .env.example .env              # عدّل كلمة سر JWT
npm install
npm run migrate                   # إنشاء الجداول
ALLOW_SEED=1 npm run seed         # بيانات تجريبية وهمية
npm start                         # API على المنفذ 8080 (PostgreSQL)
```

وللعمل على الواجهة دون قاعدة بيانات: `npm run dev` يشغّل API في الذاكرة ببيانات تجريبية.

الاختبارات (لا تحتاج قاعدة بيانات، تعمل على pg-mem):

```bash
npm test
```

تشغيل التطبيق:

```bash
cd app
flutter pub get
flutter run                     # أو flutter run -d chrome
```

## بناء APK عبر GitHub Actions

لا حاجة لتثبيت شيء على جهازك: من صفحة المستودع على GitHub اختر **Actions → Build APK → Run workflow**، وحدّد `api_base` (عنوان الخادم الذي يتصل به التطبيق، مثلاً `http://192.168.1.10:8080` لو كان الخادم على لابتوبك بنفس الشبكة). بعد دقائق يظهر الـ APK في صفحة التشغيل كـ artifact باسم `lifedrop-apks` (نسخة arm64 ونسخ الأخرى مقسّمة لكل معمارية لتقليل الحجم).

ملاحظات:
- الـ APK موقّع بمفتاح التصحيح (debug) — مناسب للتجربة، وليس للنشر في المتجر.
- يسمح التطبيق بـ HTTP العادي ليتصل بخادم محلي؛ استخدم HTTPS قبل أي استخدام حقيقي. (تم تصحيح غياب صلاحية الإنترنت في نسخة الإصدار؛ لم تُجرَّب النسخة المصححة على جهاز بعد.)
- نفس البناء يعمل محلياً بـ `cd app && flutter build apk --release --split-per-abi`.

## العرض / Demo

[فيديو توضيحي صامت / Silent demo video (mp4)](docs/lifedrop-demo.mp4) (1.2 MB). تسجيل شاشة للتطبيق ببيانات تجريبية اصطناعية، وليس على جهاز حقيقي. / Screen recording of the app with synthetic demo data, not recorded on a physical phone.

لا يغطيه الفيديو: التشغيل على جهاز Android حقيقي، وما لم يُختبر بعد مذكور في [docs/PROJECT_STATUS.md](docs/PROJECT_STATUS.md).

_Not covered by the video: running on a real Android device. What is not yet tested is listed in docs/PROJECT_STATUS.md._

## لقطات

| التسجيل | البحث | المحادثة |
| --- | --- | --- |
| ![التسجيل](docs/screenshots/onboarding.png) | ![البحث](docs/screenshots/search.png) | ![المحادثة](docs/screenshots/chat.png) |

| سجل التبرعات والشارات | بلاغات الإشراف | الحالات |
| --- | --- | --- |
| ![التبرعات](docs/screenshots/donations.png) | ![الإشراف](docs/screenshots/moderation.png) | ![الحالات](docs/screenshots/cases.png) |

اللقطات من تشغيل فعلي للتطبيق على الويب ضد خادم التطوير بالبيانات التجريبية.

لقطات أُنتجت تلقائياً بسير عمل `screenshots` (GitHub Actions، الويب، بيانات تجريبية، ليست من جهاز حقيقي):

| | | |
|---|---|---|
| ![ترحيب](docs/screenshots/01-onboarding.png) | ![دخول](docs/screenshots/02-login.png) | ![الحالات](docs/screenshots/03-cases.png) |
| ![بحث](docs/screenshots/04-search.png) | ![الطلبات](docs/screenshots/05-requests.png) | ![المحادثات](docs/screenshots/06-chat.png) |
| ![حسابي](docs/screenshots/07-profile.png) | | |


## النشر

دليل النشر على الخيارات المجانية/المنخفضة موثق في [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) — توثيق فقط، لا شيء مفعّل ولا خدمة مدفوعة.

## مبادئ ثابتة

- **الخصوصية أولاً:** رقم المتبرع لا يظهر أبداً في البحث، والمحادثة داخل التطبيق نصية فقط، ومشاركة الرقم قرار صريح لكل طرف في كل محادثة. التفاصيل في [docs/PRIVACY.md](docs/PRIVACY.md).
- **لا منطق طبي:** التوافق بين الفصائل مساعد بحث فقط؛ قرار الأهلية الطبية للمستشفى وحده.
- **بيانات تجريبية فقط:** كل البيانات في هذا المستودع مولّدة ووهمية.
- **خدمات مدفوعة:** لا شيء مدفوع. Firebase (إشعارات FCM فقط) معطّل حتى توفير بيانات المشروع؛ التطبيق يعمل كاملاً بدونه.

## المصادر الطبية والتصميمية

قرارات التصميم موثقة مع مصادرها في [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
