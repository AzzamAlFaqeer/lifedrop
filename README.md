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

المتطلبات: Docker (لقاعدة البيانات)، Node.js 22+، Flutter 3.50+ (للتطبيق).

```bash
docker compose up -d              # PostgreSQL على المنفذ 5432
cd api
cp .env.example .env              # عدّل كلمة سر JWT
npm install
npm run migrate                   # إنشاء الجداول
npm run seed                      # بيانات تجريبية وهمية
npm run dev                       # API على المنفذ 3000
```

الاختبارات (لا تحتاج قاعدة بيانات، تعمل على pg-mem):

```bash
npm test
```

تشغيل التطبيق بعد اكتماله:

```bash
cd app
flutter pub get
flutter run                     # أو flutter run -d chrome
```

## لقطات

| التسجيل | البحث | المحادثة |
| --- | --- | --- |
| ![التسجيل](docs/screenshots/onboarding.png) | ![البحث](docs/screenshots/search.png) | ![المحادثة](docs/screenshots/chat.png) |

| سجل التبرعات والشارات | بلاغات الإشراف | الحالات |
| --- | --- | --- |
| ![التبرعات](docs/screenshots/donations.png) | ![الإشراف](docs/screenshots/moderation.png) | ![الحالات](docs/screenshots/cases.png) |

اللقطات من تشغيل فعلي للتطبيق على الويب ضد خادم التطوير بالبيانات التجريبية.

## النشر

دليل النشر على الخيارات المجانية/المنخفضة موثق في [docs/DEPLOYMENT.md](docs/DEPLOYMENT.md) — توثيق فقط، لا شيء مفعّل ولا خدمة مدفوعة.

## مبادئ ثابتة

- **الخصوصية أولاً:** رقم المتبرع لا يظهر أبداً في البحث، والمحادثة داخل التطبيق نصية فقط، ومشاركة الرقم قرار صريح لكل طرف في كل محادثة. التفاصيل في [docs/PRIVACY.md](docs/PRIVACY.md).
- **لا منطق طبي:** التوافق بين الفصائل مساعد بحث فقط؛ قرار الأهلية الطبية للمستشفى وحده.
- **بيانات تجريبية فقط:** كل البيانات في هذا المستودع مولّدة ووهمية.
- **خدمات مدفوعة:** لا شيء مدفوع. Firebase (إشعارات FCM فقط) معطّل حتى توفير بيانات المشروع؛ التطبيق يعمل كاملاً بدونه.

## المصادر الطبية والتصميمية

قرارات التصميم موثقة مع مصادرها في [docs/ARCHITECTURE.md](docs/ARCHITECTURE.md).
