# مطبخي

تطبيق لإدارة مطبخ منزلي: شراء الخامات، الإنتاج بالوصفات، البيع، والأرصدة والأرباح. Flutter مع Supabase.

## 1. قاعدة البيانات

1. اعمل مشروع جديد على Supabase.
2. من SQL Editor شغّل `supabase/01_schema.sql`.
3. شغّل `supabase/02_data.sql` مرة واحدة لو عايز تبدأ ببيانات ملف الإكسل.
4. من Authentication ثم Sign In / Providers اقفل `Allow new users to sign up` واحفظ. الخطوة دي لازم تتعمل قبل اللي بعدها.
5. شغّل `supabase/03_users.sql` مرة واحدة.
6. من Authentication ثم Users اختار Add user واعمل حسابك انت الأول، وفعّل Auto Confirm.
7. شغّل `supabase/04_permissions.sql`. أقدم حساب بيبقى المدير، والنتيجة بتظهر آخر التشغيل.
8. من Edge Functions اختار Deploy a new function ثم Via Editor، سمّيها `users`، والصق محتوى `supabase/functions/users/index.ts`، واضغط Deploy. سيب Verify JWT مفعّل.

بعد كده كل المستخدمين بيتضافوا من شاشة "المستخدمين" جوه التطبيق، والدخول باسم المستخدم. الحساب الأول بيدخل بالإيميل لحد ما تكتب له اسم مستخدم من نفس الشاشة.

أسماء المستخدمين متسجلة في Supabase بالشكل `ahmed@matbakhi.internal`، وده نطاق داخلي مش بيستقبل رسايل. كلمة السر المنسية بيغيرها المدير من التطبيق.

9. شغّل `supabase/06_cash_report.sql` عشان تقرير حركة الفلوس.

لمسح كل الحركات والإبقاء على الخامات والمنتجات والوصفات والمستخدمين: `supabase/05_clear_transactions.sql`. المسح نهائي.

## الصلاحيات

- لكل مستخدم ولكل شاشة: يشوف، يضيف، يعدل، يحذف.
- "يشوف التكلفة والأرباح" صلاحية منفصلة.
- الصلاحيات مطبقة في قاعدة البيانات نفسها، مش في الواجهة بس.

## 2. التشغيل على الجهاز

حط رابط المشروع والـ Publishable key في `.vscode/launch.json`، وبعدها:

```
flutter pub get
```

وشغّل بـ F5 واختار Chrome.

## 3. النشر على GitHub Pages

1. اعمل Repository وارفع المشروع على فرع `main`.
2. من Settings ثم Pages خلي Source على GitHub Actions.
3. من Settings ثم Secrets and variables ثم Actions، تبويب Variables، ضيف:
   - `SUPABASE_URL`
   - `SUPABASE_KEY` (الـ Publishable key، مش الـ Secret key)
4. من تبويب Actions شغّل `deploy`، وبعد كده هيشتغل لوحده مع كل push.

الرابط هيبقى `https://USERNAME.github.io/REPO/`.

ملف `supabase/02_data.sql` فيه أسعار وكميات حقيقية، وعشان كده مستبعد في `.gitignore`.

## طريقة الحساب

- تكلفة الخامة: متوسط مرجح متحرك حسب تاريخ الشراء.
- تكلفة المنتج: الخامات المستخدمة فعلياً في إنتاجه، بمتوسط مرجح.
- الربح: المبيعات ناقص تكلفة المباع ناقص التالف وفروق الجرد.
- أي تعديل أو حذف لحركة قديمة بيعيد حساب التكلفة والأرصدة تلقائياً.
