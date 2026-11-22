# فحص اللايف والإصلاحات — نوفمبر 2026

الفترة: من 6 لـ 16 نوفمبر 2026. السيرفر: VPS (`api.ssm-sa.com`، المسار `/var/www/ssm/current`).

ملخص سريع:
- كل التعديلات اللي في الملف ده **مرفوعة على اللايف**.
- اتأكدت يوم 16/11 إن الـ31 ملف على السيرفر مطابقين للنسخة المحلية حرف بحرف. بعد كده اترفع ملف كمان هو `helpers.php` (بند 1.9)، والـcollection كلها اتشغلت تاني بعد الرفعة دي ونجحت.
- الـmigrations الاتنين اشتغلوا: رقم 81 بتاع 2026_11_06، ورقم 83 بتاع 2026_11_13.
- **ما اتغيّرش شكل أي response موجود.** كل الإضافات fields أو endpoints جديدة، والتطبيقات القديمة شغالة زي ما هي. الاستثناءات القليلة اللي سلوكها اتغيّر مكتوبة صراحة في قسم 5.
- **كل ده لسه ما اتعملهوش commit في git.**

---

## 1. الأخطاء اللي اتصلّحت (Bugs)

### 1.1 العميل يلغي الطلب والتاجر يقدر يقبله تاني 🔴
**المشكلة:** `PUT /customer/order/cancel` كان بيغيّر `order_status` بس، و`ssm_status` بيفضل `pending_merchant`. فالطلب الملغي كان بيفضل ظاهر للتاجر كطلب جديد، والتاجر قبله فعلًا في الاختبار (طلب 100076). وكمان التاجر ما كانش بيوصله أي حدث بالإلغاء.

**الحل:**
- الإلغاء بقى يعدّي على الـstate machine، جوه transaction وبـlock على الطلب.
- لو التاجر قبل الطلب في نفس اللحظة اللي العميل لغى فيها، الإلغاء بيترفض بنفس رد الـ403 القديم.
- **الملفات:**
  - `app/Http/Controllers/Api/V1/OrderController.php` (`cancel_order`)
  - `app/Domain/SSM/Orders/OrderTransitionMatrix.php`: سمحنا للعميل يلغي من `pending_merchant` ومن `assignment_failed`.
  - `app/Domain/SSM/Orders/DefaultOrderTransitionAuthorizer.php`: العميل يقدر يلغي طلبه هو بس.
  - `database/migrations/2026_11_06_000001_repair_customer_cancelled_orders_ssm_status.php`: صلّحت الطلبات القديمة اللي كانت متلغية من غير ما `ssm_status` يتحدّث. على اللايف اتصلّح طلبين: 100062 و100073.

### 1.2 أول إلغاء من العميل بيرجّع 500 🔴
**المشكلة:** في `OrderObserver`، الكود كان بيعمل `(string)` على `ssm_status`، وهو enum. ده كان بيوقّع **أي** تغيير حالة بالطريقة القديمة (Eloquent) على طلبات SSM، ومن ضمنها تغيير الحالة من لوحة الأدمن. التعديل كان بيتحفظ، بس الـAPI يرجّع 500، و`ssm_status` ما بيتزامنش.

**الحل:** `app/Observers/OrderObserver.php`

**كمان:** الإشعارات اللي بتتبعت بعد الإلغاء ملفوفة في `try/catch`، فلو فشلت ما بتحوّلش إلغاء نجح لـ500.

### 1.3 موافقة العميل على تسعير الصيدلية بترجّع 500 دايمًا 🔴
**المشكلة:** الكود كان بيكتب في عمود `details_count`، والعمود ده مش موجود في جدول `orders`. ده اتأكد من لوجز السيرفر (`Unknown column 'details_count'`).

**الحل:**
- `app/Actions/SSM/Pharmacy/PriceAndCreatePharmacyOrderAction.php`
- رفض الطلب لأسباب تشغيلية بقى يرجّع 422 `pharmacy_quote_not_actionable` بدل 500. ده في `app/Http/Controllers/Api/V1/SsmCustomerMobileContractController.php`.

### 1.4 الـquote بيقول سعر والطلب بيتعمل بسعر تاني 🟠
**المشكلة:** الـquote قال 103 والطلب اتعمل بـ107. الـquote كان بيتجاهل ضريبة المتجر (5%)، وبيقرّب لخانتين، مع إن السيستم متظبط على 0 خانات.

**الحل:** `quote()` في `SsmCustomerMobileContractController.php` بقى يحسب بنفس معادلة `place_order` بالظبط.

### 1.5 رسوم توصيل الصيدلية في المنصورة 120 ريال 🟠
**المشكلة:** "زيادة رسوم التوصيل" في المنطقة **نسبة مئوية** (120%)، وخدمة تسعير الصيدلية كانت بتعاملها كـ120 ريال ثابتة.

**الحل:**
- المناطق السعودية اللي ليها رسوم ثابتة (تربة، العلاوة، الحائرية، القويعية، الحشرج) فضلت زي ما هي.
- باقي المناطق بقت تتحسب زي الطلب العادي بالظبط:
  1. المسافة بين الصيدلية والعميل × سعر الكيلو.
  2. حد أدنى وحد أقصى.
  3. زيادة المنطقة كنسبة.
- النتيجة على اللايف: **33 ريال** بدل 120.
- **الملفات:** `app/Services/SSM/Pharmacy/SsmPharmacyPricingService.php` و`app/Actions/SSM/Pharmacy/CreateSsmPharmacyRequestAction.php`.

### 1.6 الطلب الكاش بيفضل `unpaid` بعد التسليم 🟠
**الحل:** لما السواق يأكد إنه استلم الكاش، الطلب بيبقى `payment_status = paid`، زي السيستم القديم. مديونية السواق للمنصة لسه متسجلة في دفتر الـCOD زي ما هي.

**الملفات:**
- `app/Actions/SSM/Driver/CompleteDeliveryAction.php`
- `tests/Feature/SsmCodLedgerTest.php`: الاختبار كان متوقع `unpaid`، فعدّلته لـ`paid`.

### 1.7 ساعات عمل المتجر كانت بتتقارن بتوقيت UTC 🟠
**المشكلة:** متجر بيقفل 11 بالليل كان بيفضل مفتوح لحد 2 الفجر بتوقيت الرياض.

**الحل:**
- الساعات بقت تتحسب بتوقيت `Asia/Riyadh`، من إعداد جديد اسمه `SSM_STORE_HOURS_TIMEZONE` في `config/ssm.php`.
- الإعداد ده مستقل عن إعداد البيزنس القديم `US/Central`.
- **الملف:** `app/Models/Store.php`

### 1.8 أداء البحث عن سواق (N+1)
**المشكلة:** وقت الـdispatch كان بيعمل query منفصلة لموقع كل سواق.

**الحل:** المواقع كلها بتتجاب في 4 queries ثابتة مهما كان عدد السواقين. على بيانات اللايف (16 سواق) الطريقة القديمة عملت 36 query والجديدة عملت 4، والنتيجة متطابقة.

**الملفات:** `app/Domain/SSM/Dispatch/DriverLocationRepository.php` (`latestMany`) و`app/Domain/SSM/Dispatch/NearestEligibleDriverSelector.php`.

### 1.9 أخطاء Firebase في اللوجز لعملاء ما عندهمش موبايل متسجّل
**المشكلة:** كل الـ13 خطأ Firebase اللي في اللوجز كان سببهم إن السيستم بيبعت push لعميل ما عندوش FCM token، وFirebase بترد "Recipient of the message is not set". ده كان بيضيف سطر خطأ في اللوج، وطلب ضايع لـGoogle بيبطّأ الـresponse.

**الحل:** لو مفيش token ولا topic، الإرسال بيتخطّى من غير ما يكلّم Firebase. فحصت كل الأماكن اللي بتبعت إشعارات، وكلها بتستخدم `token` أو `topic`، فمفيش إشعار سليم بيتمنع.

**الملف:** `app/CentralLogics/helpers.php` (`sendNotificationToHttp`)

---

## 2. الإشعارات اللي اتضافت

### 2.1 دورة الصيدلية
قبل كده العميل ما كانش بيعرف إن الصيدلية سعّرت أو رفضت، والصيدلية ما كانتش بتعرف رد العميل. دلوقتي الإشعار بيوصل في الـinbox وعلى الـWebSocket وكـpush.

| الحدث | بيوصل لمين | النوع |
|---|---|---|
| الصيدلية سعّرت | العميل | `ssm.pharmacy.request_quoted` |
| الصيدلية رفضت | العميل | `ssm.pharmacy.request_rejected` |
| العميل وافق على السعر | الصيدلية | `ssm.pharmacy.quote_accepted` |
| العميل رفض السعر | الصيدلية | `ssm.pharmacy.quote_rejected` |

التسعير بيبعت إشعار من الأماكن التلاتة: `/vendor/pharmacy-requests/{id}/quote` و`/vendor/pharmacy-requests/{id}/price` ولوحة الصيدلية على الويب (Filament).

**الملفات:**
- `app/Events/SSM/PharmacyRequestStatusChanged.php` (جديد)
- `app/Enums/SSM/SsmNotificationType.php`
- `app/Listeners/SSM/PersistSsmNotifications.php`
- `app/Providers/EventServiceProvider.php`
- `app/Http/Controllers/Api/V1/SsmMerchantMobileContractController.php`
- `app/Http/Controllers/Api/V1/SsmCustomerMobileContractController.php`
- `app/Http/Controllers/Api/V1/Ssm/Merchant/PharmacyRequestController.php`
- `app/Filament/Merchant/Resources/MerchantPharmacyRequestResource.php`
- `resources/lang/ar/ssm.php` و`resources/lang/en/ssm.php`

### 2.2 طرود المستودع (اللي الأدمن بيعملها للعميل)
| الحالة | قبل | دلوقتي |
|---|---|---|
| وصل المستودع (من الأدمن أو من الـExcel import) | ❌ | ✅ `ssm.parcel.arrived` |
| خرج للتوصيل | ✅ | ✅ |
| فشل التوصيل | ❌ | ✅ `ssm.parcel.delivery_failed` |
| رجع المستودع | ❌ | ✅ `ssm.parcel.returned_to_warehouse` |
| اتسلّم | ✅ | ✅ |

- **الطرد اللي مش مربوط بحساب:** الإشعار بيوصل للعميل اللي رقم تليفونه هو نفس رقم المستلم.
- **الطرد اللي فشل ورجع واتبعت تاني:** كل مرحلة بتبعت إشعار جديد، من غير ما يتكرر إشعار لنفس الخطوة.

**الملفات:** `PersistSsmNotifications.php` و`SsmNotificationType.php` و`EventServiceProvider.php` وملفات اللغة.

---

## 3. مميزات جديدة

### 3.1 زرار "متاح لاستقبال الطلبات" في تطبيق التاجر
الزرار ليه 3 حالات، وكل حالة بتفضل **لحد ما التاجر يغيّرها بنفسه**:

| `mode` | العميل يقدر يطلب؟ | ساعات العمل |
|---|---|---|
| `open` | أيوه، حتى برّه الساعات | بيتجاهلها |
| `closed` | لأ، حتى جوه الساعات | بيتجاهلها |
| `schedule` | جوه الساعات بس | بيمشي عليها |

**الـEndpoints:**
- `GET /vendor/availability`: حالة الزرار.
- `POST /vendor/availability` وفيه `{"mode": "open|closed|schedule"}`.
- `POST /vendor/update-active-status`: الـendpoint القديم لسه شغال. `is_open: true` يعني `open`، و`false` يعني `closed`، ومن غير body بيقلب الحالة.
- `GET/PUT /vendor/working-hours`: زي ما هو، وزاد عليه `availability` وبقى يرجّع `timezone` = `Asia/Riyadh`.

**الملفات:**
- `database/migrations/2026_11_13_000001_add_ssm_ignore_schedule_to_stores_table.php` (عمود `stores.ssm_ignore_schedule`)
- `app/Models/Store.php`
- `app/Actions/SSM/Merchant/UpdateStoreStatusAction.php`
- `app/Http/Controllers/Api/V1/Ssm/Merchant/StoreController.php`
- `app/Http/Controllers/Api/V1/Ssm/Merchant/ScheduleController.php`
- `routes/api/v1/ssm_merchant.php`

### 3.2 بيانات الدعم في تطبيق العميل
- **الـEndpoint:** `GET /customer/support-info`، من غير توكن.
- **بيرجّع:** `business_name` و`phone` و`whatsapp` و`email` و`address` و`working_hours` و`faqs`.
- **مصدر البيانات:** إعدادات المنصة في لوحة الأدمن. الـ`faqs` بتيجي من إعداد اسمه `customer_support_faqs` (JSON list)، ولحد ما يتحط بترجع `[]`.

**الملفات:** `app/Http/Controllers/Api/V1/Ssm/CustomerSupportController.php` (جديد) و`routes/api/v1/ssm_customer.php`.

### 3.4 عرض طرد C2C للسواق بقى فيه العنوان (قرار 16/11)
**قبل:** السواق كان بيشوف المنطقة والمكان التقريبي بس لحد ما يقبل.

**دلوقتي:** العرض فيه `pickup` و`dropoff`، وكل واحد منهم فيه العنوان كامل، والدبوس بالظبط، وتفاصيل العنوان (المبنى والدور والشقة).
- **فضل مخفي لحد القبول:** أسماء المرسل والمستلم وأرقام تليفوناتهم.
- **التطبيق:** الـfields القديمة (`pickup_area` و`dropoff_area` و`destination_area`) لسه موجودة، فالتطبيق مش هيتأثر.
- **التغيير بيظهر في:** `GET /delivery-man/c2c-parcels/offers` و`GET /delivery-man/active-offer`.

**الملفات:** `app/Services/SSM/C2cParcels/C2cParcelPresenter.php` و`tests/Feature/SsmC2cParcelTest.php`. الاختبار اتعدّل لأنه كان متوقع إن العنوان مخفي.

### 3.5 تحديث لحظي لحالة طرود الإدارة عند العميل
**قبل:** طرود الإدارة ما كانش ليها حدث لحظي على الـWebSocket، عكس الطلبات وطرود C2C. شاشة الطرد المفتوحة ما كانتش بتتحدث لوحدها.

**دلوقتي:**
- **الحدث اللحظي:** مع كل تغيير في حالة الطرد، بيتبعت `ssm.parcel.status_changed` على قناة العميل `private-customer.{id}`، سواء التغيير جه من الأدمن أو من السواق.
- **محتوى الحدث:** `parcel_id` و`parcel_tracking_number` و`parcel_status` و`previous_status`، و`status_label` بالعربي والإنجليزي، و`status_version` (رقم بيزيد مع كل تغيير، عشان التطبيق يتجاهل أي حدث يوصل متأخر).
- **مين بيستلمه:** صاحب الحساب، ولو الطرد مش مربوط بحساب بيوصل للعميل اللي رقم تليفونه هو نفس رقم المستلم.

**شاشات الطرود (إضافات، من غير ما يتشال حاجة):**
- `GET /customer/parcels`: كل طرد بقى فيه `status_label`.
- `GET /customer/parcels/{id}`: فيه `status_label`، و`tracking_steps` جاهزة للرسم. كل خطوة فيها `status` و`label` و`done` و`current` و`at`. ولو التوصيل فشل أو الطرد رجع المستودع، الخطوات دي بتظهر في مكانها.

**اتجرّب على اللايف** على الطرد 23 لعميل الاختبار: الأدمن أنشأه وعيّن له السواق 4، وبعدين السواق بدأ التوصيل، وبعدين سلّمه بكود العميل.
- **في كل مرحلة:** وصل `ssm.parcel.status_changed` وإشعار `ssm.notification.created` لحظيًا.
- **الـinbox:** فيه الإشعارات التلاتة.
- **شاشة الطرد:** بتعرض الحالة والخطوات صح في كل مرحلة.
- **السيرفر:** صفر أخطاء.

**الملفات:**
- `app/Models/SsmParcel.php` (`statusLabel` و`trackingSteps` و`notifiableCustomerId`)
- `app/Listeners/SSM/PublishParcelRealtime.php` (جديد)
- `app/Providers/EventServiceProvider.php`
- `app/Http/Controllers/Api/V1/Ssm/CustomerParcelController.php`
- `tests/Feature/SsmParcelRealtimeTest.php` (3 اختبارات)

### 3.6 شاشة "طلباتي": الطرود مدموجة مع الطلبات
**قبل:** الطلبات والطرود كانوا منفصلين، والطرود مش ظاهرة في "طلباتي" خالص.

**دلوقتي:** نفس الـendpoints اللي الشاشة بتستخدمها، وزاد عليها مفتاحين جداد. الـ`orders` والـ`pharmacy_requests` زي ما هم بالظبط:
- **`GET /customer/order/running-orders` (الحالية)** و**`GET /customer/order/list` (السابقة):**
  - `parcels`: طرود الإدارة وطرود C2C الخاصة بالعميل. الحالية فيها اللي لسه ما خلصش، والسابقة فيها اللي اتسلّم أو اترجع أو اتلغى.
  - `feed`: قايمة واحدة فيها الطلبات وطلبات الصيدلية والطرود، مترتبة من الأحدث. كل كارت فيه:
    - `kind`: نوعه، واحد من `order` أو `pharmacy_request` أو `parcel` أو `c2c_parcel`.
    - `title` و`reference` و`status`.
    - `status_label`: الحالة مكتوبة بالعربي جاهزة، زي "بانتظار المتجر" و"قيد التوصيل" و"تم التسليم".
    - `is_current` و`amount` و`currency` و`items_count` و`created_at`.
    - `details_path`: الشاشة اللي الكارت يفتحها.
- **الطرود بتظهر في الصفحة الأولى بس**، عشان ما تتكررش مع الـpagination.
- **الطرود اللي مش مربوطة بحساب:** بتظهر للعميل اللي رقم تليفونه هو نفس رقم المستلم، وطرد C2C بيظهر للمرسل وللمستلم.
- **لو حصل أي خطأ في جزء الطرود**، شاشة الطلبات بتشتغل عادي من غيرها.

**اتجرّب على اللايف:** الحالية فيها اللي مفتوح بس، والسابقة فيها 10 طلبات و6 طرود (إدارة وC2C) مترتبين بالتاريخ، والصفحة التانية من غير تكرار.

**الملفات:** `app/Services/SSM/CustomerActivityFeed.php` (جديد) و`app/Http/Controllers/Api/V1/OrderController.php` و`tests/Feature/SsmCustomerActivityFeedTest.php`.

### 3.7 تايمر الرحلة: تنبيه الأدمن بالرحلات المتأخرة وإغلاقها
**القرار:** لو الرحلة عدّت **60 دقيقة** من وقت ما المندوب استلم، الأدمن بيوصله تنبيه، وهو اللي يقفلها بنفسه. السيستم ما بيقفلش أي رحلة لوحده.
- **المدة:** متظبطة من `SSM_TRIP_OVERDUE_MINUTES`، والافتراضي 60.

**الاكتشاف:** فيه أمر بيشتغل كل دقيقة اسمه `ssm:flag-overdue-trips`، وبيدوّر على 3 أنواع:

| النوع | الحالات اللي بيدوّر فيها | بداية الحساب |
|---|---|---|
| الطلبات | `picked_up` و`out_for_delivery` | وقت الاستلام من سجل الحالات |
| طرود C2C | `picked_up` و`out_for_delivery` | `picked_up_at` |
| طرود الإدارة | `OUT_FOR_DELIVERY` | `dispatched_at` |

**التنبيه:** إشعار `ssm.trip.overdue` لكل أدمن، بيتبعت مرة واحدة بس لكل رحلة.

**صفحة "الرحلات المتأخرة" في لوحة الأدمن:**
- موجودة في قسم العمليات، وجنبها عدّاد أحمر بعدد الرحلات المتأخرة.
- فيها نوع الرحلة ورقمها، والمندوب وتليفونه، ووقت الاستلام، ومدة التأخير، وطريقة الإغلاق، وزرار "فتح الرحلة".
- بتتحدث لوحدها كل 30 ثانية.

**الإغلاق من صفحة الرحلة:**

| النوع | الإغلاق | اللي بيحصل |
|---|---|---|
| طلب | زرار جديد "إغلاق الرحلة (تعذر التوصيل)" | الطلب بيتقفل كتعذر توصيل، والمندوب بيتفك منه، والعميل والتاجر بيوصلهم إشعار، وبيتسجل بلاغ على المندوب. ولو الطلب اتسلّم فعلًا، الأدمن يستخدم "إصدار رمز التسليم" بدل كده. |
| طرد إدارة | زرار جديد "إغلاق الرحلة (تعذر التوصيل)" | الطرد بيتسجل تعذر توصيل والعميل بيوصله إشعار، والطرد بيفضل مع المندوب لحد ما يرجّعه المستودع. |
| طرد C2C | زرار "بدء الإرجاع" الموجود قبل كده | الطرد بيرجع للمرسل. |

**صلاحية الأدمن:** اتضافت للأدمن صلاحية واحدة بس في الـstate machine، وهي إلغاء الطلب بعد ما المندوب يستلمه. الأدمن ما يقدرش يلغي قبل الاستلام، ولا يعمل الطلب "اتسلّم".

**اتجرّب على اللايف:**
- **الاكتشاف:** لقى رحلتين متأخرتين حقيقيتين، والأدمن وصله التنبيه عن الاتنين:
  - طرد C2C رقم 13 (`C2C-261112-MPZXNA`)، مع المندوب من 4 أيام.
  - طلب #4، بيانات اختبار قديمة من سبتمبر.
- **الصفحة:** اتعرضت صح كأدمن مسجّل دخول.
- **زرار الإغلاق:**
  - طلب اختبار 100105: بقى `cancelled`، والمندوب اتفك منه (عدد طلباته رجع 0)، والعميل وصله "تم إلغاء الطلب".
  - طرد اختبار 24: بقى `FAILED_DELIVERY` والعميل وصله "تعذر توصيل الطرد". وبعدين المندوب رجّعه المستودع، والعميل وصله "عاد الطرد إلى المستودع".
- **السيرفر:** صفر أخطاء.

**الملفات:**
- `config/ssm.php`
- `app/Actions/SSM/Admin/GetOverdueTripsAction.php` (جديد)
- `app/Events/SSM/TripOverdue.php` (جديد)
- `app/Console/Commands/FlagOverdueTrips.php` (جديد)
- `app/Console/Kernel.php`
- `app/Listeners/SSM/PersistSsmNotifications.php`
- `app/Enums/SSM/SsmNotificationType.php`
- `app/Providers/EventServiceProvider.php`
- `app/Domain/SSM/Orders/OrderTransitionMatrix.php`
- `app/Domain/SSM/Orders/DefaultOrderTransitionAuthorizer.php`
- `app/Actions/SSM/Admin/AdminCloseOverdueOrderAction.php` (جديد)
- `app/Actions/SSM/Parcel/FailParcelDeliveryAction.php`
- `app/Filament/Resources/SsmOrderResource/Pages/ViewSsmOrder.php`
- `app/Filament/Resources/SsmParcelResource/Pages/ViewSsmParcel.php`
- `app/Filament/Pages/SsmOverdueTrips.php` (جديد)
- `resources/views/filament/pages/ssm-overdue-trips.blade.php` (جديد)
- `app/Providers/Filament/AdminPanelProvider.php`
- ملفات اللغة
- `tests/Feature/SsmOverdueTripsTest.php` (5 اختبارات)

### 3.8 زرار "لاحقًا" في عرض طرد C2C للسواق
السيرفر ما كانش بيبعت خيار "لاحقًا" أصلًا. العرض فيه `allowed_actions: ["accept","reject"]` بس، ولو السواق ما عملش حاجة، العرض بيخلص وقته وبيروح للسواق اللي بعده تلقائي كل 15 ثانية (`ssm:c2c-parcels-sweep`)، وده شغال على اللايف. يعني شيل الزرار ده تعديل في التطبيق بس.

### 3.3 الإجمالي في طلب الصيدلية المسعّر
`total_amount` كان بيرجع `null` لحد ما الطلب يتعمل، فالعميل ما كانش بيشوف الإجمالي وهو بيقرر يوافق ولا لا. دلوقتي بيرجع علاج + توصيل، وده نفس المبلغ اللي الطلب بيتعمل بيه بعد الموافقة.

**الملفات:** `app/Http/Controllers/Api/V1/Ssm/CustomerPharmacyRequestController.php` و`Ssm/Merchant/PharmacyRequestController.php`.

---

## 4. اللي اتجرّب على اللايف واشتغل صح (من غير تعديل)

- **دورة الطلب العادي كاملة:**
  1. تسجيل العميل، والعنوان، والسلة، والـquote، وإنشاء الطلب.
  2. التاجر يقبل ويجهّز ويخلّي الطلب جاهز.
  3. عرض للسواق، والسواق يقبل ويستلم ويخرج للتوصيل.
  4. تتبع موقع السواق لحظة بلحظة.
  5. التسليم بـOTP، وتسجيل الـCOD، وتقييم العميل.
- **دورة الصيدلية كاملة:** رفع روشتة. العميل والصيدلية بينزّلوا نفس الصورة بايت ببايت، وعميل تاني أو حد مش مسجّل بياخد 404 أو 401. ملفات PDF وPHP اترفضت. التسعير والموافقة والتوصيل بالسواق كلهم شغالين.
- **طرود C2C كاملة مع السواق:** عرض وقبول، ثم وصول للاستلام واستلام، ثم توصيل، ثم تسليم بـOTP. ومعاها الإلغاء، وحماية العميل التاني (404).
- **الاشتراكات:** الباقات والاشتراك الحالي والسجل وطلب الشراء.
- **الـWebSocket (Pusher eu):** كل الأحداث بتوصل لحظيًا. صلاحيات القنوات سليمة: محدش يقدر يشترك في قناة عميل تاني أو تاجر أو سواق أو قناة الأدمن، وبيرجّع 403.
- **الـRace condition:** 5 ضغطات "قبول" في نفس اللحظة على نفس العرض، واحدة بس نجحت والباقي رجّع 409. وفيه unique index في الداتا بيز بيضمن إن طلب واحد ما يتقبلش مرتين.
- **الـIdempotency:** نفس الـkey بيرجّع نفس الطلب، و`body` مختلف بنفس الـkey بيرجّع 409.

---

## 5. حاجات سلوكها اتغيّر وممكن التطبيقات تلاحظها

1. **`is_open: true` في `update-active-status`:** كان بيفتح المتجر على ساعات العمل. دلوقتي بيفتحه ويتجاهل الساعات لحد ما التاجر يقفله.
2. **كود التسليم (OTP) ما بقاش بيرجع للسواق في رد `out-for-delivery`:** الإعداد `SSM_DELIVERY_OTP_EXPOSE_TO_DRIVER=false` إنت اللي غيّرته في `.env`. العميل بياخد الكود من `delivery-otp/request` ويديه للسواق، وده الـcontract المكتوب.
3. **4 أنواع إشعارات صيدلية جديدة و2 أنواع إشعارات طرود جديدة:** ليها نفس شكل الإشعارات الموجودة بالظبط.
4. **السواق لما يحاول يقبل طلب العميل لغاه:** بقى يرجّع 422 `order-transition-invalid` بدل 200.

---

## 6. التعديلات على البيانات في اللايف

- **الطلبات 100062 و100073:** اتصلّحت بالـmigration، و`ssm_status` بقى `cancelled`.
- **السواق التجريبي رقم 4** (`ssm.mansoura.driver.test@ssm.test`): اتغيّر الباسورد بموافقتك. عليه رصيد كاش من طلبات الاختبار، ولازم يتسوّى من صفحة تسويات الكاش.
- **طلب الاشتراك رقم 3** (عميل الاختبار 10012): اتلغى.
- **بيانات الاختبار** كلها على عميل الاختبار 10012 والصيدلية رقم 19:
  - الطلبات من 100075 لـ100089، وكلها اتقفلت: اتلغت أو اتسلّمت.
  - طلبات الصيدلية من 6 لـ13.
  - طرود C2C: 9 و10 و14.
- **المتجر 19:** مواعيده وحالته رجعت زي ما كانت بعد الاختبارات.

---

## 7. الاختبارات (Tests)

| الملف | العدد | بيغطي |
|---|---|---|
| `tests/Feature/SsmCustomerCancelStateMachineTest.php` (جديد) | 6 | الإلغاء، والـrepair migration، وإصلاح الـObserver |
| `tests/Feature/SsmDriverLocationBatchTest.php` (جديد) | 1 | `latestMany` بترجّع نفس نتيجة القديمة وبعدد queries ثابت |
| `tests/Feature/SsmMerchantAvailabilityTest.php` (جديد) | 6 | الزرار والساعات والتوقيت و`support-info` |
| `tests/Feature/SsmParcelCustomerNotificationTest.php` (جديد) | 3 | إشعارات الطرود |
| `tests/Feature/SsmCodLedgerTest.php` (اتعدّل) | 5 | `paid` بعد الكاش |
| `tests/Feature/SsmFcmEmptyRecipientTest.php` (جديد) | 1 | الإشعار من غير مستلم ما بيتبعتش لـFirebase |

شغّلت يوم 16/11 كل اختبارات الملفات اللي اتعدّلت أو اللي بتعتمد عليها (12 ملف، 87 اختبار)، ونجحوا كلهم.

**اختبارات قديمة بتفشل قبل وبعد التعديلات** (مالهاش علاقة بالتعديلات، واتأكدت بتشغيلها على الكود القديم):
- اختبارات لوحة الأدمن (Filament) اللي متوقعة الواجهة بالإنجليزي، والواجهة بقت عربي.
- `SsmMerchantP0Test`: متوقع إن `delivery-man/current-orders` مش موجود، والـroute ده موجود أصلًا.
- `SsmMerchantStoreCategoryTest`: الاختبار متوقع إن `translations` يكون في الرد.
- اختبارات MySQL محتاجة Docker مش شغال محليًا.

---

## 8. التوثيق والـPostman

- **`docs/postman/SSM_NOV_2026_CHANGES.postman_collection.json`:** collection واحدة فيها كل تعديلات وإضافات الـAPI. بتتشغل بالترتيب من الأول للآخر، وكل request بيتأكد إن مفيش server error. الأقسام:
  - 1: زرار التاجر و`support-info`.
  - 2: الـquote = إجمالي الطلب، وإلغاء العميل.
  - 3: الصيدلية: الرسوم، والموافقة، والإجمالي، والإشعارات التلاتة.
  - 4: دورة التوصيل كاملة مع السواق، والكاش `paid`، والـOTP من العميل بس.
  - 5: يرجّع المتجر لساعات العمل.

  البيانات السرية (أرقام التليفونات والباسوردات) بتتبعت كـenvironment variables وقت التشغيل، ومش محفوظة في الملف.
- **`docs/postman/SSM_MERCHANT_AVAILABILITY_AND_SUPPORT.postman_collection.json`** و**`.md`:** تفاصيل الزرار والدعم.

**نتيجة التشغيل على اللايف يوم 16/11 (بعد آخر رفعة):**

| Collection | Requests | Assertions | فشل | أكواد الرد |
|---|---|---|---|---|
| `SSM_NOV_2026_CHANGES` | 65 | 168 | 0 | 56×200، 4×201، 5×422 (حالات رفض متوقعة ومقصودة)، ومعاها قسم عرض طرد C2C وقسم "طلباتي" |
| `SSM_MERCHANT_AVAILABILITY_AND_SUPPORT` | 13 | 35 | 0 | 12×200، 1×422 (متوقع) |

وفي نفس وقت التشغيل: **صفر** أخطاء في لوج Laravel، و**صفر** ردود 5xx في nginx، و**صفر** أخطاء في PHP-FPM.

**اللي مش متغطّي بـAPI:** إشعارات طرود المستودع (بتتعمل من لوحة الأدمن)، وتوقيت ساعات العمل. الاتنين ليهم PHPUnit tests.

---

## 9. النسخ الاحتياطية على السيرفر (`/var/www/ssm/backups/`)

| الملف | محتواه |
|---|---|
| `pre-fix-20261107-1418.tgz` | الإصلاحات الأولى (1.1–1.4 والإشعارات 2.1) |
| `env-20261107-1352.bak` و`business-settings-20261107-1352.json` | `.env` وإعدادات التوقيت والبلد قبل أي تعديل |
| `pre-fix2-20261107-1353.tgz` | 1.5 و1.6 |
| `pre-fix3-20261107-1511.tgz` | إشعارات `/price` وFilament |
| `pre-fix4-20261107-1513.tgz` | 3.3 |
| `pre-fix5-20261113-1927.tgz` | 1.8 |
| `pre-avail-20261113-1946.tgz` | 3.1 و3.2 و1.7 |
| `pre-parcelnotif-20261116-2208.tgz` | 2.2 |
| `pre-fcmguard-20261116-2223.tgz` | 1.9 |
| `pre-c2coffer-20261116-2234.tgz` | 3.4 |
| `pre-parcelrealtime-20261116-2241.tgz` | 3.5 |
| `pre-feed-20261116-2301.tgz` | 3.6 |
| `pre-overdue-20261116-1234.tgz` | 3.7 |

**عشان ترجّع أي خطوة:** فك الأرشيف جوه `/var/www/ssm/current`، وبعدين شغّل `sudo -u ssm php artisan optimize:clear`.

---

## 10. حاجات مفتوحة

### محتاجة قرار أو إجراء منك
1. **مفتاح Google Maps للسيرفر:** `map_api_key_server` فاضي، فعشان كده البحث في الخريطة والعنوان من الإحداثيات وخط الطريق **واقفين**. الـendpoints موجودة:
   - `/config/place-api-autocomplete`
   - `/config/place-api-details`
   - `/config/geocode-api`
   - `/config/direction-api`

   المطلوب: مفتاح عليه Places API (New) وGeocoding API وRoutes API، وتحطه في لوحة الأدمن.
2. **التوقيت والبلد في إعدادات البيزنس:** لسه `US/Central` و`US`، والمفروض يبقوا `Asia/Riyadh` و`SA`. لاحظ إن ساعات المتاجر نفسها اتصلّحت من غيرهم (1.7).
3. **`QUEUE_CONNECTION=sync`:** الإشعارات بتتبعت جوه نفس الطلب. شغالة كويس، بس لو الضغط زاد هنحتاج worker في الخلفية.
4. **ملف `SSM_PRODUCTION.postman_environment.json`:** لسه بيشاور على `ssm.husseintech.com` بدل `api.ssm-sa.com`.
5. **Commit:** التعديلات كلها لسه ما اتعملهاش commit في git.

### من ناحية تطبيقات الموبايل (مش من السيرفر)
- شاشة "تتبع الشحنة" لطرود المستودع مش بتلوّن المراحل، مع إن السيرفر بيبعت `parcel_status` و`timeline` صح. وكمان بتعرض الرقم `##22` بعلامتين #.
- خريطة شاشة "حدّد الموقع" رمادية، ودي من مفتاح Google اللي جوه التطبيق نفسه.
- رسم خط الطريق على الخريطة: السيرفر بيحسبه من `direction-api`، والتطبيق هو اللي بيرسمه.
- المتجر مفتوح ولا مقفول: التطبيق لازم يقرا `open` من بيانات المتجر، ما يحسبوش من `schedules`.
