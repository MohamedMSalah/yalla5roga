part of 'l10n.dart';

extension SettingsCopy on L10n {
  String get changePhoneSteps => _t(
    'Verify your current number, then the new one on WhatsApp.',
    'أكّد رقمك الحالي على واتساب، وبعده الرقم الجديد.',
  );
  String get settingsOn => _t('On', 'مفعّلة');
  String get settingsOff => _t('Off', 'متوقفة');
  String get settingsSystem => _t('System default', 'حسب إعدادات الجهاز');
  String get settingsPermissionLocation => _t('Location', 'الموقع');
  String get settingsPermissionContacts => _t('Contacts', 'جهات الاتصال');
  String get settingsPermissionCamera => _t('Camera', 'الكاميرا');
  String get settingsPermissionPhotos => _t('Photos', 'الصور');
  String get settingsAllowed => _t('Allowed', 'مسموح');
  String get settingsLimited => _t('Limited access', 'وصول محدود');
  String get settingsDenied => _t('Not allowed', 'غير مسموح');
  String get settingsBlocked =>
      _t('Manage in device settings', 'عدّل من إعدادات الجهاز');
  String get settingsRestricted =>
      _t('Restricted by device', 'مقيّد من الجهاز');
  String get settingsUnavailableStatus =>
      _t('Status unavailable', 'الحالة غير متاحة');
  String get settingsLocationUse => _t(
    'Find nearby places and confirm arrival',
    'للبحث عن أماكن قريبة وتأكيد الوصول',
  );
  String get settingsContactsUse =>
      _t('Find people to invite', 'لاختيار أصحابك عند إرسال الدعوات');
  String get settingsPushUse =>
      _t('Receive alerts on this device', 'لاستقبال تنبيهات على الجهاز');
  String get settingsCameraUse =>
      _t('Take a photo using the camera app', 'التقاط صورة بتطبيق الكاميرا');
  String get settingsPhotosUse =>
      _t('Only photos you choose', 'الصور اللي بتختارها بس');
  String get settingsDevicePush => _t('Device notifications', 'إشعارات الجهاز');
  String get settingsMentions => _t('Chat mentions', 'الإشارات ليك في الدردشة');
  String get settingsPriority => _t('Prioritize mentions', 'أولوية للإشارات');
  String get settingsAttendance => _t('Attendance updates', 'تغييرات الحضور');
  String get settingsReminders => _t('Event reminders', 'تذكيرات الخروجات');
  String get settingsPreview =>
      _t('Show previews on lock screen', 'عرض المحتوى على شاشة القفل');
  String get settingsBuild => _t('Build', 'رقم الإصدار');
  String get settingsLicenses =>
      _t('Open-source licenses', 'تراخيص المصادر المفتوحة');
  String get settingsDescription => _t(
    'Plan outings, invite friends and vote on places.',
    'نظّم خروجاتك، واعزم أصحابك، وصوّتوا على الأماكن.',
  );
  String get feedbackTitle => _t('Send feedback', 'ابعت ملاحظاتك');
  String get feedbackAccount => _t('Account issue', 'مشكلة في الحساب');
  String get feedbackDetails =>
      _t('Describe the issue or idea', 'اشرح المشكلة أو الفكرة');
  String get feedbackSafety => _t(
    'Leave out passwords, codes, private messages and locations. Check your screenshot before sending.',
    'ما تبعتش كلمات سر أو أكواد أو رسايل خاصة أو مواقع. راجع الصورة قبل الإرسال.',
  );
  String get feedbackDiagnostics =>
      _t('Include device and app details', 'إرفاق بيانات الجهاز والتطبيق');
  String get feedbackDiagnosticFields => _t(
    'Model, OS version, app version and build',
    'الموديل وإصدار النظام والتطبيق ورقم الإصدار',
  );
  String get feedbackAttach => _t('Attach screenshot', 'أرفق لقطة شاشة');
  String get feedbackRemove => _t('Remove screenshot', 'احذف لقطة الشاشة');
  String get feedbackImageError =>
      _t('Choose a smaller screenshot.', 'اختار صورة أصغر.');
  String get feedbackReceived => _t('Feedback received', 'وصلتنا ملاحظاتك');
  String get feedbackReference => _t('Reference number', 'رقم المتابعة');
  String get feedbackLength =>
      _t('Use 10 to 2,000 characters.', 'اكتب من ١٠ إلى ٢٠٠٠ حرف.');
  String get settingsSupportEmail => _t('Email support', 'راسل الدعم');

  String get feedbackFailure => _t(
    'Couldn’t send. Check your message and connection, then retry later.',
    'تعذر الإرسال. راجع الرسالة والاتصال وحاول لاحقًا.',
  );
  String get feedbackGeneral => _t('General feedback', 'ملاحظات عامة');

  List<(String, String)> get helpTopics => [
    (
      _t('Account and verification', 'الحساب والتحقق'),
      _t(
        'Choose Sign up and follow the prompts. Verify your number with the WhatsApp code. Never share the code.',
        'اختار إنشاء حساب واتبع الخطوات. أكّد رقمك بالكود اللي وصلك على واتساب. ما تشاركش الكود مع حد.',
      ),
    ),
    (
      _t('Saved locations', 'الأماكن المحفوظة'),
      _t(
        'Open My Locations to add or edit a point. Your first location becomes the default. You can change it later.',
        'افتح أماكني لإضافة مكان أو تعديله. أول مكان بيبقى الافتراضي وتقدر تغيّره بعد كده.',
      ),
    ),
    (
      _t('Groups and invitations', 'المجموعات والدعوات'),
      _t(
        'Create a group from Groups and invite friends. Open Invitations to accept or decline requests.',
        'أنشئ مجموعة من المجموعات واعزم أصحابك. افتح الدعوات عشان تقبل أو ترفض.',
      ),
    ),
    (
      _t('Plan an outing', 'تنظيم خروجة'),
      _t(
        'Start an outing, set its details and choose a destination or ask the group to vote.',
        'أنشئ خروجة وحدّد التفاصيل واختار المكان أو اطلب من المجموعة التصويت.',
      ),
    ),
    (
      _t('Smart Meetup', 'التجمّع الذكي'),
      _t(
        'Use Smart Meetup to find places between participants. Check location sharing if a starting point is missing.',
        'استخدم التجمّع الذكي لاقتراح أماكن بين المشاركين. لو نقطة البداية مش ظاهرة راجع مشاركة الموقع.',
      ),
    ),
    (
      _t('Directions and travel options', 'الاتجاهات ووسائل المواصلات'),
      _t(
        'Open Directions on the destination card. Choose a starting point if you have several. Google Maps receives both points and shows available routes and travel options. Times are estimates.',
        'اضغط على الاتجاهات في بطاقة الوجهة. لو عندك أكتر من مكان اختار نقطة البداية. خرائط Google بتستقبل النقطتين وبتعرض الطرق ووسائل التنقل المتاحة. الأوقات تقديرية.',
      ),
    ),
    (
      _t('Missing alerts', 'الإشعارات مش بتوصل'),
      _t(
        'Check device permission, push alerts and each category in Notifications. Check reminders and preparation time for departure alerts.',
        'راجع إذن الجهاز والإشعارات والفئات في إعدادات الإشعارات. راجع التذكيرات ووقت الاستعداد لتنبيهات التحرك.',
      ),
    ),
    (
      _t('Privacy and data', 'الخصوصية والبيانات'),
      _t(
        'Review sharing in My Locations. Email support for access, correction or deletion requests. Never email passwords or verification codes.',
        'راجع المشاركة في أماكني. راسل الدعم لطلب بياناتك أو تصحيحها أو حذفها. ما تبعتش كلمة السر أو أكواد التحقق.',
      ),
    ),
    (
      _t('Delete your account', 'حذف الحساب'),
      _t(
        'Open Edit profile, choose Delete account, review the consequences and verify your identity. Uninstalling the app leaves your account active.',
        'افتح تعديل الملف الشخصي واختار حذف الحساب. راجع التفاصيل وأكّد هويتك. إزالة التطبيق مش بتحذف حسابك.',
      ),
    ),
    (
      _t('Troubleshooting', 'حل المشاكل'),
      _t(
        'Check your connection, restart the app and retry. If the issue continues, send feedback with steps to reproduce it.',
        'راجع الاتصال وافتح التطبيق من جديد وحاول تاني. لو المشكلة مستمرة ابعت لنا خطوات ظهورها.',
      ),
    ),
  ];
}
