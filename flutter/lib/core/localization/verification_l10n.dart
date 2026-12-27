part of 'l10n.dart';

extension VerificationL10n on L10n {
  String get profilePhoneDescription => _t(
    'Confirm your number securely using WhatsApp.',
    'أكّد رقم هاتفك بأمان باستخدام واتساب.',
  );
  String get profilePhoneAction =>
      _t('Verify with WhatsApp', 'التأكيد عبر واتساب');
  String get profilePhoneInvalid =>
      _t('Please enter a valid phone number.', 'يرجى إدخال رقم هاتف صحيح.');
  String get profilePhoneUnchanged => _t(
    'This is already your current phone number.',
    'ده رقم هاتفك الحالي بالفعل.',
  );
  String get profilePasswordCheckFailed => _t(
    'Couldn’t confirm your password. Please try again.',
    'تعذّر تأكيد كلمة المرور. حاول مرة أخرى.',
  );
  String get profilePhoneSaveFailed => _t(
    'Couldn’t save your phone number. Please verify it again.',
    'تعذّر حفظ رقم الهاتف. أكّد رقمك مرة تانية.',
  );
  String get waStartingTitle => _t("Starting verification", "جاري بدء التحقق");
  String get waStartingBody => _t(
    "We're preparing your WhatsApp verification request.",
    "بنجهز طلب تأكيد رقم الهاتف عبر واتساب.",
  );
  String get waWaitingTitle =>
      _t("Waiting for verification", "في انتظار التأكيد");
  String get waWaitingBody => _t(
    "Send the prepared verification message on WhatsApp, then return here.",
    "ابعت رسالة التأكيد الجاهزة على واتساب وارجع هنا.",
  );
  String get waCheckingTitle => _t("Checking verification", "جاري التحقق");
  String get waCheckingBody => _t(
    "Checking your phone verification status.",
    "بنراجع حالة تأكيد رقم الهاتف.",
  );
  String get waSuccessTitle =>
      _t("Phone number verified", "تم تأكيد رقم الهاتف");
  String get waSuccessBody => _t(
    "Verification completed successfully. Continuing...",
    "تم التأكيد بنجاح. جاري المتابعة...",
  );
  String get waFailedTitle =>
      _t("Verification failed", "تعذّر تأكيد رقم الهاتف");
  String get waFailedBody => _t(
    "We couldn't complete your phone verification. Please try again.",
    "لم نتمكن من إكمال عملية التأكيد. حاول مرة أخرى.",
  );
  String get waExpiredTitle => _t("Verification expired", "انتهت مدة التأكيد");
  String get waExpiredBody => _t(
    "Start a new verification request to continue.",
    "ابدأ طلب تأكيد جديد للمتابعة.",
  );
  String get waOfflineTitle =>
      _t("No internet connection", "لا يوجد اتصال بالإنترنت");
  String get waOfflineBody => _t(
    "Check your internet connection and try again.",
    "تأكد من اتصالك بالإنترنت وحاول مرة أخرى.",
  );
  String get waReconnectingTitle => _t("Reconnecting", "جاري إعادة الاتصال");
  String get waReconnectingBody => _t(
    "Verification will resume when your connection returns.",
    "هنكمل عملية التأكيد لما الاتصال يرجع.",
  );
  String get waServiceTitle =>
      _t("Service temporarily unavailable", "الخدمة غير متاحة مؤقتًا");
  String get waServiceBody =>
      _t("Please try again in a moment.", "حاول مرة أخرى بعد قليل.");
  String get waLimitedTitle => _t("Too many attempts", "تجاوزت عدد المحاولات");
  String get waLimitedBody => _t(
    "Wait before requesting another verification.",
    "انتظر قبل طلب تأكيد جديد.",
  );
  String get waUnavailableTitle =>
      _t("WhatsApp unavailable", "واتساب غير متاح");
  String get waUnavailableBody => _t(
    "Install WhatsApp or enable WhatsApp links.",
    "ثبّت واتساب أو فعّل فتح روابط واتساب.",
  );
  String get waSharingTitle =>
      _t("Phone number sharing required", "مشاركة رقم الهاتف مطلوبة");
  String get waSharingBody => _t(
    "Return to the Yalla 5roga WhatsApp conversation and tap Share Contact Info to continue verification.",
    "ارجع إلى محادثة يلا خروجة على واتساب واضغط على زر مشاركة معلومات الاتصال لاستكمال التحقق.",
  );
  String get waProcessingContactTitle =>
      _t("Contact information received", "تم استلام معلومات الاتصال");
  String get waProcessingContactBody => _t(
    "Tap Resend Verification Message and send the prepared message in WhatsApp to finish verification.",
    "اضغط على إعادة إرسال رسالة التحقق وأرسل الرسالة الجاهزة في واتساب لإكمال التحقق.",
  );
  String get waPhoneMismatchTitle =>
      _t("Phone number mismatch", "رقم الهاتف غير مطابق");
  String get waPhoneMismatchBody => _t(
    "Your shared WhatsApp number does not match the number entered in the app. Please check your phone number and try again.",
    "رقم الواتساب الذي تمت مشاركته لا يطابق الرقم المسجل في التطبيق. يرجى التحقق من الرقم والمحاولة مرة أخرى.",
  );
  String get waPhoneMismatchHint => _t(
    "Use the WhatsApp account for the number you entered, or change your phone number below.",
    "استخدم حساب واتساب المرتبط بالرقم الذي أدخلته، أو غيّر رقم الهاتف بالأسفل.",
  );
  String get waInvalidTitle =>
      _t("Invalid verification session", "جلسة التأكيد غير صالحة");
  String get waInvalidBody => _t(
    "Start a new request to verify your phone number.",
    "ابدأ طلب جديد لتأكيد رقم هاتفك.",
  );
  String get waTimeoutTitle => _t("Request timed out", "انتهى وقت الطلب");
  String get waTimeoutBody => _t(
    "Check your connection and try again.",
    "راجع اتصالك وحاول مرة تانية.",
  );
  String get waInvalidPhoneTitle =>
      _t("Check your phone number", "راجع رقم الهاتف");
  String get waInvalidPhoneBody => _t(
    "Check your number and country code before trying again.",
    "تأكد من رقم الموبايل وكود الدولة قبل ما تحاول تاني.",
  );
  String get waSessionTitle => _t("Confirm your identity", "أكّد هويتك");
  String get waSessionBody => _t(
    "Go back and confirm your sign-in details.",
    "ارجع وأكّد بيانات تسجيل الدخول.",
  );
  String get waPermissionTitle =>
      _t("Verification not allowed", "التأكيد غير مسموح");
  String get waPermissionBody => _t(
    "Go back and check your account permissions.",
    "ارجع وراجع صلاحيات حسابك.",
  );
  String get waAttestationTitle =>
      _t("Couldn't verify the app", "تعذّر التحقق من التطبيق");
  String get waAttestationBody => _t(
    "Check your connection and use the latest official version of Yalla 5roga.",
    "راجع اتصالك واستخدم أحدث نسخة رسمية من يلا خروجة.",
  );
  String get waCancelledTitle =>
      _t("Verification cancelled", "تم إلغاء التأكيد");
  String get waCancelledBody =>
      _t("This request was cancelled.", "تم إلغاء الطلب ده.");
  String get waConsumedTitle =>
      _t("Verification already used", "تم استخدام التأكيد");
  String get waConsumedBody => _t(
    "This verification has already been used.",
    "التأكيد ده اتستخدم قبل كده.",
  );
  String get waStorageTitle =>
      _t("Secure storage unavailable", "تعذّر حفظ الطلب بأمان");
  String get waStorageBody => _t(
    "Unlock your device and try again.",
    "افتح قفل الجهاز وحاول مرة تانية.",
  );
  String get waInternalTitle => _t("Something went wrong", "حصل خطأ");
  String get waInternalBody => _t(
    "We couldn't process your request. Please try again later.",
    "مقدرناش ننفّذ طلبك. حاول بعد شوية.",
  );
  String get waClosingTitle =>
      _t("Cancelling verification", "جاري إلغاء التأكيد");
  String get waClosingBody => _t(
    "Please wait while we close your request.",
    "استنى لحظة لحد ما نقفل الطلب.",
  );
  String get waInstallFailedTitle =>
      _t("Couldn't open the store", "تعذّر فتح المتجر");
  String get waInstallFailedBody => _t(
    "Install WhatsApp from Google Play, then return here.",
    "ثبّت واتساب من جوجل بلاي وارجع هنا.",
  );
  String get waOpen => _t("Open WhatsApp", "افتح واتساب");
  String get waCheck => _t("Check Verification", "تحقق الآن");
  String get waCancel => _t("Cancel Verification", "إلغاء التأكيد");
  String get waChange => _t("Change Phone Number", "تغيير رقم الهاتف");
  String get waRetry => _t("Try Again", "حاول مرة أخرى");
  String get waRestart => _t("Start New Request", "ابدأ طلب جديد");
  String get waLater => _t("Try Later", "حاول لاحقًا");
  String get waReopen => _t("Open WhatsApp Again", "افتح واتساب مرة أخرى");
  String get waInstall => _t("Install WhatsApp", "تثبيت واتساب");
  String get waResend =>
      _t("Resend Verification Message", "إعادة إرسال رسالة التأكيد");
  String get waChecking => _t("Checking verification", "جاري التحقق");
  String get waPage => _t("Verify Phone Number", "تأكيد رقم الهاتف");
  String get waEntry => _t("Verify with WhatsApp", "تأكيد عبر واتساب");
  String get waTime => _t("Time remaining", "الوقت المتبقي");
  String get waRetryAfter => _t("Try again after", "إعادة المحاولة بعد");
  String get waWait =>
      _t("Please wait before trying again.", "استنى شوية قبل ما تحاول تاني.");
  String get waChat => _t("Yalla 5roga chat", "محادثة يلا خروجة");
  String get waSharePending => _t(
    "Wait for the sharing prompt in WhatsApp.",
    "استنى طلب مشاركة الرقم على واتساب.",
  );
  String get waRetryShareTitle =>
      _t("Rechecking your number", "جارٍ إعادة التحقق من رقمك");
  String get waRetryShareBody => _t(
    "We're checking whether WhatsApp shared your number. You don't need to resend the code.",
    "نتحقق الآن من مشاركة رقمك عبر واتساب. لا تحتاج إلى إعادة إرسال الكود.",
  );
  String get waShareAccepted => _t(
    "After you share your number, verification will continue automatically.",
    "بعد مشاركة رقمك، سيستمر التحقق تلقائيًا.",
  );
  String get waShareUnavailable => _t(
    "Share Contact Info is unavailable. If you can make your number visible to this chat, resend the verification message.",
    "مشاركة معلومات الاتصال غير متاحة. إذا أمكن إظهار رقمك لهذه المحادثة، أعد إرسال رسالة التحقق.",
  );
  String get waShareUnavailableTitle =>
      _t("Contact sharing unavailable", "مشاركة معلومات الاتصال غير متاحة");
  String get waSamePhone => _t(
    "Send the message from the number you entered. Never forward it.",
    "ابعت الرسالة من الرقم اللي أدخلته. ما تبعتهاش لحد تاني.",
  );
}
