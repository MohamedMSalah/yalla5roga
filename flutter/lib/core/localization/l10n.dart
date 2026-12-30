import 'package:flutter/widgets.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:yalla_5roga/core/utils/digit_utils.dart';

part 'verification_l10n.dart';
part 'settings_l10n.dart';

/// Single source for every on-screen string.
/// Getter names match the copy they return.
class L10n {
  String get groupCreateOutingAction => _t('Create an Outing', 'إنشاء خروجة');
  String get smartMeetupSmartSearch => _t('Smart Search', 'بحث ذكي');
  String get smartMeetupStartSearch => _t('Start Search', 'ابدأ البحث');
  String get smartMeetTitle => _t('Smart Meet', 'سمارت ميت');
  String get smartMeetupEditFilters => _t('Edit Filters', 'عدّل الفلاتر');
  String get smartMeetupResetFilters =>
      _t('Reset Filters', 'إعادة ضبط الفلاتر');
  String get smartMeetupAllCategories => _t('All categories', 'كل الأنواع');
  String get smartMeetupMaximumFairness => _t('Maximum Fairness', 'أقصى عدالة');
  String smartMeetupParticipantCount(int count) => _t(
    count == 1 ? '1 participant' : '${n(count)} participants',
    count == 1 ? 'مشارك واحد' : '${n(count)} مشاركين',
  );
  String smartMeetupUsableStarts(int count) => _t(
    count == 1
        ? '1 starting location ready'
        : '${n(count)} starting locations ready',
    count == 1 ? 'نقطة بداية واحدة جاهزة' : '${n(count)} نقاط بداية جاهزة',
  );
  String get smartMeetupPreparing =>
      _t('Checking meetup readiness…', 'بنتحقق من جاهزية المقابلة…');
  String get smartMeetupStartingSearch =>
      _t('Starting search…', 'بنبدأ البحث…');
  String get smartMeetupCancellingSearch =>
      _t('Cancelling search…', 'بنلغي البحث…');
  String get smartMeetupCheckingParticipants =>
      _t('Checking participants…', 'بنتحقق من المشاركين…');
  String get smartMeetupFindingSharedArea =>
      _t('Finding a shared search area…', 'بنحدد منطقة بحث مشتركة…');
  String get smartMeetupExpandingSearchArea =>
      _t('Expanding search area…', 'بنوسّع منطقة البحث…');
  String get smartMeetupFindingSuitablePlaces =>
      _t('Finding suitable places…', 'بندور على أماكن مناسبة…');
  String get smartMeetupRankingRecommendations =>
      _t('Ranking recommendations…', 'بنرتّب الترشيحات…');
  String get smartMeetupFrameParticipants =>
      _t('Show participant locations', 'اعرض نقاط بداية المشاركين');
  String get smartMeetupUseForOuting =>
      _t('Use for Outing', 'استخدم المكان للخروجة');
  String get smartMeetupViewDetails => _t('View Details', 'اعرض التفاصيل');
  String get smartMeetupGroupMembers => _t('Group Members', 'أعضاء الجروب');
  String get smartMeetupAllPlaces => _t('All places', 'كل الأماكن');
  String get smartMeetupAnyBudget => _t('Any budget', 'أي ميزانية');
  String get smartMeetupAnyRating => _t('Any rating', 'أي تقييم');
  String get smartMeetupMinimumRating => _t('Minimum Rating', 'أقل تقييم');
  String get smartMeetupOptimization => _t('Optimization', 'أولوية البحث');
  String get smartMeetupShortestTime => _t('Shortest Time', 'أقل وقت');
  String get smartMeetupTravelFairness =>
      _t('Travel Fairness', 'مشاوير متقاربة');
  String get smartMeetupBalancedHint => _t(
    'Balance distance and fairness for the group.',
    'وازن المسافة وتوزيعها على أعضاء الجروب.',
  );
  String get smartMeetupShortestTimeHint => _t(
    'Reduce the group’s total travel time.',
    'قلّل إجمالي وقت مشاوير الجروب.',
  );
  String get smartMeetupDistanceHint =>
      _t('Favor places closer to the group.', 'اعرض الأماكن الأقرب للجروب.');
  String get smartMeetupFairnessHint => _t(
    'Favor places at similar distances for everyone.',
    'اعرض الأماكن اللي مسافتها متقاربة لكل الأعضاء.',
  );
  String get smartMeetupApply => _t('Apply', 'تطبيق');
  String get smartMeetupNetworkRequired => _t(
    'You are offline. Connect to the internet to use Smart Meetup.',
    'إنت غير متصل بالإنترنت. اتصل بالشبكة عشان تستخدم المقابلة الذكية.',
  );
  String get smartMeetupSearching =>
      _t('Searching for places…', 'بنبحث عن أماكن…');
  String smartMeetupPlacesFound(int count) => _t(
    count == 1 ? '1 place found' : '${n(count)} places found',
    count == 1 ? 'لقينا مكان واحد' : 'عدد الأماكن اللي لقيناها ${n(count)}',
  );
  String get smartMeetupSearchFailed =>
      _t('Search couldn’t finish. Try again.', 'البحث ما كملش. حاول تاني.');
  String get smartMeetupNoPlaces =>
      _t('No suitable places found.', 'ملقيناش أماكن مناسبة.');
  String get smartMeetupNoCommonRoute => _t(
    'No place found that everyone can reach.',
    'ملقيناش مكان الكل يقدر يوصله.',
  );
  String get smartMeetupSearchAgain => _t('Search again', 'ابحث تاني');
  String get smartMeetupSearchChanged => _t(
    'Search details changed. Search again for current places.',
    'تفاصيل البحث اتغيّرت. ابحث تاني عن الأماكن المناسبة.',
  );
  String get smartMeetupSearchUnavailable =>
      _t('This search is no longer available.', 'البحث ده مبقاش متاح.');
  String get smartMeetupOutingHere => _t('Outing Here', 'اعمل خروجة هنا');
  String smartMeetupAverageTravel(int minutes) =>
      _t('${n(minutes)} min average travel', 'متوسط المشوار ${n(minutes)} د');
  String smartMeetupYourTravel(int minutes) =>
      _t('${n(minutes)} min for you', '${n(minutes)} د لمشوارك');
  String get meetupBatchSizeHint =>
      _t('10 per search · up to 50 places', '١٠ في كل بحث · حتى ٥٠ مكان');
  String get meetupRecommendationMode =>
      _t('Recommendation Mode', 'طريقة الترشيح');
  String get meetupHeroTitle =>
      _t('Find the Best Meetup Places', 'اعثر على أفضل أماكن للمقابلة');
  String get meetupHeroSubtitle => _t(
    'Find the perfect place for everyone.',
    'اعثر على المكان المناسب للجميع.',
  );
  String get meetupGroupMode => _t('Group Meetup', 'مقابلة الجروب');
  String get meetupStandaloneMode => _t('Standalone', 'مقابلة مستقلة');
  String get meetupParticipantsTitle => _t('Participants', 'المشاركون');
  String get meetupFindAction => _t('Find Meetups', 'ابحث عن أماكن المقابلة');
  String get meetupResultsTitle => _t('Meetup Results', 'نتائج المقابلة');
  String get meetupFindingTitle =>
      _t('Finding the Best Meetup…', 'بنبحث عن أفضل مكان للمقابلة…');
  String get meetupPreparingResults => _t('Preparing results', 'تجهيز النتائج');
  String get meetupOptionalFilters => _t('Optional', 'اختياري');
  String get meetupFiltersTitle => _t('Filters', 'الفلاتر');
  String get meetupNumberOfPlaces => _t('Number of Places', 'عدد الأماكن');
  String get meetupMapView => _t('Map', 'الخريطة');
  String get meetupListView => _t('List', 'القائمة');
  String get meetupSearchMoreAction =>
      _t('Search for More Places', 'ابحث عن أماكن إضافية');
  String meetupSelectedCount(int count) =>
      _t('${n(count)} selected', '${n(count)} مختار');
  String meetupCreateSelected(int count) => _t(
    'Create Outing (${n(count)} Selected)',
    'إنشاء خروجة (${n(count)} مختار)',
  );
  String get groupUpcomingOutingsTitle =>
      _t('Upcoming Outings', 'الخروجات القادمة');
  String get smartMeetup => _t('Smart Meetup', 'سمارت ميت أب');
  String get requestLocation => _t('Request setup', 'اطلب إعداد الموقع');
  String confirmLocationRequest(String name) => _t(
    'Send $name a notification to set up their starting location for this meetup?',
    'تبعت لـ $name إشعار عشان يحدد نقطة البداية للمقابلة دي؟',
  );
  String get locationRequestSent => _t('Request sent', 'تم إرسال الطلب');
  String get locationRequestUnavailable =>
      _t('Setup request unavailable.', 'طلب إعداد الموقع مش متاح.');
  String locationRequestRetryAt(String time) => _t(
    'You can request again after $time.',
    'تقدر تطلب مرة تانية بعد $time.',
  );
  String get departureReminders => _t('Departure reminders', 'تذكيرات التحرك');
  String get departurePreferenceHint => _t(
    'Enable personalized reminders for outings you’re going to.',
    'فعّل تذكيرات التحرك المخصصة للخروجات اللي هتحضرها.',
  );
  String get departurePreparationTime =>
      _t('Preparation time', 'وقت الاستعداد');
  String departureMinutes(int minutes) =>
      _t('${n(minutes)} min', '${n(minutes)} د');
  String departurePreferenceEnabled(int minutes) => _t(
    'Enabled · ${departureMinutes(minutes)} to prepare',
    'مفعّلة · ${departureMinutes(minutes)} للاستعداد',
  );
  String get departurePreferenceDisabled => _t('Disabled', 'متوقفة');
  String get departureJourney => _t('Estimated journey', 'مدة الرحلة المتوقعة');
  String get departureSuggested =>
      _t('Suggested departure', 'وقت التحرك المقترح');
  String get departureScheduled => _t('Reminder scheduled', 'تم جدولة التذكير');
  String get departureSchedule => _t('Schedule reminder', 'جدولة التذكير');
  String get departureClear => _t('Clear reminder', 'إلغاء التذكير');
  String get departureRsvpRequired => _t(
    'Mark yourself as Going to use a departure reminder.',
    'اختار إنك هتحضر عشان تستخدم تذكير التحرك.',
  );
  String get departureNotificationsDisabled => _t(
    'Enable push notifications and reminders for this account.',
    'فعّل الإشعارات والتذكيرات للحساب ده.',
  );
  String get departureRoutingUnavailable => _t(
    'Departure times will be available when journey estimates are supported.',
    'وقت التحرك هيظهر لما تقدير مدة الرحلة يبقى متاح.',
  );
  String get departureTimePassed =>
      _t('The reminder time has already passed.', 'وقت التذكير عدى.');
  String get departureAlreadySent => _t(
    'The departure reminder was already sent.',
    'تذكير التحرك اتبعت بالفعل.',
  );
  String get departureUnavailable => _t(
    'A departure reminder is unavailable for this outing.',
    'تذكير التحرك مش متاح للخروجة دي.',
  );
  String get quickMeetup => _t('Quick Meetup', 'مقابلة سريعة');
  String get meetupChooseExistingGroup =>
      _t('Choose Existing Group', 'اختار مجموعة موجودة');
  String get meetupNoGroups =>
      _t('You have no groups to choose from.', 'مفيش مجموعات تختار منها.');
  String get meetupGuest => _t('Guest', 'ضيف');
  String get meetupOwner => _t('You', 'أنت');
  String get meetupGuests => _t('Guests', 'الضيوف');
  String get meetupAddGuest => _t('Add guest', 'أضف ضيف');
  String get meetupEditGuest => _t('Edit guest', 'عدّل بيانات الضيف');
  String get meetupRemoveGuest => _t('Remove guest', 'احذف الضيف');
  String get meetupRemoveGuestConfirmation => _t(
    'Remove this guest’s starting point from the meetup?',
    'تحذف نقطة بداية الضيف من المقابلة؟',
  );
  String get meetupGuestName => _t('Name (optional)', 'الاسم (اختياري)');
  String get meetupGuestNameTooLong =>
      _t('Use up to 60 characters.', 'اكتب ٦٠ حرف أو أقل.');
  String get reviewMeetupStart =>
      _t('Review starting point', 'راجع نقطة البداية');
  String get meetupStartingPoint => _t('Starting point', 'نقطة البداية');
  String get meetupPickPoint =>
      _t('Choose a starting point', 'اختار نقطة بداية');
  String get meetupApproximatePoint => _t('Approximate point', 'نقطة تقريبية');
  String get meetupApproximateHint => _t(
    'Guest points are estimates for this meetup. They aren’t verified live locations.',
    'نقاط الضيوف تقريبية للمقابلة دي، ومش مواقع مباشرة متحقّق منها.',
  );
  String get meetupOwnerDefault =>
      _t('Your default starting point', 'نقطة بدايتك الافتراضية');
  String meetupGuestLimit(int limit) => _t(
    'This meetup has the maximum of $limit guests.',
    'وصلت للحد الأقصى للضيوف (${digits('$limit')}).',
  );
  String get meetupQuickCancelConfirmation => _t(
    'Close this meetup and clear its guest points?',
    'تقفل المقابلة وتمسح نقاط الضيوف؟',
  );
  String meetupReadyCount(int ready, int total) => _t(
    '$ready of $total members ready',
    '${digits('$ready')} من ${digits('$total')} أعضاء جاهزين',
  );
  String meetupMissingCount(int count) => _t(
    'Members needing location setup: $count',
    'الأعضاء اللي محتاجين يجهّزوا موقعهم: ${digits('$count')}',
  );
  String meetupYourName(String name) => _t('$name (you)', '$name (أنت)');
  String get meetupReady => _t('Ready', 'جاهز');
  String get meetupNeedsSetup =>
      _t('Needs location setup', 'محتاج يجهّز الموقع');
  String get meetupAreaHidden => _t('Area not shared', 'المنطقة مش معروضة');
  String get meetupMembers => _t('Group members', 'أعضاء المجموعة');
  String get meetupRoutingUnavailable =>
      _t('Routing unavailable', 'حساب المسارات مش متاح');
  String get meetupViewResults => _t('View recommendations', 'اعرض الترشيحات');
  String get meetupRefreshResults =>
      _t('Refresh recommendations', 'حدّث الترشيحات');
  String get meetupCalculating =>
      _t('Calculating recommendations…', 'جاري حساب الترشيحات…');
  String get meetupMissingInputs => _t(
    'Add a starting location to prepare recommendations.',
    'أضف نقطة بداية عشان تجهّز الترشيحات.',
  );
  String get meetupNoMatchingVenues => _t(
    'This search returned no new venues.',
    'البحث ده مارجّعش أماكن جديدة.',
  );
  String get meetupStaleResults => _t(
    'These recommendations are out of date. Refresh for the current meetup.',
    'الترشيحات دي قديمة. حدّثها عشان تشوف ترشيحات المقابلة الحالية.',
  );
  String get meetupCalculationFailed =>
      _t('Recommendations could not be calculated.', 'تعذّر حساب الترشيحات.');
  String meetupPartialResults(int count) => _t(
    '${n(count)} participants have a starting point for this search.',
    '${n(count)} من المشاركين عندهم نقطة بداية للبحث ده.',
  );
  String meetupParticipantsReady(int ready, int total) => _t(
    '$ready of $total participants ready',
    '${n(ready)} من ${n(total)} مشاركين جاهزين',
  );
  String get meetupStartSearch => _t('Search places', 'ابحث عن أماكن');
  String get meetupSearchMore =>
      _t('Search for more places', 'ابحث عن أماكن تانية');
  String get meetupSearchingFirst => _t('Finding places…', 'بنبحث عن أماكن…');
  String get meetupScanningCities => _t(
    'Checking more places in the selected governorates…',
    'بنراجع أماكن أكتر في المحافظات المختارة…',
  );
  String get meetupCheckingCandidates =>
      _t('Checking shortlisted places…', 'بنراجع الأماكن المرشحة…');
  String get meetupCheckingTravel => _t(
    'Estimating travel to shortlisted places…',
    'بنقدّر وقت المشوار للأماكن المرشحة…',
  );
  String get meetupSearchingMore =>
      _t('Searching for more places…', 'بنبحث عن أماكن تانية…');
  String get meetupCancelSearch => _t('Cancel search', 'إلغاء البحث');
  String get meetupSearchCancelled =>
      _t('Search cancelled.', 'تم إلغاء البحث.');
  String get meetupSearchExhausted => _t(
    'No more places match these filters.',
    'مفيش أماكن تانية مطابقة للفلاتر دي.',
  );
  String meetupSearchLimit(int limit) => _t(
    'Maximum of $limit places reached.',
    'وصلت للحد الأقصى وهو ${n(limit)} مكان.',
  );
  String get meetupSearchOffline => _t(
    'Reconnect to continue searching.',
    'اتصل بالإنترنت عشان تكمّل البحث.',
  );
  String get meetupSearchRoutingFailed =>
      _t('Search is temporarily unavailable.', 'البحث مش متاح مؤقتًا.');
  String meetupDiscoveredCount(int count, int limit) =>
      '${n(count)}/${n(limit)}';
  String meetupDiscoveredPlaces(int count, int limit) => _t(
    '$count of $limit places found',
    'تم العثور على ${n(count)} من ${n(limit)} مكان',
  );
  String get meetupViewRoute => _t('View route', 'اعرض المسار');
  String get meetupHideRoute => _t('Hide route', 'اخفِ المسار');
  String get meetupLoadingRoute => _t('Loading route…', 'بنحمّل المسار…');
  String get meetupSelectMapVenue =>
      _t('Select meetup place', 'اختار مكان الخروجة');
  String get meetupParticipantTravel =>
      _t('Participant travel estimates', 'تقديرات مشاوير المشاركين');
  String get meetupYourTravel => _t('You', 'أنت');
  String get meetupTravelVisibility => _t(
    'The shared area is based on geographic distance. Open a recommended place to see your own travel estimates.',
    'المنطقة المشتركة بتعتمد على المسافة الجغرافية. افتح أي مكان مرشّح عشان تشوف تقديرات مشوارك.',
  );
  String meetupEstimatedTime(String value) =>
      _t('Estimated time · $value', 'الوقت التقديري · $value');
  String meetupEstimatedRoadDistance(String value) =>
      _t('Estimated road distance · $value', 'مسافة الطريق التقديرية · $value');
  String get meetupViewPlace => _t('View place details', 'اعرض تفاصيل المكان');
  String get meetupSelectVotingPlaces =>
      _t('Select places for voting', 'اختار أماكن للتصويت');
  String get meetupVotingSelectionHint =>
      _t('Choose two to five venues.', 'اختار من مكانين لخمسة أماكن.');
  String get meetupUseVenue => _t('Use this venue', 'استخدم المكان ده');
  String get meetupUseVenues =>
      _t('Use selected venues', 'استخدم الأماكن المختارة');
  String get meetupManualLocation => _t('Choose manually', 'اختار بنفسك');
  String get meetupUnknownPrice => _t('Price unavailable', 'السعر مش متاح');
  String get meetupNoPlaceRatings => placeNotRatedYet;
  String meetupPlaceRatingSummary(double rating, int count) => _t(
    '${rating.toStringAsFixed(1)} / 5 · $count ratings',
    '${digits(rating.toStringAsFixed(1))} / ٥ · ${n(count)} تقييم',
  );
  String meetupAverageTravel(int minutes) => _t(
    'Average travel · $minutes min',
    'متوسط المشوار · ${n(minutes)} دقيقة',
  );
  String meetupMatchScore(int score) =>
      _t('$score% match', 'توافق ${n(score)}٪');
  String meetupCalculatedAt(DateTime time) => _t(
    'Calculated ${formatDate(time)} · ${formatTime(time)}',
    'اتحسبت ${formatDate(time)} · ${formatTime(time)}',
  );
  String meetupValidUntil(DateTime time) =>
      _t('Valid until ${formatTime(time)}', 'صالحة لحد ${formatTime(time)}');
  String? meetupRecommendationExplanation(String code) => switch (code) {
    'MATCHES_CATEGORY' => _t(
      'Matches your place categories',
      'من أنواع الأماكن المختارة',
    ),
    'MATCHES_BUDGET' => _t('Fits your budget', 'يناسب الميزانية'),
    'MEETS_MINIMUM_RATING' => _t(
      'Meets your minimum rating',
      'بيحقق الحد الأدنى للتقييم',
    ),
    'OPEN_AT_MEETUP_TIME' => meetupOpenAtTime,
    _ => null,
  };
  String get meetupRoutingHint => _t(
    'Check who’s ready while route estimates are unavailable.',
    'تقدر تعرف مين جاهز لحد ما حساب المسارات يبقى متاح.',
  );
  String get meetupCopyRequest =>
      _t('Copy setup request', 'نسخ طلب تجهيز الموقع');
  String get meetupSetupRequest => _t(
    'Please set a default starting location in Settings → My Locations and review automatic location permission in Settings → Location Privacy for Smart Meetup.',
    'من فضلك اختار نقطة بداية افتراضية من الإعدادات ← أماكني، وراجع إذن استخدام الموقع تلقائيًا من الإعدادات ← خصوصية الموقع لسمارت ميت أب.',
  );
  String get meetupRequestCopied =>
      _t('Setup request copied.', 'تم نسخ طلب تجهيز الموقع.');
  String get meetupPreferences => _t('Meetup preferences', 'تفضيلات المقابلة');
  String get meetupSearchGovernorates =>
      _t('Search governorates', 'محافظات البحث');
  String get meetupSearchCountry => _t('Country', 'الدولة');
  String get meetupSearchAreas => _t('Areas', 'المناطق');
  String get meetupFindArea => _t('Find an area', 'ابحث عن منطقة');
  String get meetupAllAreas => _t('All areas', 'كل المناطق');
  String meetupSelectedAreas(int count) =>
      _t('Selected areas: $count', 'المناطق المختارة: ${n(count)}');
  String get meetupAllGovernoratesHint => _t(
    'Leave empty to search all governorates in this country.',
    'سيب الاختيار فاضي عشان تبحث في كل محافظات الدولة.',
  );
  String get meetupGeographyUnavailable => _t(
    'One of the selected locations is no longer available.',
    'في مكان من الأماكن المختارة مبقاش متاح.',
  );
  String get meetupSearchStrategy => _t('Search strategy', 'طريقة البحث');
  String get meetupValidatingParticipants =>
      _t('Checking who can be included…', 'بنراجع مين ممكن يدخل في الحساب…');
  String get meetupCalculatingReachability =>
      _t('Calculating reachable areas…', 'بنحسب المناطق اللي ممكن نوصل لها…');
  String get meetupFindingSharedRegion =>
      _t('Finding a shared search area…', 'بنحدد منطقة بحث مشتركة…');
  String get meetupExpandingReachability =>
      _t('Expanding the search area…', 'بنوسّع منطقة البحث…');
  String get meetupRankingPlaces =>
      _t('Ranking the places…', 'بنرتب الأماكن المرشحة…');
  String get meetupNoSharedRegion => _t(
    'No common reachable area was found.',
    'مفيش منطقة مشتركة الكل ممكن يوصل لها.',
  );
  String get meetupUnsupportedRoutingMode => _t(
    'Routing is unavailable for one of the selected transportation modes.',
    'حساب المسارات مش متاح لإحدى وسائل المواصلات المختارة.',
  );
  String get meetupSearchRoutingInputsRequired => _t(
    'Set a starting point and allow its use to find places.',
    'حدد نقطة بداية واسمح باستخدامها عشان تلاقي أماكن.',
  );
  String get meetupSearchRoutingCoverageUnavailable => _t(
    'Routing could not reach the current starting points or venues.',
    'حساب المسارات مقدرش يوصل لنقاط البداية أو الأماكن الحالية.',
  );
  String get meetupSearchTooManyParticipants => _t(
    'Too many participants have starting locations for this search.',
    'عدد المشاركين اللي عندهم نقطة بداية أكبر من الحد المسموح.',
  );
  String get meetupSearchMatrixIncomplete => _t(
    'Some places could not be included in this search.',
    'مقدرناش نضمّ بعض الأماكن للبحث ده.',
  );
  String get meetupSearchDeadline =>
      _t('This search timed out. Try again.', 'وقت البحث خلص. جرّب تاني.');
  String meetupExcludedRoutingParticipants(int count) => _t(
    'Participants without an authorized starting location: $count',
    'المشاركون اللي مفيش نقطة بداية متاحة ليهم: ${n(count)}',
  );
  String get meetupReachableContoursUnavailable => _t(
    'Reachable areas are unavailable on the map.',
    'المناطق اللي ممكن نوصل لها مش معروضة على الخريطة.',
  );
  String get meetupSelectGovernorate =>
      _t('Select at least one governorate.', 'اختار محافظة واحدة على الأقل.');
  String get meetupWaitForGovernorate => _t(
    'The planner needs to select a governorate.',
    'صاحب المقابلة لازم يختار محافظة.',
  );
  String get meetupPlaceCategory => _t('Place category', 'نوع المكان');
  String get meetupBudget => _t('Budget', 'الميزانية');
  String get meetupRelativeBudget => _t(
    'Symbols show relative price levels.',
    'الرموز بتوضح مستوى الأسعار النسبي.',
  );
  String get meetupAffordable => _t('Affordable', 'اقتصادي');
  String get meetupModerate => _t('Moderate', 'متوسط');
  String get meetupExpensive => _t('Expensive', 'غالي');
  String get meetupPlaceRating => _t('Place rating', 'تقييم المكان');
  String get meetupAny => _t('Any', 'الكل');
  String meetupRatingThreshold(String rating) =>
      _t('$rating+', '+${digits(rating)}');
  String get meetupTravelFairness => _t('Travel fairness', 'توزيع وقت المشوار');
  String get meetupBalanced => _t('Balanced', 'متوازن');
  String get meetupBalancedHint => _t(
    'Balance overall distance with similar distances for everyone.',
    'وازن بين المسافة الإجمالية وتقارب المسافات لكل المشاركين.',
  );
  String get meetupEqualTravel => _t('Distance Fairness', 'مسافات متقاربة');
  String get meetupEqualTravelHint => _t(
    'Keep journey times close while avoiding unnecessarily long trips.',
    'قرّب أوقات المشاوير من بعض من غير مشاوير طويلة على الفاضي.',
  );
  String get meetupFastestOverall => _t('Fastest Overall', 'الأسرع إجمالاً');
  String get meetupFastestOverallHint => _t(
    'Minimize the total journey time for everyone.',
    'قلّل إجمالي وقت مشاوير كل المشاركين.',
  );
  String get meetupMaximumTravelTime =>
      _t('Maximum travel time', 'أقصى وقت للمشوار');
  String meetupTravelMinutes(int minutes) =>
      _t('$minutes min', '${digits('$minutes')} د');
  String get meetupAdditionalPriorities =>
      _t('Additional priorities', 'أولويات إضافية');
  String get meetupTopRated => _t('Top Rated', 'الأعلى تقييمًا');
  String get meetupBudgetFriendly => _t('Budget Friendly', 'أوفر سعر');
  String get meetupShortestDistance => _t('Shortest Distance', 'أقصر مسافة');
  String get meetupOpenAtTime =>
      _t('Open at meetup time', 'مفتوح وقت المقابلة');
  String get meetupResetPreferences => _t('Reset', 'إعادة ضبط');
  String get meetupApplyPreferences =>
      _t('Apply Preferences', 'تطبيق التفضيلات');
  String get meetupUnavailableCategory =>
      _t('Unavailable category', 'نوع مكان غير متاح');
  String meetupSelectedCategories(int count) =>
      _t('Selected: $count', 'الأنواع المحددة: ${digits('$count')}');
  String get meetupExpired =>
      _t('This meetup session expired.', 'جلسة المقابلة انتهت.');
  String get meetupCancelled =>
      _t('This meetup session was cancelled.', 'جلسة المقابلة اتلغت.');
  String get meetupStartNew => _t('Open a new session', 'افتح جلسة جديدة');
  String get meetupCancel => _t('Cancel meetup session', 'إلغاء جلسة المقابلة');
  String get meetupCancelConfirmation => _t(
    'Close this planning session for everyone in the group?',
    'تقفل جلسة التخطيط دي لكل أعضاء المجموعة؟',
  );

  String get locationPrivacyTitle => _t('Location Privacy', 'خصوصية الموقع');
  String get locationPrivacyControlTitle =>
      _t('Control Your Location Visibility', 'تحكّم في ظهور موقعك');
  String get locationPrivacyControlHint => _t(
    'Choose how your starting location is shared by default and customize it for each group.',
    'حدّد طريقة مشاركة نقطة بدايتك افتراضيًا وخصّصها لكل مجموعة.',
  );
  String get locationPrivacyDefaultTitle =>
      _t('Default Privacy', 'الخصوصية الافتراضية');
  String get locationPrivacyDefaultHint => _t(
    'Applies to groups without custom privacy settings.',
    'بتتطبّق على المجموعات اللي ما فيهاش إعداد خصوصية مخصّص.',
  );
  String get locationPrivacyExact => _t('Exact Location', 'الموقع الدقيق');
  String get locationPrivacyApproximate =>
      _t('Approximate Area', 'المنطقة التقريبية');
  String get locationPrivacyHidden => _t('Hidden', 'مخفي');
  String get locationPrivacyExactHint => _t(
    'Authorized participants can see your precise starting point during Smart Meetup.',
    'المشاركون المصرّح لهم يقدروا يشوفوا نقطة بدايتك الدقيقة أثناء Smart Meetup.',
  );
  String get locationPrivacyApproximateHint => _t(
    'Authorized participants can see your general area only.',
    'المشاركون المصرّح لهم يقدروا يشوفوا منطقتك بشكل عام فقط.',
  );
  String get locationPrivacyHiddenHint => _t(
    'Other participants can’t see your starting location.',
    'المشاركون التانيون ما يقدروش يشوفوا نقطة بدايتك.',
  );
  String get locationPrivateRoutingTitle => _t(
    'Use My Location Privately for Smart Meetup',
    'استخدم موقعي بشكل خاص في Smart Meetup',
  );
  String get locationPrivateRoutingHint => _t(
    'Use your saved starting point to calculate recommendations. Visibility is controlled separately.',
    'استخدم نقطة بدايتك المحفوظة لحساب الاقتراحات. تقدر تتحكّم في ظهورها من إعداد الخصوصية.',
  );
  String get locationPrivacyGroupTitle =>
      _t('Group Privacy', 'خصوصية المجموعة');
  String get locationPrivacyGroupHint => _t(
    'Customize your location visibility for each group.',
    'خصّص ظهور موقعك لكل مجموعة.',
  );
  String locationPrivacyForGroup(String group) =>
      _t('Location Privacy for $group', 'خصوصية الموقع في $group');
  String get locationPrivacyUseDefault =>
      _t('Use Default Privacy', 'استخدم الخصوصية الافتراضية');
  String locationPrivacyInherits(String privacy) =>
      _t('$privacy · Using Default', '$privacy · افتراضي');
  String locationPrivacyCustom(String privacy) =>
      _t('$privacy · Custom', '$privacy · مخصّص');
  String locationPrivacyCurrentDefault(String privacy) =>
      _t('Currently $privacy', 'حاليًا $privacy');
  String get locationPrivacyApply => _t('Apply', 'تطبيق');
  String get locationPrivacyMyGroupTitle =>
      _t('My Location Privacy', 'خصوصية موقعي');
  String get locationPrivacyGroupScope => _t(
    'This setting only affects your location visibility in this group.',
    'الإعداد ده بيأثر على ظهور موقعك أنت في المجموعة دي بس.',
  );
  String get locationPrivacyYourSettings => _t('Your Settings', 'إعداداتك');
  String get groupManagementTitle => _t('Group Settings', 'إعدادات المجموعة');
  String get locationPrivacyGroupNotifications =>
      _t('Group Notifications', 'إشعارات المجموعات');
  String get locationPrivacyGroupNotificationsScope => _t(
    'Manage group notifications for your account.',
    'تحكّم في إشعارات المجموعات لحسابك.',
  );
  String get locationPrivacyPending => _t(
    'Privacy change pending. Other devices may still use the last synced setting.',
    'تغيير الخصوصية في انتظار المزامنة. الأجهزة التانية ممكن تفضل تستخدم آخر إعداد متزامن.',
  );
  String get locationPrivacySavedCopy =>
      _t('Showing last synced settings', 'عرض آخر إعدادات متزامنة');
  String get locationPrivacyLoad =>
      _t('Tap to load your privacy setting', 'اضغط لتحميل إعداد الخصوصية');
  String get locationPrivacyHint => _t(
    'Manage what your groups see and how Smart Meetup uses your starting point.',
    'تحكّم في اللي مجموعاتك بتشوفه وإزاي Smart Meetup بيستخدم نقطة بدايتك.',
  );
  String get hideMyLocation => _t('Hide My Location', 'إخفاء موقعي');
  String get locationVisibilityHint => _t(
    'By default, current group members can see your district when we can verify it. You can hide it here.',
    'في الوضع الافتراضي، أعضاء مجموعاتك الحاليين يقدروا يشوفوا منطقتك لو قدرنا نتحقق منها. تقدر تخفيها من هنا.',
  );
  String get allowAutomaticMeetupLocation => _t(
    'Allow Automatic Smart Meetup Location Usage',
    'السماح لـ Smart Meetup باستخدام موقعي تلقائيًا',
  );
  String get automaticMeetupLocationHint => _t(
    'Smart Meetup can use your exact saved starting point in authorized calculations. Your group members only receive the area you choose to show.',
    'Smart Meetup يقدر يستخدم نقطة بدايتك المحفوظة بدقة في الحسابات المصرّح بيها. أعضاء مجموعاتك بيشوفوا بس المنطقة اللي اخترت تعرضها.',
  );
  String get hiddenLocationConsentHint => _t(
    'You can hide your district and still allow automatic calculations.',
    'تقدر تخفي منطقتك وتسمح بالحسابات التلقائية في نفس الوقت.',
  );
  String get locationConsentTitle => _t(
    'Allow Smart Meetup to use your starting point?',
    'تسمح لـ Smart Meetup باستخدام نقطة بدايتك؟',
  );
  String get locationRoutingDisclosure => _t(
    'If a routing provider is added, we’ll ask for your permission before sending your precise starting point to that provider to estimate routes.',
    'لو أضفنا مزوّد لحساب المسارات، هنطلب إذنك قبل ما نبعت له نقطة بدايتك الدقيقة عشان يحسب المسارات.',
  );
  String get locationConsentControlsHint => _t(
    'You can withdraw permission at any time or turn it off for specific groups.',
    'تقدر تسحب الإذن في أي وقت أو توقف استخدام موقعك لمجموعات معيّنة.',
  );
  String get locationSetupConsentRequired => _t(
    'Location setup required. Allow automatic usage to include your starting point in Smart Meetup.',
    'إعداد الموقع مطلوب. فعّل الاستخدام التلقائي عشان Smart Meetup يقدر يستخدم نقطة بدايتك.',
  );
  String get locationSetupStartingPointRequired => _t(
    'Location setup required. Choose a default starting point in My Locations.',
    'إعداد الموقع مطلوب. اختار نقطة بداية افتراضية من أماكني.',
  );
  String get locationSetupUnavailable => _t(
    'Location setup is temporarily unavailable.',
    'إعداد الموقع مش متاح مؤقتًا.',
  );
  String get locationConsentUpdateRequired => _t(
    'Update the app to read and accept the current Smart Meetup location policy.',
    'حدّث التطبيق عشان تقرأ وتوافق على سياسة الموقع الحالية لـ Smart Meetup.',
  );
  String get locationExcludedGroups =>
      _t('Excluded Groups', 'المجموعات المستبعدة');
  String get locationExcludedGroupsHint => _t(
    'Choose groups where Smart Meetup can’t use your saved starting point automatically.',
    'اختار المجموعات اللي Smart Meetup ما يقدرش يستخدم فيها نقطة بدايتك المحفوظة تلقائيًا.',
  );
  String get locationExcludedGroupsEmpty => _t(
    'Your groups will appear here after you join or create them.',
    'مجموعاتك هتظهر هنا بعد ما تنضم لمجموعة أو تنشئ واحدة.',
  );

  String get meetupHowToGetThere => _t('How to get there', 'إزاي توصل للمكان');
  String get meetupTransportationBest => _t('Best', 'الأفضل');
  String get meetupTransportationLoading =>
      _t('Checking transportation options…', 'بنشوف خيارات المواصلات…');
  String get meetupTransportationUnavailable =>
      _t('Estimates are currently unavailable.', 'التقديرات مش متاحة دلوقتي.');
  String get meetupTransportationEmpty => _t(
    'No transportation estimates are available for this place.',
    'مفيش تقديرات مواصلات للمكان ده.',
  );
  String get meetupTransportationError => _t(
    'Could not load your transportation options.',
    'مقدرناش نحمّل خيارات المواصلات.',
  );
  String get meetupTransportationNoRoute =>
      _t('No route found', 'مفيش مسار متاح');
  String get meetupTransportationUnsupported =>
      _t('Routing data unavailable', 'بيانات المسار مش متاحة');
  String get meetupTransportationLocation =>
      _t('Set your starting location', 'حدد نقطة بدايتك');
  String get meetupTransportationConsent =>
      _t('Allow use of your starting location', 'اسمح باستخدام نقطة بدايتك');
  String get transportationPublic =>
      _t('Public transportation', 'المواصلات العامة');

  String get transportationTitle => _t('Transportation', 'المواصلات');
  String get transportationCar => _t('Car', 'عربية');
  String get transportationMotorcycle => _t('Motorcycle', 'موتوسيكل');
  String get transportationMetro => _t('Metro', 'مترو');
  String get transportationWalking => _t('Walking', 'مشي');
  String get transportationBicycle => _t('Bicycle', 'عجلة');
  String get transportationMotorScooter => _t('Motor scooter', 'سكوتر');
  String get transportationTaxi => _t('Taxi', 'تاكسي');
  String get transportationNoPreference => _t('No preference', 'بدون تفضيل');
  String get transportationRoutingNotConfigured => _t(
    'Route calculations aren’t available yet. You can still save your preference.',
    'حساب المسارات لسه مش متاح. تقدر تحفظ وسيلة المواصلات المفضلة.',
  );
  String get transportationRoutingUnavailable => _t(
    'Route calculations are unavailable for this selection.',
    'حساب المسارات مش متاح للاختيار ده.',
  );

  String get myLocations => _t('My Locations', 'أماكني');
  String get myLocationsHint => _t(
    'Personal locations and your starting point',
    'أماكنك الشخصية ونقطة البداية',
  );
  String get savedLocationHome => _t('Home', 'البيت');
  String get savedLocationWork => _t('Work', 'الشغل');
  String get savedLocationUniversity => _t('University', 'الجامعة');
  String get savedLocationGym => _t('Gym', 'الجيم');
  String get savedLocationParents => _t("Parents’ House", 'بيت الأهل');
  String get savedLocationCustom => _t('Custom', 'مكان مخصص');
  String get savedLocationAdd => _t('Add Location', 'أضف مكان');
  String get savedLocationEdit => _t('Edit location', 'عدّل المكان');
  String get savedLocationDelete => _t('Delete location', 'احذف المكان');
  String get savedLocationDeletePrompt =>
      _t('Delete this location from your account?', 'تحذف المكان ده من حسابك؟');
  String get savedLocationSave => _t('Save Location', 'احفظ المكان');
  String get savedLocationApply => _t('Apply', 'تطبيق');
  String get savedLocationAutomaticallyUsed => _t(
    'Automatically used in Smart Meetup.',
    'بتُستخدم تلقائيًا في المقابلة الذكية.',
  );
  String get savedLocationDefaultChooseHint => _t(
    'Choose the starting location Smart Meetup will use automatically.',
    'اختار نقطة البداية اللي المقابلة الذكية هتستخدمها تلقائيًا.',
  );
  String get savedLocationDefaultUpdated => _t(
    'Default starting location updated',
    'تم تحديث نقطة البداية الافتراضية',
  );
  String get savedLocationEmptyHint => _t(
    'Add a starting location to make Smart Meetup easier.',
    'أضف نقطة بداية علشان تسهّل المقابلة الذكية.',
  );
  String get savedLocationSetUpFirst =>
      _t('Set Up Your First Location', 'حدّد أول مكان ليك');
  String get setupAccountDefault => _t(
    'This will be your default location in Yalla 5roga.',
    'هيكون ده موقعك الافتراضي في يلا خروجة.',
  );
  String get setupFamilyHome => _t('Family Home', 'بيت الأهل');
  String get setupCustom => _t('Custom Location', 'مكان مخصص');
  String get setupMoveMap =>
      _t('Move the map or tap to select', 'حرّك الخريطة أو اضغط لتحديد الموقع');
  String get setupAddressFailed =>
      _t('Address lookup failed', 'تعذّر تحديد العنوان');
  String get setupApproximateGps =>
      _t('Low GPS accuracy. Check the pin.', 'دقة الموقع منخفضة. راجع الدبوس.');
  String get setupGpsTimeout => _t(
    'GPS timed out. Try again or use the map.',
    'انتهت مهلة تحديد الموقع. جرّب تاني أو استخدم الخريطة.',
  );
  String get setupZoomIn => _t('Zoom in', 'تكبير');
  String get atlasSelect => _t('Select as destination', 'اختيار كوجهة');
  String get atlasPoint => _t('Select this point', 'اختيار هذا الموقع');
  String get atlasSite => _t('Landmark', 'معلم');
  String atlasDescription(String art) => switch (art) {
    'tower' => _t(
      'A lattice tower overlooking the Nile from Gezira.',
      'برج بتصميم شبكي يطل على النيل من الجزيرة.',
    ),
    'gem' => _t(
      'A modern museum beside the Giza Plateau.',
      'متحف حديث بجوار هضبة الجيزة.',
    ),
    'tahrir' => _t(
      'The historic pink museum on Tahrir Square.',
      'المتحف التاريخي بواجهته الوردية في ميدان التحرير.',
    ),
    'library' => _t(
      'A sloping circular library facing the Mediterranean.',
      'مكتبة دائرية مائلة تطل على البحر المتوسط.',
    ),
    'sphinx' => _t(
      'A limestone guardian on the Giza Plateau.',
      'تمثال من الحجر الجيري يحرس هضبة الجيزة.',
    ),
    'step' => _t(
      'Djoser’s stepped monument at Saqqara.',
      'هرم الملك زوسر المدرج بسقارة.',
    ),
    'red' ||
    'bent' ||
    'giza' ||
    'meidum' => _t('An ancient royal pyramid.', 'هرم ملكي من مصر القديمة.'),
    'park' => _t(
      'A green space for a walk outdoors.',
      'مساحة خضراء للتنزه في الهواء الطلق.',
    ),
    'mursi' || 'ali' || 'azhar' => _t(
      'A historic mosque known for its minarets.',
      'مسجد تاريخي يتميز بمآذنه.',
    ),
    'baron' || 'abdeen' || 'montaza' => _t(
      'A palace with a distinctive historic façade.',
      'قصر ذو واجهة تاريخية مميزة.',
    ),
    'citadel' || 'shali' || 'fort' || 'qaitbay' => _t(
      'A historic defensive stronghold.',
      'حصن تاريخي بُني لأغراض دفاعية.',
    ),
    'museum' || 'canal' || 'nmec' => _t(
      'A museum preserving Egypt’s cultural heritage.',
      'متحف يحفظ جانبًا من تراث مصر الثقافي.',
    ),
    'sinai' => _t(
      'A mountain summit near Saint Catherine.',
      'قمة جبلية بالقرب من سانت كاترين.',
    ),
    'dam' => _t(
      'A dam across the Nile at Lake Nasser.',
      'سد على النيل عند بحيرة ناصر.',
    ),
    'whales' => _t(
      'A desert valley known for prehistoric whale fossils.',
      'وادٍ صحراوي يشتهر بحفريات الحيتان القديمة.',
    ),
    'bazaar' => _t(
      'A historic market in the heart of Cairo.',
      'سوق تاريخي في قلب القاهرة.',
    ),
    'opera' || 'theatre' => _t(
      'A venue for the performing arts.',
      'مركز للعروض والفنون المسرحية.',
    ),
    'catherine' => _t(
      'A monastery at the foot of Mount Sinai.',
      'دير عند سفح جبل موسى.',
    ),
    _ => _t(
      'An archaeological site from ancient Egypt.',
      'موقع أثري من مصر القديمة.',
    ),
  };
  String get setupZoomOut => _t('Zoom out', 'تصغير');
  String get setupClear => _t('Clear selection', 'مسح التحديد');
  String get savedLocationFirstDefault => _t(
    'Your first saved location automatically becomes your default.',
    'أول مكان بتحفظه بيبقى نقطة البداية الافتراضية تلقائيًا.',
  );
  String get savedLocationNameHint =>
      _t('e.g., Home, Office, University', 'مثال: البيت، المكتب، الجامعة');
  String get savedLocationAdvanced =>
      _t('Location preferences', 'تفضيلات المكان');
  String get savedLocationNameRequired =>
      _t('Enter a place name.', 'اكتب اسم المكان.');
  String get savedLocationSelectionHint => _t(
    'Tap the map or drag the pin to select a point.',
    'اضغط على الخريطة أو حرّك الدبوس لاختيار نقطة.',
  );
  String get savedLocationNoSelection =>
      _t('Choose a point on the map', 'اختار نقطة على الخريطة');
  String get savedLocationUseGps =>
      _t('Use My Current Location', 'استخدم موقعي الحالي');
  String get savedLocationLocationSelected =>
      _t('Location selected', 'تم تحديد الموقع');
  String get savedLocationAddressUnavailable =>
      _t('Address unavailable', 'العنوان مش متاح');
  String get savedLocationPermissionSettings => _t(
    'Allow location access in device settings to use GPS.',
    'اسمح بالوصول للموقع من إعدادات الجهاز علشان تستخدم GPS.',
  );
  String get savedLocationDeleteWithReplacement => _t(
    'Delete this location? The oldest remaining saved location will become your default.',
    'تحذف المكان ده؟ أقدم مكان محفوظ من الأماكن الباقية هيبقى نقطة البداية الافتراضية.',
  );
  String get savedLocationDeleteLast => _t(
    'Delete this location? You will need to add a new saved location before continuing.',
    'تحذف المكان ده؟ هتحتاج تضيف مكان محفوظ جديد قبل ما تكمل.',
  );
  String get savedLocationDiscardPrompt => _t(
    'Leave without saving your changes to this location?',
    'تخرج من غير ما تحفظ التغييرات على المكان ده؟',
  );
  String get savedLocationQuickTypes => _t('Quick types', 'أنواع سريعة');
  String get savedLocationList => _t('Saved locations', 'الأماكن المحفوظة');
  String get savedLocationChoose => _t('Choose a location', 'اختار مكان');
  String get savedLocationSearch => _t(
    'Search for a place, address, or area',
    'ابحث عن مكان أو عنوان أو منطقة',
  );
  String get savedLocationMapHint =>
      _t('Move the map to position the pin', 'حرّك الخريطة لتحديد مكان الدبوس');
  String get savedLocationMapAction => _t('Select on map', 'حدد على الخريطة');
  String get savedLocationCustomName => _t('Custom name', 'اسم مخصص');
  String get savedLocationCustomHint =>
      _t('e.g. Grandma’s house or Clinic', 'مثال: بيت جدتي أو العيادة');
  String get savedLocationDefaultSwitch => _t(
    'Set as default starting location',
    'عيّن المكان كنقطة البداية الافتراضية',
  );
  String get savedLocationResolvingAddress =>
      _t('Finding the address…', 'جاري تحديد العنوان…');
  String get savedLocationSearchUnavailable => _t(
    'Search is unavailable. Try the map or GPS.',
    'البحث غير متاح. جرّب الخريطة أو GPS.',
  );
  String get savedLocationPending =>
      _t('Waiting to sync', 'في انتظار المزامنة');
  String get savedLocationDiscardPending =>
      _t('Discard unsynced change', 'تراجع عن التغيير غير المتزامن');
  String get savedLocationName => _t('Location name', 'اسم المكان');
  String get savedLocationType => _t('Location type', 'نوع المكان');
  String get savedLocationArea =>
      _t('Approximate area (optional)', 'المنطقة التقريبية (اختياري)');
  String get savedLocationAddress =>
      _t('Private address (optional)', 'العنوان الخاص (اختياري)');
  String get savedLocationPrivacyTitle =>
      _t('Location privacy', 'خصوصية المكان');
  String get savedLocationPrivacyPrivate => _t('Private', 'خاص');
  String get savedLocationPrivacyApproximate =>
      _t('Approximate area', 'المنطقة التقريبية');
  String get savedLocationPrivacyExact =>
      _t('Authorized groups', 'مجموعات مصرّح لها');
  String get savedLocationPrivacyPrivateHint => _t(
    'Used only for calculations. Your area is never shared.',
    'يُستخدم للحسابات فقط. منطقتك لا تظهر أبداً.',
  );
  String get savedLocationPrivacyApproximateHint => _t(
    'Groups see the area only, never your address.',
    'المجموعات ترى المنطقة فقط، وليس عنوانك.',
  );
  String get savedLocationPrivacyExactHint => _t(
    'Selected groups can see this location as exact.',
    'المجموعات المختارة ترى هذا المكان بدقة.',
  );
  String get savedLocationPrivacyGroups =>
      _t('Groups allowed to see it exactly', 'المجموعات المسموح لها بالدقة');
  String get savedLocationPrivacyNoGroups => _t(
    'Join a group to grant exact location access.',
    'انضم لمجموعة لمنح حق الوصول الدقيق.',
  );
  String get savedLocationTransportFallback => _t(
    'Car is used when no transportation is selected.',
    'يُستخدم Car تلقائياً عند عدم اختيار وسيلة.',
  );
  String get savedLocationsEmpty =>
      _t('No saved locations yet.', 'لسه ما أضفتش أي أماكن.');
  String get defaultStartingLocation =>
      _t('Default starting location', 'نقطة البداية الافتراضية');
  String get startingLocationSetupRequired => _t(
    'Setup required. Choose a starting location.',
    'مطلوب الإعداد. اختار نقطة البداية.',
  );
  String get startingLocationChange =>
      _t('Change default starting location', 'غيّر نقطة البداية الافتراضية');
  String get startingLocationChoose =>
      _t('Choose default starting location', 'اختار نقطة البداية الافتراضية');
  String get startingLocationClear =>
      _t('Clear default', 'امسح الاختيار الافتراضي');
  String get startingEdit => _t('Edit starting point', 'تعديل نقطة البداية');
  String get startingReset => _t('Reset to default', 'الرجوع للافتراضي');
  String get startingTemporary => _t('Temporary', 'مؤقت');
  String get startingContextConsentRequired => _t(
    'Approve your default starting point or choose another point for this plan.',
    'اسمح باستخدام نقطة بدايتك الافتراضية أو اختار نقطة تانية للخطة دي.',
  );
  String get startingContextExcluded => _t(
    'You excluded this group in Location Privacy.',
    'إنت استثنيت الجروب ده في خصوصية الموقع.',
  );
  String get startingPrivateRoutingConsent => _t(
    'Allow Yalla 5roga’s private routing engine to use this exact starting point to estimate journeys for this plan.',
    'اسمح لمحرّك المسارات الخاص بيلا خروجة يستخدم نقطة البداية الدقيقة لحساب تقديرات الرحلات للخطة دي.',
  );
  String get routePreviewRoutingConsentRequired => _t(
    'Edit your starting location to allow route estimates for this plan.',
    'عدّل نقطة بدايتك عشان تسمح بحساب المسارات للخطة دي.',
  );
  String get startingContextConsent => _t(
    'Allow this exact point to be used to calculate travel for this meetup or outing only.',
    'اسمح باستخدام النقطة دي بدقة لحساب المشوار للمقابلة أو الخروجة دي بس.',
  );
  String get startingDefaultContextConsent => _t(
    'Allow my default starting point to be used for this plan only.',
    'اسمح باستخدام نقطة بدايتي الافتراضية للخطة دي بس.',
  );
  String get startingSaveInMyLocations =>
      _t('Also save to My Locations', 'احفظ كمان في أماكني');
  String get startingDefaultIndicator => _t('Default', 'افتراضي');
  String get startingNotDefault => _t('Not default', 'مش افتراضي');
  String get startingSetDefault =>
      _t('Set as default', 'خليه نقطة البداية الافتراضية');
  String get startingUseLocation =>
      _t('Use as starting location', 'استخدمه كنقطة بداية');
  String get startingLocationInUse =>
      _t('Current starting location', 'نقطة البداية الحالية');
  String get startingLocationUsed =>
      _t('Starting location selected', 'تم اختيار نقطة البداية');
  String get startingSavedPlace => _t('Saved place', 'مكان محفوظ');
  String get startingRemoveSavedPlacePrompt => _t(
    'Remove this bookmark and clear your default starting location?',
    'تلغي حفظ المكان ده وتمسح نقطة البداية الافتراضية؟',
  );
  String get startingSavedPlaces => _t('Saved Places', 'الأماكن المحفوظة');
  String get startingCurrentGps => _t('Current GPS location', 'موقعي الحالي');
  String get startingPickOnMap => _t('Pick on map', 'اختار على الخريطة');
  String get startingChangeSource =>
      _t('Change location source', 'غيّر مصدر المكان');
  String get startingBookmarksEmpty =>
      _t('You haven’t bookmarked any places yet.', 'لسه ما حفظتش أي أماكن.');
  String get startingCoordinatesUnavailable =>
      _t('Map location unavailable', 'الموقع على الخريطة غير متاح');
  String get startingPointRequired =>
      _t('Choose a point to continue.', 'اختار نقطة علشان تكمّل.');
  String get startingPointSelected => _t('Point selected', 'تم اختيار النقطة');
  String get startingTapMap =>
      _t('Tap the map to place a pin.', 'اضغط على الخريطة علشان تثبّت نقطة.');
  String get startingSaveAsDefault =>
      _t('Save as default', 'احفظ كنقطة بداية افتراضية');
  String get startingSavedButDefaultFailed => _t(
    'Location saved. Try again to set it as your default.',
    'المكان اتحفظ. حاول تاني علشان تخليه نقطة البداية الافتراضية.',
  );

  String get groupHistoryTitle => _t('History', 'السجل');
  String get attendancePrompt => _t('Let your group know.', 'بلّغ مجموعتك.');
  String get enterOutingNameFirst => _t(
    'Please enter an outing name first.',
    'من فضلك اكتب اسم الخروجة الأول.',
  );
  String get creationSubmit => _t('Create Outing', 'إنشاء الخروجة');
  String get creationTitle => _t('Create an Outing', 'إنشاء خروجة');
  String get creationReview => _t('Review & Create', 'راجع وأنشئ');
  String get creationReviewHint => _t(
    'Check the details and create your outing',
    'راجع التفاصيل وأنشئ خروجتك',
  );
  String get creationChooseLocation => _t('Choose Location', 'اختار المكان');
  String get creationSearch => _t('Search places...', 'ابحث عن مكان...');
  String get creationNoResults => _t('No places found.', 'مفيش أماكن مطابقة.');
  String get creationPickFirst =>
      _t('Select a place to continue', 'اختار مكان علشان تكمّل');
  String get creationClear => _t('Clear', 'مسح');
  String get creationNext => _t('Next', 'التالي');
  String get creationDateTime => _t('Date & Time', 'التاريخ والوقت');
  String get creationNameHint => _t('Give your outing a name', 'سمّي خروجتك');
  String get creationVotingLocations => _t('Voting locations', 'أماكن التصويت');
  String get creationGroup => _t('Group', 'المجموعة');
  String get creationPlaceDetails => _t('Place details', 'تفاصيل المكان');
  String get creationGroupVote => _t('Group voting', 'تصويت المجموعة');
  String get creationVotePrompt => _t(
    'Let everyone choose their favorite place.',
    'خلّي كل واحد يختار مكانه المفضل.',
  );
  String get creationVoteHint => _t(
    'These places will be included in a group vote.',
    'المجموعة هتصوّت على الأماكن دي.',
  );
  String get creationFixedHint => _t(
    'Choose one place to set the outing location.',
    'اختار مكان واحد للخروجة.',
  );
  String get creationVoteDeadlineHint => _t(
    'Choose multiple places to let your group vote. Set a voting deadline before the outing starts.',
    'اختار أكتر من مكان علشان مجموعتك تصوّت. حدّد ميعاد انتهاء التصويت قبل بداية الخروجة.',
  );
  String get creationVoteWinner => _t(
    'The place with the most votes will be selected when voting ends.',
    'لما التصويت يخلص، المكان اللي عليه أكتر أصوات هو اللي هيتحدد.',
  );
  String get creationVoteTie => _t(
    'If there’s a tie, the outing creator can start a re-vote or roll the dice.',
    'لو التصويت انتهى بتعادل، منشئ الخروجة يقدر يبدأ تصويت جديد أو يرمي النرد.',
  );
  String get creationEventOnePlace => _t(
    'Special events use one location.',
    'المناسبات الخاصة ليها مكان واحد.',
  );
  String get creationInfo =>
      _t('How location selection works', 'طريقة اختيار المكان');
  String get creationSignInAgain => _t(
    'Reopen this form from your current account.',
    'افتح النموذج من حسابك الحالي.',
  );
  String get creationFutureStart => _t(
    'Choose a start time in the future.',
    'اختار ميعاد بداية في المستقبل.',
  );
  String creationFixedStartLeadTime(int hours) => hours == 1
      ? _t(
          'Choose a start time more than one hour from now.',
          'اختار ميعاد بداية بعد أكتر من ساعة من دلوقتي.',
        )
      : _t(
          'Choose a start time more than ${n(hours)} hours from now.',
          'اختار ميعاد بداية بعد أكتر من ${n(hours)} ساعات من دلوقتي.',
        );
  String get creationDiscardTitle => _t('Discard changes?', 'تلغي التغييرات؟');
  String get creationDiscardMessage => _t(
    'Your unsaved changes will be lost.',
    'التغييرات اللي ما اتحفظتش هتضيع.',
  );
  String get creationDiscard => _t('Discard changes', 'إلغاء التغييرات');
  String creationSelectedCount(int count) => switch (count) {
    1 => _t('1 location selected', 'تم اختيار مكان واحد'),
    2 => _t('2 locations selected', 'تم اختيار مكانين'),
    _ => _t('${n(count)} locations selected', 'تم اختيار ${n(count)} أماكن'),
  };

  String get wizardLocation => _t('Location', 'المكان');
  String get wizardReview => _t('Review', 'المراجعة');
  String get wizardDetailsShort => _t('Details', 'التفاصيل');

  String get recentlyCreatedGroups => _t('Recently created', 'اتعملت قريب');

  String get outingParticipants => _t('Participants', 'المشاركون');
  String get viewOnMap => _t('View on map', 'عرض على الخريطة');
  String get checkIn => _t('Check in', 'تأكيد الوصول');
  String get homePlanTitle => _t('Plan your next outing', 'خطط لخروجتك الجاية');
  String get homePlanAccent => _t('outing', 'لخروجتك');
  String get homePlanBody => _t(
    'Discover places, create outings, and enjoy with your group.',
    'اكتشف أماكن جديدة وخطط لخروجات مع مجموعتك.',
  );
  String get outingsHeaderBody =>
      _t('Plan, vote, and go out together', 'خططوا وصوّتوا واخرجوا مع بعض');
  String get wizardMapHint => _t(
    'Pick one or more places from the map',
    'اختار مكان أو أكتر من الخريطة',
  );
  String get continueToDetails => _t('Continue to details', 'متابعة للتفاصيل');
  String get wizardDetails => _t('Outing details', 'تفاصيل الخروجة');
  String groupListSummary(int count) => _groupStatistic(
    count,
    'active group',
    'active groups',
    'مجموعة نشطة واحدة',
    'مجموعتان نشطتان',
    'مجموعات نشطة',
    'مجموعة نشطة',
  );

  String get placeOverview => _t('Overview', 'نظرة عامة');
  String placePhotoCredit(String attribution) =>
      _t('Photo by $attribution', 'تصوير $attribution');
  String get placePhotoSource => _t('Original photo', 'الصورة الأصلية');
  String get placeBranches => _t('Branches', 'الفروع');
  String get placeReviews => _t('Reviews', 'التقييمات');
  String get placeWebsite => _t('Website', 'الموقع الإلكتروني');
  String get placeShareCopied =>
      _t('Place details copied', 'تم نسخ تفاصيل المكان');
  String get placeChooseNavigationApp =>
      _t('Choose a navigation app', 'اختر تطبيق الملاحة');
  String get placeDeviceMaps => _t('Device maps', 'خرائط الجهاز');
  String get placeGoogleMaps => _t('Google Maps', 'خرائط Google');
  String get placeAppleMaps => _t('Apple Maps', 'خرائط Apple');
  String get placeWaze => _t('Waze', 'Waze');
  String get placeBrowser => _t('Browser', 'المتصفح');
  String get placeVerifiedBrand => _t('Verified brand', 'علامة تجارية موثقة');
  String placeBranchCount(int count) =>
      _t('${n(count)} branches', '${n(count)} فروع');
  String get placeViewAllBranchesOnMap =>
      _t('View all branches on map', 'عرض كل الفروع على الخريطة');
  String get placeReadMore => _t('Read more', 'اقرأ المزيد');
  String get placeReadLess => _t('Read less', 'اقرأ أقل');
  String get placeMostRecent => _t('Most recent', 'الأحدث');
  String get placeHighestRated => _t('Highest rated', 'الأعلى تقييماً');
  String get placeLowestRated => _t('Lowest rated', 'الأقل تقييماً');
  String get placeWithPhotos => _t('With photos', 'بالصور');
  String get placeReviewsOffline =>
      _t('Reviews are unavailable offline.', 'التقييمات غير متاحة دون اتصال.');
  String get placeNoReviews =>
      _t('No written reviews yet.', 'لا توجد تقييمات مكتوبة بعد.');
  String get placeBeFirstToReview => _t(
    'No written reviews yet. Share your experience with this branch.',
    'لا توجد مراجعات مكتوبة بعد. شارك تجربتك مع هذا الفرع.',
  );
  String get placeAddPhotos => _t('Add photos (up to 4)', 'أضف صورًا (حتى ٤)');
  String get placeRemovePhoto => _t('Remove photo', 'إزالة الصورة');
  String get placeNotRatedYet => _t('Not rated yet', 'لم يتم تقييمه بعد');
  String get discoverTopRated => _t('Top Rated', 'الأعلى تقييماً');
  String minimumPlaceRating(String rating) =>
      _t('$rating+ stars', '$rating نجوم فأكثر');
  String get placeRatingRankingUnavailable => _t(
    'Top Rated needs community ratings.',
    'الترتيب حسب التقييم يحتاج إلى تقييمات المجتمع.',
  );
  String get discoverNoMinimumRatingResults => _t(
    'No places match this rating filter.',
    'لا توجد أماكن تطابق فلتر التقييم.',
  );
  String get placeYourRating => _t('Your rating', 'تقييمك');
  String get placeRateThis => _t('Rate This Place', 'قيّم هذا المكان');
  String get placeEditRating => _t('Edit rating', 'تعديل التقييم');
  String get placeDeleteRating => _t('Delete rating', 'حذف التقييم');
  String get placeSaveRating => _t('Save rating', 'حفظ التقييم');
  String get placeSavingRating => _t('Saving…', 'جارٍ الحفظ…');
  String get placeReviewOptional =>
      _t('Written review (optional)', 'مراجعة مكتوبة (اختياري)');
  String get placeWrittenReviews => _t('Written reviews', 'المراجعات المكتوبة');
  String get placeNoWrittenReviews =>
      _t('No written reviews to show.', 'لا توجد مراجعات مكتوبة للعرض.');
  String get placeLoadingReviews =>
      _t('Loading reviews…', 'جارٍ تحميل المراجعات…');
  String get placeMoreReviews =>
      _t('Load more reviews', 'تحميل المزيد من المراجعات');
  String get placeRatingsClosed =>
      _t('Ratings are closed for this branch.', 'التقييمات مغلقة لهذا الفرع.');
  String get placeHiddenRating => _t(
    'This rating is hidden by moderation.',
    'أخفى فريق الإشراف هذا التقييم.',
  );
  String get placeDeleteRatingPrompt => _t(
    'Remove your stars and any written review from this branch?',
    'هل تريد إزالة تقييمك وأي مراجعة مكتوبة لهذا الفرع؟',
  );
  String get placeReportReview => _t('Report review', 'الإبلاغ عن المراجعة');
  String get placeReviewActions => _t('Review actions', 'خيارات المراجعة');
  String get placeReportReason => _t('Reason', 'السبب');
  String get placeSendingReport => _t('Sending…', 'جارٍ الإرسال…');
  String get placeReportSent => _t('Report sent.', 'تم إرسال البلاغ.');
  String get placeBlockAuthor => _t('Block reviewer', 'حظر صاحب المراجعة');
  String get placeBlockAuthorPrompt => _t(
    'Hide this person’s written reviews across all places?',
    'هل تريد إخفاء مراجعات هذا الشخص المكتوبة في جميع الأماكن؟',
  );
  String get placeBlockedAuthors =>
      _t('Blocked reviewers', 'أصحاب المراجعات المحظورون');
  String get placeNoBlockedAuthors =>
      _t('You have no blocked reviewers.', 'لا يوجد أصحاب مراجعات محظورون.');
  String get placeUnblockAuthor => _t('Unblock', 'إلغاء الحظر');
  String get placeMoreReviewAuthors =>
      _t('Load more reviewers', 'تحميل المزيد');
  String placeStars(int value) =>
      _t('${n(value)} out of 5 stars', '${n(value)} من ٥ نجوم');
  String placeRatingCount(int count) => count == 1
      ? _t('1 rating', 'تقييم واحد')
      : _t('${n(count)} ratings', '${n(count)} تقييم');
  String placeRatingSummary(String average, String count) =>
      _t('$average out of 5, $count ratings', '$average من ٥، $count تقييم');
  String placeRatingDistributionEntry(int stars, int count) => _t(
    '${n(stars)} stars, ${placeRatingCount(count)}',
    '${n(stars)} نجوم، ${placeRatingCount(count)}',
  );
  String placeReviewReason(String name) => switch (name) {
    'spam' => _t('Spam', 'محتوى مزعج'),
    'harassment' => _t('Harassment', 'مضايقة'),
    'inappropriate' => _t('Inappropriate content', 'محتوى غير لائق'),
    'offTopic' => _t('Off topic', 'خارج الموضوع'),
    _ => _t('Other', 'سبب آخر'),
  };
  String get placeReviewsUnavailable =>
      _t('Reviews are not available yet', 'التقييمات غير متاحة حالياً');
  String get directionsOrigin =>
      _t('Choose a starting point', 'اختار نقطة البداية');
  String get routePreviewChangeStart =>
      _t('Change starting location', 'تغيير نقطة البداية');
  String get routePreviewRefreshMeetup => _t(
    'Return to recommendations and refresh before opening a route again.',
    'ارجع إلى التوصيات وحدّثها قبل فتح المسار مجددًا.',
  );
  String routePreviewMeters(int value) =>
      _t('${n(value)} meters', '${n(value)} متر');
  String routePreviewMinutes(int value) =>
      _t('${n(value)} min', '${n(value)} دقيقة');
  String routePreviewAlternative(int value) =>
      _t('Alternative ${n(value)}', 'المسار البديل ${n(value)}');

  String get placeDirections => _t('Get directions', 'الاتجاهات');

  String get multipleBranches => _t('Multiple branches', 'فروع متعددة');
  String get chooseBranch => _t('Choose a branch', 'اختار الفرع');
  String viewOtherBranches(int count) => _t(
    'View other branches (${n(count)})',
    'شوف الفروع التانية (${n(count)})',
  );

  String get locationTieTitle =>
      _t('Location vote needs a decision', 'تصويت المكان محتاج قرار');
  String get locationTieExplanation => _t(
    'These places are tied for first. Only the outing creator can roll the dice or start another round.',
    'الأماكن دي متعادلة في المركز الأول. منشئ الخروجة بس يقدر يختار عشوائي أو يبدأ جولة جديدة.',
  );
  String get noLocationVotesExplanation => _t(
    'No location received votes. All proposed places remain eligible.',
    'مفيش أصوات لأي مكان. كل الأماكن المقترحة لسه متاحة.',
  );
  String get waitingForOutingCreator => _t(
    'Waiting for the outing creator to decide.',
    'في انتظار قرار منشئ الخروجة.',
  );
  String get rollTheDice => _t('Roll the Dice', 'اختيار عشوائي');
  String get randomLocationPrompt => _t(
    'Randomly select one of these places? This confirms the final location.',
    'نختار مكان عشوائي من الأماكن دي؟ الاختيار هيأكد المكان النهائي.',
  );
  String get revote => _t('Revote', 'إعادة التصويت');
  String get startRevote => _t('Start Revote', 'ابدأ إعادة التصويت');
  String get revoteExplanation => _t(
    'Start a fresh round with these tied places. Previous location votes stay in history. Attendance intentions stay unchanged.',
    'ابدأ جولة جديدة بالأماكن المتعادلة دي. الأصوات القديمة محفوظة في السجل، واختيارات الحضور مش هتتغير.',
  );
  String get revoteStarted =>
      _t('New voting round started.', 'بدأت جولة تصويت جديدة.');
  String get locationSelected => _t('Location Selected!', 'تم اختيار المكان!');
  String votingRound(int round) =>
      _t('Voting round ${n(round)}', 'جولة التصويت ${n(round)}');

  const L10n(this.locale);

  final Locale locale;
  String get mapFilters => _t('Map filters', 'فلاتر الخريطة');
  String get catalogGeography => _t('Filter by area', 'تصفية حسب المنطقة');
  String get catalogCountry => _t('Country', 'الدولة');
  String get catalogGovernorate => _t('Governorate', 'المحافظة');
  String get catalogArea => _t('Area', 'المنطقة');
  String get catalogApplyGeography => _t('Apply', 'تطبيق');
  String get mapBasemapUnavailable =>
      _t('Basemap unavailable', 'خريطة الخلفية غير متاحة');
  String get mapOfflineResources => _t(
    'Offline. Showing available map data.',
    'بدون إنترنت. نعرض بيانات الخريطة المتاحة.',
  );
  String get myPrivatePlaces => _t('My places', 'أماكني');
  String get deviceLocalPlace =>
      _t('Saved only on this device.', 'محفوظ على هذا الجهاز فقط.');
  String get findPlaceAddress => _t('Find address', 'البحث عن العنوان');
  String get localLocationDraft =>
      _t('Draft saved on this device.', 'تم حفظ المسودة على هذا الجهاز.');
  String get selectMapLocation => _t('Select location', 'اختيار الموقع');
  String get removePrivatePlace => _t('Delete place', 'حذف المكان');
  String get savePlace => _t('Save place', 'حفظ المكان');
  String get unsavePlace => _t('Unsave place', 'إلغاء حفظ المكان');
  String get savedPlacesFilter => _t('Places', 'الأماكن');
  String get noSavedPlaces =>
      _t('No saved places yet', 'لا توجد أماكن محفوظة بعد');
  String get savedPlaceFailed => _t(
    'Could not update saved places. Try again.',
    'تعذر تحديث الأماكن المحفوظة. حاول مرة أخرى.',
  );
  String get catalogClearFilters => _t('Clear All Filters', 'مسح كل الفلاتر');
  String get catalogRetryCategories =>
      _t('Retry categories', 'إعادة تحميل التصنيفات');
  String get catalogSearch => _t('Search places', 'ابحث عن مكان');
  String get catalogSearchLocations =>
      _t('Search locations', 'نتائج البحث عن مواقع');
  String get catalogNoCategories =>
      _t('No categories available', 'لا توجد تصنيفات متاحة');
  String get catalogDistance => _t('Distance', 'المسافة');
  String get catalogRetry =>
      _t('Could not load places. Retry', 'تعذر تحميل الأماكن. حاول تاني');
  String get catalogMore => _t('Load more', 'عرض المزيد');
  String get discoverOutsideMap => _t('Outside map area', 'خارج نطاق الخريطة');
  String catalogKm(num value) => '${n(value)} ${_t('km', 'كم')}';
  String catalogDistanceLabel(double kilometers) => kilometers < 1
      ? '${n((kilometers * 1000).round())} ${_t('m', 'م')}'
      : catalogKm(double.parse(kilometers.toStringAsFixed(1)));
  String catalogStatus(String status) => switch (status) {
    'temporarily_closed' => _t('Temporarily closed', 'مغلق مؤقتًا'),
    'permanently_closed' => _t('Permanently closed', 'مغلق نهائيًا'),
    'unverified' => _t('Availability unverified', 'التوفر غير مؤكد'),
    _ => '',
  };
  String catalogGroup(String group) => switch (group) {
    'food_drinks' => _t('Food & Drinks', 'أكل ومشروبات'),
    'entertainment' => _t('Entertainment', 'ترفيه'),
    'outdoor' => _t('Outdoor', 'أماكن خارجية'),
    'shopping' => _t('Shopping', 'تسوق'),
    'activities' => _t('Activities', 'أنشطة'),
    'culture' => _t('Culture', 'ثقافة'),
    'social' => _t('Social', 'اجتماعي'),
    _ => group,
  };
  String get openingDetails => _t('Opening details…', 'جاري فتح التفاصيل…');
  String get savedLocationSaveAndContinue =>
      _t('Save Location & Continue', 'احفظ الموقع وتابع');
  String get locationSetupCheckFailed => _t(
    'We could not check your location setup. Reconnect and try again.',
    'تعذر التحقق من إعداد موقعك. اتصل بالإنترنت وحاول مرة أخرى.',
  );
  String get onboardingSkip => _t('Skip', 'تخطي');
  String get onboardingNext => _t('Next', 'التالي');
  String get onboardingDiscover => _t('Discover. Explore.', 'اكتشف. استكشف.');
  String get onboardingDiscoverAccent => _t('Go out.', 'واخرج.');
  String get onboardingDiscoverBody => _t(
    'Find cafés, restaurants and things to do near you. Browse places offline once the catalog is ready.',
    'اكتشف الكافيهات والمطاعم والأنشطة القريبة منك. تصفّح الأماكن من غير إنترنت بعد تنزيل الدليل.',
  );
  String get onboardingGroups =>
      _t('Your friends. Your plans.', 'أصحابك. خططكم.');
  String get onboardingGroupsAccent => _t('Together.', 'سوا.');
  String get onboardingGroupsBody => _t(
    'Make a group, plan the next outing and vote together on where to go.',
    'اعمل مجموعة، ونظّموا الخروجة الجاية، وصوّتوا سوا على المكان.',
  );
  String get onboardingMeetup => _t('Different places.', 'أماكن مختلفة.');
  String get onboardingMeetupAccent => _t('One meetup.', 'لقاء واحد.');
  String get onboardingMeetupBody => _t(
    'Smart Meetup uses the starting locations your group shares to find convenient places for everyone.',
    'اللقاء الذكي بيستخدم نقاط البداية اللي مجموعتك بتشاركها عشان يلاقي أماكن مناسبة للجميع.',
  );
  String get onboardingCreateAccount => _t('Create Account', 'إنشاء حساب');
  String get onboardingSignIn => _t('Sign In', 'تسجيل الدخول');
  String get onboardingWeekendCrew => _t('Weekend crew', 'شِلّة الويك إند');
  String get onboardingCoffeeGarden => _t('Garden Café', 'جاردن كافيه');
  String get onboardingSaturdayOuting => _t('Saturday outing', 'خروجة السبت');
  String get onboardingVoteWinner => _t('Café wins', 'الكافيه كسب');
  String get onboardingMeetHere => _t('Meet here', 'نتقابل هنا');
  String get accountInformation => _t('Account information', 'معلومات الحساب');
  String get confirmPassword => _t('Confirm password', 'تأكيد كلمة المرور');
  String get optionalProfilePhoto =>
      _t('Profile photo (optional)', 'صورة الحساب (اختياري)');
  String get savedLoadFailed => _t(
    'Could not load your saved outings. Try again.',
    'تعذر تحميل الخروجات المحفوظة. حاول مرة أخرى.',
  );

  String get outingSchedule => _t('Date and time', 'التاريخ والوقت');
  String get editOuting => _t('Edit outing', 'تعديل الخروجة');
  String get cancelOuting => _t('Cancel outing', 'إلغاء الخروجة');
  String get cancelOutingPrompt => _t(
    'Cancel this outing? Participants will be notified.',
    'إلغاء الخروجة؟ سيتم إبلاغ المشاركين.',
  );
  String get deleteGroup => _t('Delete group', 'حذف المجموعة');
  String get deleteGroupPrompt => _t(
    'Permanently delete this group? Groups with outings cannot be deleted.',
    'حذف المجموعة نهائيًا؟ لا يمكن حذف مجموعة تحتوي على خروجات.',
  );
  String get votingDeadlineTitle =>
      _t('Voting Deadline', 'موعد انتهاء التصويت');
  String get votingDeadlineHoursMode => _t('Hours', 'ساعات');
  String get votingDeadlineDaysMode => _t('Days', 'أيام');
  String get votingDeadlineBeforeOuting => _t(
    'Voting must end before the outing starts. Choose a shorter duration or a later outing time.',
    'لازم التصويت ينتهي قبل بداية الخرجة. اختار مدة أقصر أو موعد متأخر للخرجة.',
  );
  String get votingDeadlineMustBeFuture => _t(
    'Choose a voting deadline in the future.',
    'اختار موعد انتهاء للتصويت في المستقبل.',
  );
  String get votingDeadlineDurationInvalid => _t(
    'Choose a duration between 1 hour and 7 days.',
    'اختار مدة من ساعة إلى ٧ أيام.',
  );
  String get votingDeadlineFromSubmission => _t(
    'The full duration starts when you submit.',
    'المدة كاملة بتبدأ وقت إرسال الطلب.',
  );
  String votingDurationHours(int hours) => _t(
    hours == 1 ? '1 hour' : '${n(hours)} hours',
    hours == 1
        ? 'ساعة واحدة'
        : hours == 2
        ? 'ساعتان'
        : hours <= 10
        ? '${n(hours)} ساعات'
        : '${n(hours)} ساعة',
  );
  String votingDurationDays(int days) => _t(
    days == 1 ? '1 day' : '${n(days)} days',
    days == 1
        ? 'يوم واحد'
        : days == 2
        ? 'يومان'
        : '${n(days)} أيام',
  );
  String votingDeadlineSummary(DateTime deadline) {
    final local = deadline.toLocal();
    final day = digits(DateFormat('EEEE, d MMMM', _dateLocale).format(local));
    final time = formatTime(local);
    return _t(
      'Voting ends on $day at $time',
      'التصويت ينتهي يوم $day الساعة $time',
    );
  }

  String get selectPreferredPlaces => _t(
    'Choose all the places you would go to, then confirm your vote.',
    'اختار كل الأماكن اللي تحب تروحها، وبعدين أكّد تصويتك.',
  );
  String get saveOutingAction => _t('Save outing', 'حفظ الخرجة');
  String get unsaveOutingAction => _t('Unsave outing', 'إلغاء حفظ الخرجة');
  String get checkingArrival =>
      _t('Verifying your location…', 'جارٍ التحقق من موقعك…');
  String get arrivalPermissionDenied => _t(
    'Allow location access to check in.',
    'اسمح بالوصول إلى الموقع لتسجيل الحضور.',
  );
  String get arrivalOutsideRadius => _t(
    'You are outside the venue radius. Move closer and try again.',
    'أنت خارج نطاق المكان. اقترب وحاول مجددًا.',
  );
  String get arrivalWindowClosed => _t(
    'Check-in is available only during the outing window.',
    'تسجيل الحضور متاح فقط خلال موعد الخرجة.',
  );
  String get removeGuest => _t('Remove participant', 'إزالة المشارك');
  String get removeGuestPrompt =>
      _t('Remove this invited participant?', 'إزالة هذا المشارك المدعو؟');
  String get manageParticipants => _t('Manage participants', 'إدارة المشاركين');
  String get outingInvitation => _t('Outing invitation', 'دعوة للخروجة');
  String get draftSyncConflict => _t(
    'Draft changed on another device. Your pending copy is kept.',
    'تم تعديل المسودة على جهاز آخر. تم الاحتفاظ بنسختك المعلقة.',
  );
  String get draftPending => _t(
    'Saved on this device; waiting to sync.',
    'تم الحفظ على هذا الجهاز؛ في انتظار المزامنة.',
  );

  String get recoverPassword => _t('Recover password', 'استعادة كلمة المرور');
  String get recoveryPhoneHelp => _t(
    'Enter your registered phone number and verify it with WhatsApp.',
    'أدخل رقم هاتفك المسجل وأكّده عبر واتساب.',
  );
  String get recoveryPasswordHelp => _t(
    'Choose a new password, then sign in again. If a request times out, try signing in before restarting recovery.',
    'اختر كلمة مرور جديدة ثم سجّل الدخول. إذا انتهت مهلة الطلب، جرّب تسجيل الدخول قبل إعادة الاستعادة.',
  );
  String get resetPassword => _t('Reset password', 'إعادة تعيين كلمة المرور');
  String get recoveryUnavailable => _t(
    'Cannot recover this number. Check it or contact support.',
    'تعذّرت استعادة هذا الرقم. راجعه أو تواصل مع الدعم.',
  );
  String get recoveryExpired => _t(
    'Recovery expired. Request a new code.',
    'انتهت صلاحية الاستعادة. اطلب رمزًا جديدًا.',
  );
  String get recoveryRateLimited => errorRateLimited;
  String get recoveryPasswordLimit => _t(
    'Password must be at most 72 UTF-8 bytes. Try a shorter password.',
    'كلمة المرور يجب ألا تتجاوز ٧٢ بايت. جرّب كلمة مرور أقصر.',
  );
  String get recoverySuccess => _t(
    'Password reset. Sign in with your new password.',
    'تم تعيين كلمة المرور. سجّل الدخول بكلمة المرور الجديدة.',
  );
  String get recoveryStartAgain =>
      _t('Use another number / start again', 'استخدام رقم آخر / البدء من جديد');
  String recoveryResendIn(int seconds) => _t(
    'Resend in ${digits(seconds.toString())} seconds',
    'إعادة الإرسال خلال ${digits(seconds.toString())} ثانية',
  );

  bool get _ar => locale.languageCode == 'ar';

  String _t(String en, String ar) => _ar ? ar : en;

  /// Locale digit display: Arabic-Indic when locale is Arabic (phones, counts).
  /// API payloads must use [DigitUtils.toWestern] / Validators.normalize* instead.
  String digits(String input) {
    if (!_ar) return input;
    const eastern = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final buffer = StringBuffer();
    for (final rune in input.runes) {
      final char = String.fromCharCode(rune);
      final persianIndex = persian.indexOf(char);
      if (persianIndex >= 0) {
        buffer.write(eastern[persianIndex]);
        continue;
      }
      final unit = rune;
      if (unit >= 0x30 && unit <= 0x39) {
        buffer.write(eastern[unit - 0x30]);
      } else {
        buffer.write(char);
      }
    }
    return buffer.toString();
  }

  /// Locale-aware number for badges, counts, prices, etc.
  String n(num value) {
    if (value is int || value == value.roundToDouble()) {
      return digits('${value.round()}');
    }
    return digits('$value');
  }

  /// Amount with optional currency (e.g. prices).
  String formatPrice(num amount, [String currency = 'EGP']) =>
      '${n(amount)} $currency';

  String get _dateLocale => locale.languageCode;

  /// Weekday + day + month (e.g. THU, 26 OCT / الخميس، ٢٦ أكتوبر).
  String formatDate(DateTime date) {
    final text = DateFormat.MMMEd(_dateLocale).format(date.toLocal());
    return digits(_ar ? text : text.toUpperCase());
  }

  String formatCreationDate(DateTime date) =>
      digits(DateFormat.MMMEd(_dateLocale).format(date.toLocal()));

  /// Compact schedule label for the Home outing card.
  String formatHomeOutingDate(DateTime date) => digits(
    (_ar
            ? DateFormat.MMMEd(_dateLocale)
            : DateFormat('EEE, d MMM', _dateLocale))
        .format(date.toLocal()),
  );

  /// Join date for profile “Member since” (e.g. 8 Nov 2026 / ٨ نوفمبر ٢٠٢٦).
  String formatMemberSince(DateTime date) {
    return digits(DateFormat.yMMMd(_dateLocale).format(date.toLocal()));
  }

  /// Clock time in the active locale (e.g. 8:00 PM / ٨:٠٠ م).
  String formatTime(DateTime date) =>
      digits(DateFormat.jm(_dateLocale).format(date.toLocal()));

  String formatStoredDate(DateTime? scheduledAt, String stored) {
    if (scheduledAt != null) return formatDate(scheduledAt);
    return digits(stored.trim());
  }

  String formatStoredTime(DateTime? scheduledAt, String stored) {
    if (scheduledAt != null) return formatTime(scheduledAt);
    final clock = _tryParseClock(stored);
    if (clock != null) return formatTime(clock);
    return digits(stored.trim());
  }

  String formatWhen(
    DateTime? scheduledAt, {
    String date = '',
    String time = '',
  }) {
    final dateText = formatStoredDate(scheduledAt, date);
    final timeText = formatStoredTime(scheduledAt, time);
    if (dateText.isEmpty) return timeText;
    if (timeText.isEmpty) return dateText;
    return '$dateText · $timeText';
  }

  /// Place hours like `12:00` or `8:00 PM`.
  String formatClock(String raw) {
    final clock = _tryParseClock(raw);
    if (clock != null) return formatTime(clock);
    return digits(raw.trim());
  }

  String formatRelative(DateTime? at, {String fallback = ''}) {
    if (at == null) return digits(fallback);
    final local = at.toLocal();
    final now = DateTime.now();
    final delta = now.difference(local);
    if (delta.inSeconds < 45) return justNow;
    if (delta.inMinutes < 60) return minutesAgo(delta.inMinutes.clamp(1, 59));
    final startOfToday = DateTime(now.year, now.month, now.day);
    if (!local.isBefore(startOfToday) && delta.inHours < 24) {
      return hoursAgo(delta.inHours.clamp(1, 23));
    }
    final startOfYesterday = startOfToday.subtract(const Duration(days: 1));
    if (!local.isBefore(startOfYesterday) && local.isBefore(startOfToday)) {
      return yesterday;
    }
    if (delta.inDays < 7) return daysAgo(delta.inDays.clamp(1, 6));
    return formatDate(local);
  }

  DateTime? _tryParseClock(String raw) {
    final text = raw.trim();
    if (text.isEmpty) return null;
    for (final pattern in ['h:mm a', 'hh:mm a', 'H:mm', 'HH:mm', 'h:mm']) {
      try {
        return DateFormat(pattern, 'en').parseLoose(text);
      } catch (_) {}
    }
    return null;
  }

  static L10n of(BuildContext context) {
    return Localizations.of<L10n>(context, L10n) ?? const L10n(Locale('en'));
  }

  static const supportedLocales = [Locale('en'), Locale('ar')];

  static const delegate = _L10nDelegate();

  // --- Shared ---
  String get chatConnected => _t('Connected', 'متصل');
  String get chatReconnecting => _t('Reconnecting', 'جارٍ إعادة الاتصال');
  String get chatDisconnected => _t('Disconnected', 'غير متصل');

  String get syncOffline =>
      _t('Offline · Showing saved data', 'غير متصل · عرض البيانات المحفوظة');
  String get syncReconnecting =>
      _t('Connecting to live updates', 'جارٍ الاتصال بالتحديثات المباشرة');
  String get syncInProgress => _t('Synchronizing', 'جارٍ المزامنة');
  String get syncWaiting => _t('Waiting to synchronize', 'في انتظار المزامنة');
  String get chatMessagePending => _t('Waiting to send', 'في انتظار الإرسال');
  String get chatMessageFailed =>
      _t('Message could not be sent', 'تعذّر إرسال الرسالة');

  String get appName => _t('Yalla 5roga', 'يلا خروجة');
  String get startupPreparing =>
      _t('Preparing Yalla 5roga…', 'بنجهز يلا خروجة…');
  String get startupFailedTitle =>
      _t('Could not start the app', 'تعذّر تشغيل التطبيق');
  String get startupFailedMessage => _t(
    'An app service couldn’t start. Please try again.',
    'تعذّر تشغيل إحدى خدمات التطبيق. حاول مرة أخرى.',
  );
  String get startupStorageMessage => _t(
    'Couldn’t open protected data. Unlock your device and retry. Don’t clear app data.',
    'تعذّر فتح البيانات المحمية. افتح قفل الجهاز وحاول مرة أخرى. لا تمسح بيانات التطبيق.',
  );
  String get startupTimeoutMessage => _t(
    'The app took too long to start. Please try again.',
    'التطبيق خد وقت طويل في التشغيل. حاول مرة أخرى.',
  );
  String get startupConfigFailedMessage => _t(
    'This build is missing its app configuration. Reinstall it using the supported build command.',
    'هذا الإصدار ناقص إعدادات التطبيق. أعد تثبيته باستخدام أمر البناء المعتمد.',
  );
  String get arabic => _t('العربية', 'العربية');
  String get english => _t('English', 'English');
  String get cancel => _t('Cancel', 'إلغاء');
  String get confirm => _t('Confirm', 'تأكيد');
  String get ok => _t('OK', 'حسناً');
  String get share => _t('Share', 'مشاركة');
  String get offlineStatus => _t(
    'You are offline. Showing saved content.',
    'أنت غير متصل. يتم عرض المحتوى المحفوظ.',
  );
  String get showPassword => _t('Show password', 'إظهار كلمة المرور');
  String get hidePassword => _t('Hide password', 'إخفاء كلمة المرور');
  String get search => _t('Search', 'بحث');
  String get searchGroups => _t('Search groups...', 'ابحث عن مجموعة...');
  String get back => _t('Back', 'رجوع');
  String get edit => _t('Edit', 'تعديل');
  String get change => _t('Change', 'تغيير');
  String get today => _t('Today', 'اليوم');
  String get yesterday => _t('Yesterday', 'أمس');
  String get justNow => _t('Just now', 'الآن');
  String minutesAgo(int count) => _t('${n(count)}m', '${n(count)} د');
  String hoursAgo(int count) => _t('${n(count)}h', '${n(count)} س');
  String daysAgo(int count) => _t('${n(count)}d', '${n(count)} ي');
  String get all => _t('All', 'الكل');
  String get owner => _t('Owner', 'المالك');
  String get member => _t('Member', 'عضو');
  String get members => _t('Members', 'الأعضاء');
  String get nothingHere => _t('Nothing here yet', 'لا يوجد شيء هنا بعد');
  String get nothingHereHint => _t(
    'When something new shows up, you’ll see it here.',
    'لما يظهر شيء جديد، هتشوفه هنا.',
  );
  String get noOutings => _t('No outings yet', 'لا توجد خروجات بعد');
  String get noOutingsHint => _t(
    'Plan something with your group to get started.',
    'خطّط خروجة مع مجموعتك للبدء.',
  );
  String get noOutingsInFilter =>
      _t('No outings in this tab', 'لا توجد خروجات في هذا التبويب');
  String get noOutingsInFilterHint => _t(
    'Try another filter or create a new plan.',
    'جرّب فلترًا آخر أو أنشئ خطة جديدة.',
  );
  String get noGroups => _t('No groups yet', 'لا توجد مجموعات بعد');
  String get noGroupsHint => _t(
    'Create a group and invite your friends.',
    'أنشئ مجموعة وادعُ أصحابك.',
  );
  String get noGroupsFound => _t('No groups found', 'لا توجد مجموعات');
  String get noGroupsFoundHint => _t(
    'Try a different name or clear the search.',
    'جرّب اسمًا آخر أو امسح البحث.',
  );
  String get noNotifications => _t('No notifications', 'لا توجد إشعارات');
  String get noNotificationsHint => _t(
    'You’re all caught up. New updates will land here.',
    'أنت على اطلاع. التحديثات الجديدة ستظهر هنا.',
  );
  String get noUnreadNotifications =>
      _t('No unread notifications', 'لا توجد إشعارات غير مقروءة');
  String get noUnreadNotificationsHint => _t(
    'Everything’s been read. Check All for the full feed.',
    'تمت قراءة الكل. راجع تبويب الكل للسجل الكامل.',
  );
  String get chatMessageFromNotification =>
      _t('Message from notification', 'الرسالة من الإشعار');

  String get noChatMessages => _t('No messages yet', 'لا توجد رسائل بعد');
  String get noChatMessagesHint => _t(
    'Say hi and start planning the details.',
    'قل مرحباً وابدأوا ترتيب التفاصيل.',
  );
  String get noPlaces => _t('No places to show', 'لا أماكن للعرض');
  String get noPlacesHint => _t(
    'Try another vibe filter to explore nearby spots.',
    'جرّب فلتر أجواء آخر لاستكشاف أماكن قريبة.',
  );
  String get noFeaturedOuting =>
      _t('No featured outing', 'لا توجد خروجة مميزة');
  String get noFeaturedOutingHint =>
      _t('Your next plan will show up here.', 'خطتك القادمة ستظهر هنا.');
  String get noGoingYet => _t('No one listed yet', 'لا أحد مدرج بعد');
  String get noGoingYetHint => _t(
    'Members will appear here once they’re in.',
    'سيظهر الأعضاء هنا بعد الانضمام.',
  );
  String get noPlaceResultsHint => _t(
    'Try another name or pick a pin on the map.',
    'جرّب اسمًا آخر أو ضع علامة على الخريطة.',
  );
  String get date => _t('Date', 'التاريخ');
  String get time => _t('Time', 'الوقت');

  // --- Splash ---
  String get plansMadeSimple => _t('Plans made simple', 'خطط أسهل');
  String get splashHeadline1 => _t('Less “where?”', 'أقل «هنروح فين؟»');
  String get splashHeadline2 => _t('More “we’re there.”', 'أكثر «يلا بينا».');
  String get splashBody => _t(
    'Create a group, vote on the plan, and make the outing actually happen.',
    'كوّن مجموعة، صوّتوا على الخطة، وخلّوا الخروجة تحصل بجد.',
  );
  String get getStarted => _t('Get Started', 'ابدأ الآن');
  String get alreadyHaveAccount => _t(
    'I already have an account · Log in',
    'لدي حساب بالفعل · تسجيل الدخول',
  );
  String get splashPreviewBadge => _t('OUTING PLAN', 'خطة خروجة');
  String get splashPreviewTitle => _t('Your next outing', 'خروجتكم الجاية');
  String get splashPreviewSubtitle => _t('Friends are in', 'الأصحاب مشاركون');
  String get splashPreviewVoted => _t('Group voted ✓', 'المجموعة صوّتت ✓');
  String get seeYouThere => _t('See you there!', 'نشوفك هناك!');

  // --- Auth ---
  String get login => _t('Log In', 'تسجيل الدخول');
  String get register => _t('Sign Up', 'إنشاء حساب');
  String get createAccount => _t('Create Account', 'إنشاء حساب');
  String get password => _t('Password', 'كلمة المرور');
  String get name => _t('Full name', 'الاسم الكامل');
  String get phone => _t('Phone number', 'رقم الهاتف');
  String get phoneHint => digits(_t('100 123 4567', '100 123 4567'));
  String get phoneCountryCode => digits('+20');
  String get countryCallingCode => _t('Country calling code', 'مفتاح الدولة');
  String get nationalPhoneNumberHint => _t('Phone number', 'رقم الهاتف');
  String get email => _t('Email', 'البريد الإلكتروني');
  String get emailHint => _t('name@example.com', 'name@example.com');
  String get nameTooShort => digits(
    _t(
      'Name must be at least 3 characters',
      'يجب أن يكون الاسم 3 أحرف على الأقل',
    ),
  );
  String get nameTooLong => digits(
    _t('Name must be at most 30 characters', 'يجب ألا يزيد الاسم عن 30 حرفاً'),
  );
  String get outingNameTooLong => digits(
    _t(
      'Outing name must be at most 20 characters',
      'يجب ألا يزيد اسم الخروجة عن 20 حرفاً',
    ),
  );
  String get passwordRequirements => digits(
    _t(
      'Use at least 8 characters with 1 uppercase, 1 lowercase, 1 number, and 1 symbol',
      'استخدم 8 أحرف على الأقل مع حرف كبير وحرف صغير ورقم ورمز',
    ),
  );
  String get editPassword => _t('Edit password', 'تعديل كلمة المرور');
  String get cancelEditPassword =>
      _t('Cancel password edit', 'إلغاء تعديل كلمة المرور');
  String get confirmWithPassword => _t(
    'Enter your current password to confirm changes',
    'أدخل كلمة المرور الحالية لتأكيد التغييرات',
  );
  String get invalidEmail =>
      _t('Enter a valid email address', 'أدخل بريداً إلكترونياً صالحاً');
  String get passwordHint => digits(
    _t(
      '8+ chars, upper, lower, number, symbol',
      '8+ أحرف، كبير وصغير ورقم ورمز',
    ),
  );
  String get nameHint => _t('Ahmed Hassan', 'أحمد حسن');
  String get forgotPassword => _t('Forgot password?', 'نسيت كلمة المرور؟');
  String get orContinueWith => _t('Or continue with', 'أو المتابعة عبر');
  String get continueWithGoogle =>
      _t('Continue with Google', 'المتابعة مع Google');
  String get continueWithApple =>
      _t('Continue with Apple', 'المتابعة مع Apple');
  String get verifyPhoneFirst => _t(
    'Verify your phone number before creating the account',
    'تحقق من رقم هاتفك قبل إنشاء الحساب',
  );
  String get emailAlreadyInUse => _t(
    'This email is already registered. Try logging in instead.',
    'هذا البريد مسجّل بالفعل. جرّب تسجيل الدخول.',
  );
  String get phoneAlreadyInUse => _t(
    'This phone number is already linked to another account.',
    'رقم الهاتف هذا مرتبط بحساب آخر بالفعل.',
  );
  String get accountExistsDifferentMethod => _t(
    'An account already exists with a different sign-in method. Try Google, Apple, or email login.',
    'يوجد حساب بنفس البيانات بطريقة دخول مختلفة. جرّب Google أو Apple أو البريد.',
  );
  String get accountDisabled => _t(
    'This account has been disabled. Contact support if you need help.',
    'تم تعطيل هذا الحساب. تواصل مع الدعم إذا احتجت مساعدة.',
  );
  String get signInMethodNotEnabled => _t(
    'This sign-in method is not available right now.',
    'طريقة تسجيل الدخول هذه غير متاحة حالياً.',
  );
  String get incorrectEmailOrPassword => _t(
    'Incorrect phone number or password. Check your details and try again.',
    'رقم الهاتف أو كلمة المرور غير صحيحة. راجع بياناتك وحاول مرة أخرى.',
  );
  String get socialSignInCancelled =>
      _t('Sign in cancelled', 'تم إلغاء تسجيل الدخول');
  String get googleSignInFailed => _t(
    'We couldn’t sign you in with Google. Please try again.',
    'تعذّر تسجيل الدخول بجوجل. حاول مرة أخرى.',
  );
  String get appleSignInUnavailable => _t(
    'Apple Sign In is not available on this device',
    'تسجيل الدخول بـ Apple غير متاح على هذا الجهاز',
  );
  String get requiredField => _t('This field is required', 'هذا الحقل مطلوب');
  String get invalidPhone =>
      _t('Enter a valid Egyptian phone number', 'أدخل رقم هاتف مصري صالح');
  String get phoneMustBe10Digits => digits(
    _t(
      'Enter a 10-digit phone number (or 11 digits starting with 0)',
      'أدخل رقم الهاتف من 10 أرقام (أو 11 رقماً يبدأ بصفر)',
    ),
  );
  String get passwordTooShort => passwordRequirements;
  String get loginFailed => _t(
    'We couldn’t sign you in. Please check your details.',
    'تعذّر تسجيل الدخول. راجع بياناتك.',
  );
  String get registerFailed => _t(
    'We couldn’t create your account. Please try again.',
    'تعذّر إنشاء الحساب. حاول مرة أخرى.',
  );
  String get welcomeBack => _t('Welcome back', 'أهلاً بعودتك');
  String get welcomeNew => _t('Welcome', 'أهلاً بك');
  String get guestFallback => _t('Guest', 'ضيف');
  String get noInternet => _t(
    'Couldn’t connect. Please check your internet.',
    'تعذّر الاتصال. تحقق من الإنترنت.',
  );
  String get connectionErrorTitle => _t('Connection error', 'خطأ في الاتصال');
  String get connectionErrorHint => _t(
    'Please check your Wi‑Fi or mobile data and try again.',
    'تحقق من الواي فاي أو بيانات الموبايل وحاول مرة أخرى.',
  );
  String get unexpectedError =>
      _t('Something went wrong. Please try again.', 'حدث خطأ. حاول مرة أخرى.');
  String get errorNoInternet => noInternet;
  String get errorTimeout => _t(
    'Connection timed out. Please try again.',
    'انتهت مهلة الاتصال. حاول مرة أخرى.',
  );
  String get errorSessionExpired => _t(
    'Your session has expired. Please log in again.',
    'انتهت جلستك. سجّل الدخول مرة أخرى.',
  );
  String get errorForbidden => _t(
    'You don’t have permission to do this.',
    'ليس لديك صلاحية لهذا الإجراء.',
  );
  String get notificationTargetUnavailable => _t(
    'This content is unavailable or you no longer have access.',
    'هذا المحتوى غير متاح أو لم يعد بإمكانك الوصول إليه.',
  );

  String get errorNotFound =>
      _t('This item is no longer available.', 'هذا العنصر لم يعد متاحاً.');
  String get errorConflict => _t(
    'This action can’t be completed right now.',
    'لا يمكن إتمام هذا الإجراء الآن.',
  );
  String get errorValidation => _t(
    'Please check your information and try again.',
    'راجع بياناتك وحاول مرة أخرى.',
  );
  String get errorServer => _t(
    'Couldn’t complete this. Try again later.',
    'تعذّر إتمام الطلب. حاول لاحقًا.',
  );
  String get errorSocket => _t(
    'Live connection lost. Reconnecting…',
    'انقطع الاتصال المباشر. جارٍ إعادة الاتصال…',
  );
  String get errorUnexpected => unexpectedError;
  String get errorRateLimited =>
      _t('Too many attempts. Try again later.', 'محاولات كثيرة. حاول لاحقًا.');
  String get dataLoadFailed => _t(
    'Couldn’t load this. Please try again.',
    'تعذّر التحميل. حاول مرة أخرى.',
  );
  String get dataSendFailed => _t(
    'Couldn’t complete that. Please try again.',
    'تعذّر إتمام العملية. حاول مرة أخرى.',
  );
  String get letsGetYouOut => _t('Let’s get you out.', 'يلا نخرج.');
  String get joinTheFun => _t('Join the fun.', 'انضم للمتعة.');
  String get authSignInTitle => _t('Welcome Back!', 'أهلاً بعودتك!');
  String get authSignUpTitle => _t('Create Your Account', 'أنشئ حسابك');
  String get authLoginSubtitle => _t(
    'Sign in to your Yalla 5roga account and plan your next khroga.',
    'سجّل دخولك إلى حسابك على يلا خروجة وخطّط لخروجتك القادمة.',
  );
  String get authSignupSubtitle => _t(
    'Join Yalla 5roga and plan amazing outings with your friends.',
    'انضم إلى يلا خروجة وخطّط لخروجات حلوة مع أصحابك.',
  );
  String get authSignIn => _t('Sign in', 'تسجيل الدخول');
  String get authSignUp => _t('Sign up', 'إنشاء حساب');
  String get authCreateAccount => _t('Create account', 'إنشاء حساب');
  String get authFullName => _t('Full name', 'الاسم الكامل');
  String get authNoAccount => _t('Don’t have an account?', 'ليس لديك حساب؟');
  String get authAlreadyHaveAccount =>
      _t('Already have an account?', 'لديك حساب بالفعل؟');
  String get authConsentPrefix => _t('I agree to the ', 'أوافق على ');
  String get authTermsOfService => _t('Terms of Service', 'شروط الخدمة');
  String get authConsentAnd => _t(' and ', ' و');
  String get newHere => _t('New here?', 'جديد هنا؟');
  String get createYourAccount => _t('Create your account', 'أنشئ حسابك');
  String get alreadyMember => _t('Already a member?', 'لديك حساب بالفعل؟');
  String get agreeTerms => _t(
    'I agree to the Terms of Service and Privacy Policy.',
    'أوافق على شروط الخدمة وسياسة الخصوصية.',
  );
  String get resetLinkSent => _t(
    'A reset code will be sent to your phone',
    'سيتم إرسال رمز الاستعادة إلى هاتفك',
  );
  String welcomeBackName(String name) =>
      _t('Welcome back, $name!', 'أهلاً بعودتك، $name!');
  String get accountCreated =>
      _t('Account created successfully!', 'تم إنشاء الحساب بنجاح!');
  String get termsRequired =>
      _t('Please agree to the Terms first', 'وافق على الشروط أولاً');

  // --- Navigation ---
  String get navHome => _t('Home', 'الرئيسية');
  String get navGroups => _t('Groups', 'المجموعات');
  String get navOutings => _t('Outings', 'الخروجات');
  String get navProfile => _t('Profile', 'الملف الشخصي');
  String get internationalPhoneHint => _t(
    'Egyptian number or +country code',
    'رقم مصري أو رقم يبدأ بمفتاح الدولة',
  );
  String get groupWhatsAppConsent => _t(
    'Only recipients who opted in can receive automatic WhatsApp invitations. You can share other invitations yourself.',
    'الدعوات التلقائية على واتساب بتوصل بس للي وافقوا عليها. تقدر تبعت باقي الدعوات بنفسك.',
  );
  String get whatsappInvites => _t('WhatsApp invitations', 'دعوات واتساب');
  String get whatsappOptInPrompt => _t(
    'Only confirm if these recipients agreed to receive a WhatsApp invitation from Yalla 5roga.',
    'أكد فقط إذا وافق المستلمون على تلقي دعوة واتساب من يلا خروجة.',
  );
  String get confirmWhatsAppInvites =>
      _t('Confirm WhatsApp invitations', 'أكد دعوات واتساب');
  String get sendManually => _t('Send manually', 'إرسال يدوي');
  String get inviteByWhatsApp =>
      _t('Invite phone contacts', 'دعوة جهات اتصال الهاتف');
  String get sendEventInvitesManually => _t(
    'Open each invitation in WhatsApp to send it.',
    'افتح كل دعوة في واتساب لإرسالها.',
  );
  String get whatsappGuestLimit =>
      _t('Select up to 50 phone guests.', 'اختر حتى ٥٠ ضيفًا من الهاتف.');
  String whatsappGuestCount(int count) =>
      _t('${n(count)} via WhatsApp', '${n(count)} عبر واتساب');
  String confirmedArrivals(int count) =>
      _t('${n(count)} confirmed present', '${n(count)} تم تأكيد حضورهم');
  String get arrivalUnconfirmed =>
      _t('Not yet verified', 'لم يتم التحقق من الحضور بعد');
  String get arrivalVerified => _t('Arrived', 'وصل');
  String get arrivalLocationUnavailable =>
      _t('Location unavailable', 'الموقع غير متاح');
  String get arrivalNeedsVenue => _t(
    'Location verification starts at the scheduled time once the venue is confirmed on the map.',
    'يبدأ التحقق من الحضور في الموعد المحدد بعد تأكيد المكان على الخريطة.',
  );
  String get arrivalStartsAtOutingTime => _t(
    'Arrival tracking starts at the outing time.',
    'متابعة الوصول بتبدأ في معاد الخروجة.',
  );
  String get whoArrived => _t('Who’s arrived', 'مين وصل');
  String get nobodyArrived => _t('No arrivals yet', 'لم يصل أحد بعد');
  String get automaticArrivalHint => _t(
    'Opening this outing during its arrival window uses your device location to verify your arrival.',
    'عند فتح هذه الخروجة خلال وقت تسجيل الحضور، يُستخدم موقع جهازك للتحقق من وصولك.',
  );
  String get arrivalsLoadFailed =>
      _t('Could not load arrivals', 'تعذر تحميل قائمة الوصول');
  String get navDiscover => _t('Discover', 'استكشف');
  String get navSettings => _t('Settings', 'الإعدادات');
  String get settings => _t('Settings', 'الإعدادات');

  // --- Home ---
  String get goodMorning => _t('Good morning,', 'صباح الخير،');
  String get goodAfternoon => _t('Good afternoon,', 'مساء الخير،');
  String get goodEvening => _t('Good evening,', 'مساء الخير،');
  String greetingForHour(int hour) {
    if (hour < 12) return goodMorning;
    if (hour < 17) return goodAfternoon;
    return goodEvening;
  }

  String get noUpcomingOutings =>
      _t('No upcoming outings', 'لا توجد خروجات قادمة');
  String get tryAgain => _t('Try again', 'حاول مرة أخرى');
  String get nextUp => _t('Next up', 'الخروجة القادمة');
  String get quickActions => _t('Quick actions', 'إجراءات سريعة');
  String get makeItHappen => _t('Make it happen', 'خلّيها تحصل');
  String get newOuting => _t('New outing', 'خروجة جديدة');
  String get createSpecialEvent =>
      _t('Create a special event', 'إنشاء مناسبة خاصة');
  String get specialEventSubtitle => _t(
    'Plan a birthday, wedding, or celebration',
    'خطط لعيد ميلاد أو فرح أو احتفال',
  );
  String get newGroup => _t('New group', 'مجموعة جديدة');
  String get discover => _t('Discover', 'استكشف');
  String get invite => _t('Invite', 'ادعُ أصدقاءك');
  String get happeningNow => _t('Happening now', 'يحدث الآن');
  String get seeAll => _t('See all', 'عرض الكل');
  String get outingCardUntitled => _t('Untitled outing', 'خروجة بدون اسم');
  String get outingCardGroupMissing =>
      _t('Group unavailable', 'المجموعة غير متاحة');
  String get outingCardPersonal => _t('Personal outing', 'خروجة شخصية');
  String get outingCardNoDate => _t('Date TBD', 'لم يُحدد الموعد');
  String get outingCardNoTime => _t('Time TBD', 'الوقت غير محدد');
  String get outingCardUnknown => _t('Status unavailable', 'الحالة غير متاحة');
  String get outingCardSaved => _t('Saved', 'محفوظة');
  String outingCardInvitation(String status) =>
      _t('Invitation · $status', 'الدعوة · $status');
  String outingCardResponse(String status) =>
      _t('RSVP · $status', 'الحضور · $status');
  String outingCardTime(DateTime? at, String raw) {
    if (at != null) return formatTime(at);
    final value = DigitUtils.toWestern(raw.trim())
        .toUpperCase()
        .replaceFirst(RegExp(r'\s*ص$'), ' AM')
        .replaceFirst(RegExp(r'\s*م$'), ' PM');
    if (!RegExp(
      r'^(?:[01]?\d|2[0-3]):[0-5]\d$|^(?:0?[1-9]|1[0-2]):[0-5]\d [AP]M$',
    ).hasMatch(value)) {
      return outingCardNoTime;
    }
    return formatStoredTime(null, value);
  }

  String get voteForOutingPlace =>
      _t('Vote for the outing place', 'صوّت لمكان الخروجة');
  String get noActiveOrUpcomingOutings => _t(
    'No active votes or upcoming outings',
    'لا توجد تصويتات نشطة أو خروجات قادمة',
  );

  String outingVoteTimeLeft(int minutes) {
    final days = minutes ~/ 1440;
    final hours = (minutes ~/ 60) % 24;
    final mins = minutes % 60;
    if (days > 0) {
      return _t(
        '${n(days)}d ${n(hours)}h left',
        'متبقي ${n(days)} ي ${n(hours)} س',
      );
    }
    if (hours > 0) {
      return _t(
        '${n(hours)}h ${n(mins)}m left',
        'متبقي ${n(hours)} س ${n(mins)} د',
      );
    }
    return _t('${n(mins)}m left', 'متبقي ${n(mins)} د');
  }

  String get twoHoursLeft => digits(_t('2h left', 'متبقي ساعتان'));
  String get exploreNearby =>
      _t('Explore nearby places', 'استكشف الأماكن القريبة');
  String get inviteFriends => _t('Invite your friends', 'ادعُ أصدقاءك');
  String inviteDownloadMessage(String url) => _t(
    'Hey! Come plan outings with me on Yalla 5roga. Download the app: $url',
    'تعالى نخطط خروجتنا مع بعض على يلا خروجة. نزّل التطبيق من هنا: $url',
  );
  String get couldNotOpenWhatsApp =>
      _t('Could not open WhatsApp', 'تعذّر فتح واتساب');
  String get tryThis => _t('Try this', 'جرّب دي');
  String get suggestedForYou => _t('Suggested for you', 'مقترحة لك');
  String get discoverSubtitle => _t(
    'Browse places with vibes, prices, and hours',
    'تصفح أماكن بأجواء وأسعار ومواعيد',
  );
  String get placesToExplore => _t('Places to explore', 'أماكن تكتشفها');
  String get nearbyPlaces => _t('Nearby places', 'أماكن قريبة');
  String get featuredPlaces => _t('Featured places', 'أماكن مميزة');
  String get allPlaces => _t('All places', 'كل الأماكن');
  String get aboutPlace => _t('About', 'عن المكان');
  String get prices => _t('Prices', 'الأسعار');
  String get workingHours => _t('Working hours', 'مواعيد العمل');
  String get closed => _t('Closed', 'مغلق');
  String get planOutingHere => _t('Plan an outing here', 'خطط خروجة هنا');
  String get authTooManyRequests => _t(
    'Too many attempts. Please try again later.',
    'محاولات كثيرة جداً. حاول لاحقاً.',
  );
  String get authVerificationFailed => _t(
    'Phone verification failed. Please try again.',
    'فشل التحقق من الهاتف. حاول مرة أخرى.',
  );
  String get authAppNotConfigured => _t(
    'We couldn’t verify this device. Please try again later.',
    'تعذّر التحقق من هذا الجهاز. حاول لاحقاً.',
  );

  /// Maps Firebase / local auth error codes to localized copy.
  String phoneAuthError(String? code, {String? fallback}) =>
      authError(code, fallback: fallback);

  /// Maps Firebase / local auth error codes to localized copy.
  ///
  /// [fallback] is used only when it does not look technical (no exception
  /// names, status codes, or stack-like text).
  String authError(String? code, {String? fallback}) {
    return switch (code) {
      'invalid-phone-number' => _t(
        'Invalid phone number.',
        'رقم الهاتف غير صالح.',
      ),
      'unauthorized' => errorSessionExpired,
      'too-many-requests' => authTooManyRequests,
      'network-request-failed' ||
      'network' => _t('No internet connection.', 'لا يوجد اتصال بالإنترنت.'),
      'timeout' => errorTimeout,
      'verification-timeout' => errorTimeout,
      'app-not-authorized' ||
      'captcha-check-failed' ||
      'missing-client-identifier' ||
      'invalid-app-credential' => authAppNotConfigured,
      'verification-failed' => authVerificationFailed,
      'invalid-email' => invalidEmail,
      'email-already-in-use' => emailAlreadyInUse,
      'credential-already-in-use' ||
      'provider-already-linked' => phoneAlreadyInUse,
      'account-exists-with-different-credential' =>
        accountExistsDifferentMethod,
      'user-disabled' => accountDisabled,
      'signup-phone-unavailable' => signupPhoneUnavailable,
      'ACCOUNT_DELETION_IN_PROGRESS' => accountDeletionInProgress,
      'PHONE_ALREADY_REGISTERED' => phoneAlreadyInUse,
      'operation-not-allowed' => signInMethodNotEnabled,
      'weak-password' => passwordTooShort,
      'user-not-found' => _t('Account not found.', 'الحساب غير موجود.'),
      'wrong-password' => _t('Incorrect password.', 'كلمة المرور غير صحيحة.'),
      'invalid-credential' => _t(
        'Incorrect phone number or password.',
        'رقم الهاتف أو كلمة المرور غير صحيحة.',
      ),
      'server' || 'unexpected' => unexpectedError,
      'cancelled' => socialSignInCancelled,
      'google-sign-in-failed' || 'sign_in_failed' => googleSignInFailed,
      'apple-unavailable' => appleSignInUnavailable,
      'requires-recent-login' => requiresRecentLogin,
      'forbidden' => errorForbidden,
      _ => _safeAuthFallback(fallback),
    };
  }

  String _safeAuthFallback(String? fallback) {
    final text = fallback?.trim();
    if (text == null || text.isEmpty) return unexpectedError;
    final lower = text.toLowerCase();
    if (lower.contains('exception') ||
        lower.contains('firebase') ||
        lower.contains('dio') ||
        lower.contains('status') ||
        lower.contains('stack') ||
        RegExp(r'\b[45]\d{2}\b').hasMatch(text)) {
      return unexpectedError;
    }
    return text;
  }

  String get useThisIdea => _t('Use this idea', 'استخدم الفكرة');
  String get planThisOuting => _t('Plan this outing', 'خطط الخروجة');
  String get allVibes => _t('All vibes', 'كل الأجواء');
  String get discoverAllPlaces => _t('All', 'الكل');
  String get discoverCreateOutingHere =>
      _t('Create Outing Here', 'اعمل خروجة هنا');
  String get discoverPlaceDetails => _t('Place details', 'تفاصيل المكان');
  String outingAtPlace(String place, String time) =>
      digits(_t('$place · $time', '$place · $time'));

  String priceLevelLabel(String level) => switch (level) {
    'free' => _t('Free', 'مجاني'),
    'budget' => _t('Budget', 'اقتصادي'),
    'moderate' => _t('Moderate', 'متوسط'),
    'expensive' => _t('Expensive', 'مرتفع'),
    'luxury' => _t('Luxury', 'فاخر'),
    _ => level,
  };

  String weekdayLabel(String day) => switch (day) {
    'monday' => _t('Monday', 'الاثنين'),
    'tuesday' => _t('Tuesday', 'الثلاثاء'),
    'wednesday' => _t('Wednesday', 'الأربعاء'),
    'thursday' => _t('Thursday', 'الخميس'),
    'friday' => _t('Friday', 'الجمعة'),
    'saturday' => _t('Saturday', 'السبت'),
    'sunday' => _t('Sunday', 'الأحد'),
    _ => day,
  };

  String discoverPriceLabel(String key) => switch (key) {
    'entry' => _t('Entry', 'دخول'),
    'parking' => _t('Parking', 'انتظار'),
    'brunch_set' => _t('Brunch set', 'وجبة برانش'),
    'coffee' => _t('Coffee', 'قهوة'),
    'games' => _t('Games', 'ألعاب'),
    'drinks' => _t('Drinks', 'مشروبات'),
    'bowling' => _t('Bowling', 'بولينج'),
    'food' => _t('Food', 'أكل'),
    'ticket' => _t('Ticket', 'تذكرة'),
    'combo' => _t('Combo', 'كومبو'),
    'dinner' => _t('Dinner', 'عشاء'),
    _ => key,
  };

  String vibeLabel(String vibe) => switch (vibe) {
    'food' => food,
    'activity' => activity,
    'outdoor' => outdoor,
    'movie' => movie,
    _ => all,
  };

  String suggestedArea(String area) => switch (area) {
    'New Cairo' => _t('New Cairo', 'القاهرة الجديدة'),
    'Maadi' => _t('Maadi', 'المعادي'),
    'Zamalek' => _t('Zamalek', 'الزمالك'),
    'Heliopolis' => _t('Heliopolis', 'مصر الجديدة'),
    'Islamic Cairo' => _t('Islamic Cairo', 'القاهرة الإسلامية'),
    'Garden City' => _t('Garden City', 'جاردن سيتي'),
    'Downtown' => _t('Downtown', 'وسط البلد'),
    'Cairo Festival City' => _t('Cairo Festival City', 'كايرو فستيفال سيتي'),
    _ => area,
  };

  // --- Groups ---
  String get yourCircles => _t('Your circles', 'دوائرك');
  String get groupChatThreads => _t('Group chats', 'محادثات المجموعة');
  String get groupActivityOutings => _t('Group outings', 'خروجات المجموعة');
  String get groupActivityVotes =>
      _t('Group voting sessions', 'تصويتات المجموعة');

  String groupUnreadMessages(int count) => _t(
    'Unread chat messages · ${digits("$count")}',
    'رسائل غير مقروءة · ${digits("$count")}',
  );
  String groupNewMessages(int count) => _groupStatistic(
    count,
    'New Message',
    'New Messages',
    'رسالة جديدة',
    'رسالتان جديدتان',
    'رسائل جديدة',
    'رسالة جديدة',
  );
  String groupUnseenOutings(int count) => _t(
    'Unseen outings · ${digits("$count")}',
    'خروجات لم تُشاهد · ${digits("$count")}',
  );
  String groupUnseenVoting(int count) => _t(
    'Unseen voting sessions · ${digits("$count")}',
    'تصويتات لم تُشاهد · ${digits("$count")}',
  );

  String get groupsTitle => _t('Groups', 'المجموعات');
  String activeGroupsFriends(int groups, int friends) {
    final friendsLabel = _groupStatistic(
      friends,
      'friend',
      'friends',
      'صديق واحد',
      'صديقان',
      'أصدقاء',
      'صديقًا',
    );
    return '${groupListSummary(groups)} · $friendsLabel';
  }

  String groupMembersCount(int count) => _groupStatistic(
    count,
    'member',
    'members',
    'عضو واحد',
    'عضوان',
    'أعضاء',
    'عضوًا',
  );

  String groupOutingsCount(int count) => _groupStatistic(
    count,
    'outing',
    'outings',
    'خروجة واحدة',
    'خروجتان',
    'خروجات',
    'خروجة',
  );

  String _groupStatistic(
    int count,
    String singular,
    String plural,
    String one,
    String two,
    String few,
    String other,
  ) {
    final value = n(count);
    if (!_ar) return '$value ${count == 1 ? singular : plural}';
    return Intl.plural(
      count,
      locale: 'ar',
      zero: '$value $few',
      one: one,
      two: two,
      few: '$value $few',
      other: '$value $other',
    );
  }

  String get allGroups => _t('All groups', 'كل المجموعات');
  String get mostActive => _t('Most active', 'الأكثر نشاطاً');
  String get recentlyAdded => _t('Recently added', 'المضافة حديثاً');
  String get activeNow => _t('ACTIVE NOW', 'نشطة الآن');
  String get currentDecision => _t('CURRENT DECISION', 'القرار الحالي');
  String get whereShouldWeGo => _t('Where should we go?', 'هنروح فين؟');
  String votedCount(int voted, int total) {
    final v = n(voted);
    final t = n(total);
    return _t('$v/$t voted', 'صوّت $v/$t');
  }

  String get voteNow => _t('Vote now', 'صوّت الآن');
  String get startNewCircle => _t('Start a new circle', 'ابدأ مجموعة جديدة');
  String get inviteFriendsToGroups =>
      _t('Invite friends to your groups', 'ادعُ أصدقاءك إلى مجموعاتك');
  String get clearGroupSearch => _t('Clear search', 'مسح البحث');
  String membersOutings(int members, int outings) {
    return '${groupMemberCount(members)} · ${groupOutingCount(outings)}';
  }

  String groupMemberCount(int count) =>
      _t('${n(count)} ${count == 1 ? 'member' : 'members'}', switch (count) {
        1 => 'عضو واحد',
        2 => 'عضوان',
        >= 3 && <= 10 => '${n(count)} أعضاء',
        _ => '${n(count)} عضو',
      });

  String groupOutingCount(int count) =>
      _t('${n(count)} ${count == 1 ? 'outing' : 'outings'}', switch (count) {
        1 => 'خروجة واحدة',
        2 => 'خروجتان',
        >= 3 && <= 10 => '${n(count)} خروجات',
        _ => '${n(count)} خروجة',
      });

  String get createGroup => _t('Create a group', 'إنشاء مجموعة');
  String get groupName => _t('Group name', 'اسم المجموعة');
  String get groupNameHint => _t('Friday friends', 'أصدقاء الجمعة');
  String get invitePeople => _t('Invite people', 'دعوة أشخاص');
  String get addPeople => _t('Add people', 'إضافة أشخاص');
  String get addByPhone =>
      _t('Add people by phone number', 'إضافة أشخاص برقم الهاتف');
  String get addPhone => _t('Add', 'إضافة');
  String get selectFromContacts =>
      _t('Select from contacts', 'اختر من جهات الاتصال');
  String get searchContactsHint =>
      _t('Search by name or number', 'ابحث بالاسم أو الرقم');
  String get noDeviceContacts => _t(
    'No Egyptian phone numbers found in your contacts.',
    'لا توجد أرقام مصرية في جهات اتصالك.',
  );
  String addSelectedContacts(int count) {
    final n = this.n(count);
    return _t('Add $n contact(s)', 'إضافة $n جهة اتصال');
  }

  String get phoneAlreadyAdded =>
      _t('This number is already added', 'هذا الرقم مضاف بالفعل');
  String get changeGroupImage =>
      _t('Choose a group photo', 'اختر صورة المجموعة');
  String get groupPhotoOptional =>
      _t('Group photo (optional)', 'صورة المجموعة (اختياري)');
  String get outingPhotoOptional =>
      _t('Outing photo (optional)', 'صورة الخروجة (اختياري)');
  String get groupImageUpdated =>
      _t('Group photo updated', 'تم تحديث صورة المجموعة');
  String memberAdded(String name) =>
      _t('$name added to the group', 'تمت إضافة $name إلى المجموعة');
  String inviteSentWhatsApp(String phone) => _t(
    'Invite ready for $phone. Opening WhatsApp…',
    'الدعوة جاهزة لـ $phone. جارٍ فتح واتساب…',
  );
  String invitesQueued(int count) {
    final n = this.n(count);
    return _t(
      '$n WhatsApp invite(s) created. They’ll join after installing and verifying that number.',
      'تم إنشاء $n دعوة واتساب. سينضمون بعد تثبيت التطبيق والتحقق من الرقم.',
    );
  }

  String memberRemoved(String name) =>
      _t('$name removed from the group', 'تمت إزالة $name من المجموعة');
  String get noMorePeople => _t(
    'Everyone you know is already in this group',
    'كل من تعرفه موجود بالفعل في هذه المجموعة',
  );
  String get groupCreated =>
      _t('Group created successfully.', 'تم إنشاء المجموعة بنجاح.');
  String get groupOutings => _t('Group outings', 'خروجات المجموعة');
  String get noGroupOutings => _t(
    'No outings yet. Create the first one.',
    'لا توجد خروجات بعد. أنشئ الأولى.',
  );
  String get chooseGroup => _t('Choose a group', 'اختر مجموعة');
  String get groupDetails => _t('Group details', 'تفاصيل المجموعة');
  String get groupSmartMeetAction => _t('Smart meet', 'لقاء ذكي');
  String get groupInfo => _t('Group info', 'معلومات المجموعة');
  String get groupActions => _t('Group actions', 'إجراءات المجموعة');
  String get groupBio => _t('About', 'عن المجموعة');
  String get editGroupBio => _t('Edit bio', 'تعديل نبذة المجموعة');
  String groupBioTooLong(int limit) => _t(
    'Use ${n(limit)} characters or fewer.',
    'استخدم ${n(limit)} حرفًا أو أقل.',
  );
  String get groupBioHint =>
      _t('What is this group about?', 'عن ماذا تدور هذه المجموعة؟');
  String get noGroupBio => _t('No description yet', 'لا يوجد وصف بعد');
  String get activeVotes => _t('Active votes', 'التصويتات النشطة');
  String get activeVoting => _t('Active voting', 'التصويت النشط');
  String get noActiveVotes => _t(
    'No active votes yet. Start an outing to vote together.',
    'لا توجد تصويتات نشطة بعد. ابدأ خرجة للتصويت معاً.',
  );
  String get groupNoUpcomingOutings =>
      _t('No upcoming outings', 'لا توجد خروجات قادمة');
  String get groupNoActiveVotes =>
      _t('No active votes yet', 'لا توجد تصويتات نشطة بعد');
  String get groupStartVote =>
      _t('Start an outing to vote together.', 'ابدأ خروجة للتصويت معًا.');
  String get groupLocationPending =>
      _t('Location pending', 'لم يُحدد المكان بعد');
  String get leaveAndDeleteGroup =>
      _t('Leave and delete group', 'مغادرة وحذف المجموعة');
  String get leaveAndDeleteGroupTitle =>
      _t('Leave and delete group?', 'مغادرة وحذف المجموعة؟');
  String get groupLastOwnerCannotLeave => _t(
    'The last owner cannot leave while the group has other members.',
    'لا يمكن للمالك الأخير المغادرة طالما في المجموعة أعضاء آخرون.',
  );
  String get groupCannotDeleteWithOutings => _t(
    'Groups with outings cannot be deleted.',
    'لا يمكن حذف مجموعة تحتوي على خروجات.',
  );
  String groupExitMessage(String name, {required bool delete}) => delete
      ? _t(
          'You are the last member of “$name”. Leaving will permanently delete the group and all of its outings.',
          'أنت العضو الأخير في «$name». المغادرة ستحذف المجموعة وجميع خروجاتها نهائيًا.',
        )
      : _t(
          'Leave “$name”? You will lose access to resources exclusive to group members.',
          'هل تريد مغادرة «$name»؟ ستفقد الوصول إلى الموارد المخصصة لأعضاء المجموعة.',
        );
  String get groupExitChanged => _t(
    'Group membership changed. Review the available actions and try again.',
    'تغيّرت عضوية المجموعة. راجع الإجراءات المتاحة وحاول مرة أخرى.',
  );
  String get groupDeleted => _t('Group deleted', 'تم حذف المجموعة');
  String get noActiveVotesHint => _t(
    'When a group starts voting, it will show up here.',
    'لما تبدأ مجموعة تصويت، هيظهر هنا.',
  );
  String get pendingGroupRegistration =>
      _t('Pending invitation', 'دعوة معلّقة');
  String get removeMember => _t('Remove', 'إزالة');
  String get removeMemberTitle => _t('Remove Member?', 'إزالة العضو؟');
  String removeMemberMessage(String name) => _t(
    'Are you sure you want to remove $name from this group?',
    'هل أنت متأكد أنك تريد إزالة $name من هذه المجموعة؟',
  );
  String get leaveGroup => _t('Leave Group', 'مغادرة المجموعة');
  String get leaveGroupTitle => _t('Leave Group?', 'مغادرة المجموعة؟');
  String get leaveSoleOwnerMessage => _t(
    'You are the last member. Leaving will permanently delete this group and all of its outings.',
    'أنت العضو الأخير. المغادرة ستحذف هذه المجموعة وجميع خروجاتها نهائيًا.',
  );
  String get leaveGroupMessage => _t(
    'Are you sure you want to leave this group?',
    'هل أنت متأكد أنك تريد مغادرة هذه المجموعة؟',
  );
  String get leftGroup => _t('You left the group', 'غادرت المجموعة');

  // --- Invitations ---
  String get ownedGroups => _t('Created by me', 'أنشأتها');
  String get draftOuting => _t('Draft', 'مسودة');
  String get invitationHistory => _t('Invitation history', 'سجل الدعوات');
  String get pendingInvitationStatus => _t('Pending', 'قيد الانتظار');
  String get acceptedInvitationStatus => _t('Accepted', 'مقبولة');
  String get declinedInvitationStatus => _t('Declined', 'مرفوضة');
  String get expiredInvitationStatus => _t('Expired', 'منتهية');
  String get revokedInvitationStatus => _t('Revoked', 'ملغاة');
  String get invitations => _t('Invitations', 'الدعوات');
  String invitedBy(String name) => _t('Invited by $name', 'دعا $name');

  /// Invitation card message: `"<name> invited you to join"` + group name.
  String invitedYouToJoin(String name) =>
      _t('$name invited you to join', 'دعاك $name للانضمام');
  String invitationAccepted(String groupName) =>
      _t('You joined $groupName', 'انضممت إلى $groupName');
  String invitationDeclined(String groupName) =>
      _t('Declined invitation to $groupName', 'رفضت الدعوة إلى $groupName');
  String get declineInvitationTitle => _t('Decline Invitation?', 'رفض الدعوة؟');
  String get declineInvitationMessage => _t(
    'Are you sure you want to decline this invitation? You can always rejoin later if invited again.',
    'هل أنت متأكد أنك تريد رفض هذه الدعوة؟ يمكنك دائمًا إعادة الانضمام لاحقًا إذا دُعيت مرة أخرى.',
  );
  String get noInvitations => _t('No invitations', 'لا توجد دعوات');
  String get accept => _t('Accept', 'قبول');
  String get decline => _t('Decline', 'رفض');
  String get retry => _t('Retry', 'إعادة المحاولة');

  // --- Outings ---
  String get makeAMemory => _t('Make a memory', 'اصنع ذكرى');
  String get outingsTitle => _t('Outings', 'الخروجات');
  String get plan => _t('New plan', 'خطّط جديدة');
  String get upcoming => _t('Upcoming', 'القادمة');
  String get voting => _t('Voting', 'التصويت');
  String get past => _t('Past', 'السابقة');
  String get thisWeekend => _t('This weekend', 'نهاية هذا الأسبوع');
  String get confirmed => _t('Confirmed', 'مؤكدة');
  String get youreIn => _t("You're in", 'أنت مشارك');
  String get viewPlan => _t('View plan', 'عرض الخطة');
  String get viewLocation => _t('View location', 'عرض الموقع');
  String get needsYourVote => _t('Needs your vote', 'تحتاج تصويتك');
  String endsInDuration(int hours, int minutes) {
    final h = n(hours);
    final m = n(minutes);
    return _t('Ends in ${h}h ${m}m', 'ينتهي خلال $h س $m د');
  }

  String get noResponse => _t('No response', 'لم يرد بعد');
  String voteCountdown(int days, int hours, int minutes, int seconds) {
    final h = digits(hours.toString().padLeft(2, '0'));
    final m = digits(minutes.toString().padLeft(2, '0'));
    final s = digits(seconds.toString().padLeft(2, '0'));
    final d = days > 0 ? _t('${n(days)}d ', '${n(days)} ي ') : '';
    return _t('Ends in $d${h}h ${m}m ${s}s', 'متبقي $d$h س $m د $s ث');
  }

  String get voteEnded => _t('Voting ended', 'انتهى التصويت');
  String get pickFavoritePlace =>
      _t('Pick one or more places', 'اختر مكاناً أو أكثر');
  String suggestedForVibe(String vibe) =>
      _t('Suggested for $vibe', 'مقترحات لـ $vibe');
  String get confirmVote => _t('Confirm vote', 'تأكيد التصويت');
  String get voteLocked => _t(
    'Your vote is locked and can no longer be changed',
    'تم قفل تصويتك ولا يمكن تغييره',
  );
  String get pickImInToVote =>
      _t("Pick I'm In to choose places", 'اختر "أنا مشارك" لاختيار الأماكن');
  String get notInCannotVotePlaces => _t(
    'Not In — place voting is disabled',
    'لن أحضر — تصويت الأماكن غير متاح',
  );
  String votesPercent(int votes, int percent) {
    final v = n(votes);
    final p = n(percent);
    return _t('$v votes · $p%', '$v أصوات · $p٪');
  }

  String get pickMultiplePlaces => digits(
    _t(
      'Pick 2 or more places for the group to vote on',
      'اختر مكانين أو أكثر لتصوّت عليهم المجموعة',
    ),
  );
  String placesSelected(int count) {
    final c = n(count);
    return _t('$c places selected', 'تم اختيار $c أماكن');
  }

  String get pickAtLeastTwoPlaces =>
      digits(_t('Please pick at least 2 places', 'اختر مكانين على الأقل'));
  String get decreaseVoteHours =>
      _t('Decrease voting hours', 'تقليل ساعات التصويت');
  String get increaseVoteHours =>
      _t('Increase voting hours', 'زيادة ساعات التصويت');
  String get voteDeadlineHours => _t('Vote closes after', 'يغلق التصويت بعد');
  String get voteDeadlineHint => _t(
    'Set how many hours members have to vote',
    'حدد عدد الساعات المتاحة للتصويت',
  );
  String hoursCount(int hours) {
    final h = n(hours);
    return _t('$h h', '$h س');
  }

  String voteClosesInHours(int hours) {
    final h = n(hours);
    return _t('Vote closes in $h hours', 'يغلق التصويت خلال $h ساعات');
  }

  String get suggestPlaces => _t('Place votes', 'تصويت الأماكن');
  String get suggest => _t('Suggest', 'اقترح');
  String get suggestPlacesHint => _t(
    'Create an outing and tap Add places so the group can vote.',
    'أنشئ خروجة واضغط أضف أماكن لتصوّت المجموعة.',
  );
  String get suggestPlacesSheetHint => _t(
    'Add 2–5 places, then set how many hours the vote stays open.',
    'أضف من 2 إلى 5 أماكن، ثم حدد ساعات بقاء التصويت مفتوحاً.',
  );
  String get noPlaceSuggestions => _t(
    'No place votes yet. Create an outing and add places.',
    'لا يوجد تصويت أماكن بعد. أنشئ خروجة وأضف أماكن.',
  );
  String get publishSuggestion => _t('Publish suggestion', 'نشر الاقتراح');
  String get placesSuggested => _t(
    'Places suggested — group can vote now',
    'تم اقتراح الأماكن — المجموعة يمكنها التصويت الآن',
  );
  String get addPlace => _t('Add place', 'أضف مكاناً');
  String get addAnotherPlace => _t('Add another place', 'أضف مكاناً آخر');
  String get removePlace => _t('Remove place', 'إزالة المكان');
  String get noPlacesAddedYet => _t('No places added yet', 'لم تُضف أماكن بعد');
  String get useSingleLocation =>
      _t('Use a single location instead', 'استخدم مكاناً واحداً بدلاً من ذلك');
  String get continueToPlaces =>
      _t('Continue to places', 'متابعة لاختيار الأماكن');
  String suggestedBy(String name) => _t('Suggested by $name', 'اقترحه $name');
  String placesCount(int count) {
    final c = n(count);
    return _t('$c places', '$c أماكن');
  }

  String get youVoted => _t('You voted', 'صوّتّ');
  String get createOuting => _t('Create an outing', 'إنشاء خروجة');
  String get funStartsHere => _t('The fun starts here', 'المتعة تبدأ هنا');
  String get saveDraft => _t('Save draft', 'حفظ المسودة');
  String stepOf(int current, int total) {
    final c = n(current);
    final t = n(total);
    return _t('$c of $t', '$c من $t');
  }

  String get theBasics => _t('The basics', 'الأساسيات');
  String get whatAreWeDoing => _t('What are we doing?', 'هنعمل إيه؟');
  String get addEssentials => _t(
    'Add the essentials now. Your group can vote on the details next.',
    'أضف الأساسيات الآن، وبعدها المجموعة تصوّت على التفاصيل.',
  );
  String get outingName => _t('Outing name', 'اسم الخروجة');
  String get defaultOutingName => _t('New outing', 'خروجة جديدة');
  String get confirmVenue => _t('Confirm venue', 'تأكيد المكان');
  String confirmVenuePrompt(String place) => _t(
    'Confirm $place and close place voting?',
    'هل تريد تأكيد $place وإغلاق التصويت على المكان؟',
  );
  String attendanceTally(String label, int count) => '$label (${n(count)})';
  String get olderChatMessages =>
      _t('Load older messages', 'تحميل الرسائل الأقدم');
  String get chatUnknownSender => _t('Former member', 'عضو سابق');
  String get you => _t('You', 'أنت');
  String get now => _t('Now', 'الآن');
  String get lookingUpLocation =>
      _t('Finding this place…', 'جارٍ التعرف على المكان…');
  String get shareStarted => _t('Opening share…', 'جارٍ فتح المشاركة…');
  String get pickAVibe => _t('Pick a vibe', 'اختر الجو');
  String get food => _t('Food', 'أكل');
  String get activity => _t('Activity', 'نشاط');
  String get outdoor => _t('Outdoor', 'في الخارج');
  String get movie => _t('Movie', 'سينما');
  String get inviteAGroup => _t('Invite a group', 'ادعُ مجموعة');
  String membersWillBeInvited(int count) {
    final c = n(count);
    return _t('$c members will be invited', 'سيتم دعوة $c أعضاء');
  }

  String get saturday => _t('Saturday', 'السبت');
  String get startsAt => _t('Starts at', 'تبدأ الساعة');
  String get letGroupVote =>
      _t('Let the group vote on the place', 'دع المجموعة تصوّت على المكان');
  String get addPlacesForVoting =>
      _t('Add places for voting', 'أضف أماكن للتصويت');
  String get outingHistory => _t('Outing history', 'سجل الخروجات');
  String get completedOuting => _t('Completed', 'مكتملة');
  String get cancelledOuting => _t('Cancelled', 'ملغاة');
  String get outingHistoryHint =>
      _t('Past and cancelled outings', 'الخروجات السابقة والملغاة');
  String get noOutingHistory =>
      _t('No outings in your history yet', 'لا توجد خروجات في سجلك بعد');
  String get placeVibes => _t('Filter by vibe', 'تصفية حسب الأجواء');
  String get yourLocation => _t('Your location', 'موقعك');
  String createOutingAt(String place) =>
      _t('Create an outing at $place', 'إنشاء خروجة في $place');
  String get addPlacesForVotingHint => digits(
    _t(
      'Select 2–5 places from the list or add pins from the map.',
      'اختر من 2 إلى 5 أماكن من القائمة أو أضف مواقع من الخريطة.',
    ),
  );
  String get everyoneCanSuggest => _t(
    'Everyone can suggest and vote before the deadline.',
    'يمكن للجميع الاقتراح والتصويت قبل الموعد.',
  );
  String get pickAtMostFivePlaces => digits(
    _t('You can pick up to 5 places', 'يمكنك اختيار 5 أماكن كحد أقصى'),
  );
  String placesSelectedMax(int count, int max) {
    final c = n(count);
    final m = n(max);
    return _t('$c of $m places selected', 'تم اختيار $c من $m أماكن');
  }

  String get chatClosed => _t('Chat is closed', 'المحادثة مغلقة');
  String get viewOuting => _t('View outing', 'عرض الخروجة');
  String get reply => _t('Reply', 'رد');
  String get markAsRead => _t('Mark as read', 'تحديد كمقروء');
  String get chatOffline => _t('Offline', 'غير متصل');
  String get deleteMessage => _t('Delete message', 'حذف الرسالة');
  String get messageDeleted => _t('Message deleted', 'تم حذف الرسالة');
  String get messageOptions => _t('Message options', 'خيارات الرسالة');
  String get messageEditWindow => _t(
    'Edit within one minute of sending.',
    'يمكن التعديل خلال دقيقة واحدة من الإرسال.',
  );
  String get messageEditExpired => _t(
    'The one-minute editing window has ended.',
    'انتهت مهلة تعديل الرسالة بعد دقيقة من إرسالها.',
  );
  String get editMessage => _t('Edit message', 'تعديل الرسالة');
  String get chatCompletionHint => _t(
    'This chat is read-only. Chat closes two hours after the outing starts, or when it is completed or cancelled.',
    'هذه المحادثة للقراءة فقط. تُغلق بعد ساعتين من بداية الخروجة أو عند اكتمالها أو إلغائها.',
  );
  String get sendMessage => _t('Send message', 'إرسال الرسالة');
  String get chatClosedHint => _t(
    'Chat closes 2 hours after the outing starts. You can still read past messages.',
    'تُغلق المحادثة بعد ساعتين من موعد الخروجة. يمكنك قراءة الرسائل السابقة.',
  );
  String get chatNeedsSuggestion => _t(
    'Chat opens after a place is suggested',
    'المحادثة تفتح بعد اقتراح مكان',
  );
  String get locationAfterVoting => _t(
    'Location will be revealed when voting ends',
    'سيُكشف المكان عند انتهاء التصويت',
  );
  String get imIn => _t("I'm In", 'أنا مشارك');
  String get notIn => _t('Not In', 'لن أحضر');
  String get maybe => _t('Maybe', 'ربما');
  String get stillNotVoted => _t('Still Not Voted', 'لم يصوّت بعد');
  String get letYallaDecide =>
      _t('Let Yalla 5roga Decide!', 'خلّي يلا خروج تقرر!');
  String get pickingWinner => _t('Picking a place…', 'جاري اختيار المكان…');
  String winnerIs(String place) => _t('Winner: $place', 'الفائز: $place');
  String get done => _t('Done', 'تم');
  String get attendanceUpdated => _t('Attendance updated.', 'تم تحديث الحضور.');
  String get attendanceClosed =>
      _t('Attendance voting is closed', 'تصويت الحضور مغلق');
  String get attendanceTitle => _t('Are you going?', 'هل ستحضر؟');
  String get contactsAccessTitle =>
      _t('Allow contacts access?', 'السماح بالوصول لجهات الاتصال؟');
  String get contactsAccessBody => _t(
    'Yalla 5roga uses your contacts to show names you already saved for group members. Your contacts stay on this device.',
    'يلا خروجة تستخدم جهات اتصالك لعرض الأسماء المحفوظة لأعضاء المجموعة. تبقى جهات الاتصال على جهازك فقط.',
  );
  String get contactsOpenSettingsBody => _t(
    'Contacts access is turned off. Open app settings and enable contacts to see saved names.',
    'إذن جهات الاتصال مغلق. افتح إعدادات التطبيق وفعّل جهات الاتصال لعرض الأسماء المحفوظة.',
  );
  String get allowContacts => _t('Allow', 'السماح');
  String get continueToLocation =>
      _t('Continue to location', 'متابعة لاختيار المكان');
  String get draftSaved => _t('Draft saved.', 'تم حفظ المسودة.');
  String get outingSaved => _t('Outing saved', 'تم حفظ الخروجة');
  String get outingRemoved =>
      _t('Removed from saved', 'تمت الإزالة من المحفوظات');
  String get draftRemoved => _t('Draft deleted', 'تم حذف المسودة');
  String get mySaved => _t('My saved', 'محفوظاتي');
  String get mySavedSubtitle => _t(
    'Reuse a saved outing as a new plan',
    'استخدم خروجة محفوظة كخطة جديدة',
  );
  String savedCount(int count) {
    final c = n(count);
    return _t('$c saved', '$c محفوظ');
  }

  String get noSavedOutings => _t(
    'No saved outings yet. Bookmark one to reuse it later.',
    'لا توجد خروجات محفوظة. احفظ واحدة لتعيد استخدامها لاحقاً.',
  );
  String get drafts => _t('Drafts', 'المسودات');
  String get noDrafts => _t(
    'No drafts yet. Save a plan from the review step.',
    'لا توجد مسودات. احفظ خطة من خطوة المراجعة.',
  );
  String get specialEvent => _t('Special event', 'مناسبة خاصة');
  String get specialEventHint => _t(
    'Pick the occasion, then invite people from your groups.',
    'اختر المناسبة ثم ادعُ أشخاصاً من مجموعاتك.',
  );
  String get regularOuting => _t('Outing', 'خروجة');
  String get celebration => _t('Celebration', 'احتفال');
  String get otherOccasion => _t('Other occasion', 'مناسبة أخرى');
  String get eventGroupOptional => _t('Group (optional)', 'المجموعة (اختياري)');
  String get independentEvent =>
      _t('No group · invite your guests', 'بدون مجموعة · ادعُ ضيوفك');
  String get futureEventRequired =>
      _t('Choose a future date and time', 'اختار تاريخ ووقت في المستقبل');
  String get kilometersShort => _t('km', 'كم');
  String get birthday => _t('Birthday', 'عيد ميلاد');
  String get wedding => _t('Wedding', 'فرح');
  String get eventName => _t('Event name', 'اسم المناسبة');
  String get invitePeopleHint =>
      _t('Choose people from your groups', 'اختر أشخاصاً من مجموعاتك');
  String get selectAll => _t('Select all', 'اختيار الكل');
  String get clearSelection => _t('Clear', 'مسح');
  String guestsInvited(int count) {
    final c = n(count);
    return _t('$c guests invited', 'تمت دعوة $c ضيوف');
  }

  /// Summary under the invite button on create special event.
  String youInvitedPeopleToEvent(int count, String occasionLabel) {
    final c = n(count);
    return _t(
      'You invited $c people to your $occasionLabel',
      'لقد دعوت $c أشخاص إلى $occasionLabel',
    );
  }

  String get guestsRequired =>
      _t('Please invite at least one person', 'ادعُ شخصاً واحداً على الأقل');
  String get searchPlace => _t('Search for a place', 'ابحث عن مكان');
  String get searchPlaceHint =>
      _t('Café, park, street…', 'كافيه، حديقة، شارع…');
  String get noPlaceResults => _t('No places found', 'لا توجد أماكن');
  String get currentLocation =>
      _t('Use current location', 'استخدم موقعي الحالي');
  String get locationPermissionDenied => _t(
    'Location permission is needed to pin where you are',
    'نحتاج إذن الموقع لتحديد مكانك',
  );
  String get locationDisabled => _t(
    'Turn on location services to use your current location.',
    'فعّل خدمات الموقع لاستخدام موقعك الحالي.',
  );
  String get locationServices => _t('Location services', 'خدمات الموقع');
  String get phonePermissions => _t('App permissions', 'أذونات التطبيق');
  String get managePhonePermissions => _t(
    'Manage location, notifications, contacts and camera access in phone settings.',
    'تحكّم في أذونات الموقع والإشعارات وجهات الاتصال والكاميرا من إعدادات الهاتف.',
  );
  String get cameraPermissionNeeded => _t(
    'Allow camera access in settings to take a photo.',
    'اسمح باستخدام الكاميرا من الإعدادات لالتقاط صورة.',
  );
  String get photoPermissionNeeded => _t(
    'Allow photo access in settings to choose a picture.',
    'اسمح بالوصول إلى الصور من الإعدادات لاختيار صورة.',
  );
  String get settingsUnavailable => _t(
    'Could not open settings. Open Settings on your phone to change access.',
    'تعذّر فتح الإعدادات. افتح إعدادات الهاتف لتغيير الأذونات.',
  );
  String get couldNotGetLocation =>
      _t('Could not get your current location', 'تعذّر تحديد موقعك الحالي');
  String get locationAccessTitle =>
      _t('Allow location access?', 'السماح بالوصول للموقع؟');
  String get locationAccessBody => _t(
    'Yalla 5roga uses your location to pin where you are on the map when you pick a place.',
    'يلا خروجة تستخدم موقعك لتحديد مكانك على الخريطة عند اختيار المكان.',
  );
  String get allow => _t('Allow', 'السماح');
  String get allowLocation => _t('Allow', 'السماح');
  String get notNow => _t('Not now', 'ليس الآن');
  String get openAppSettings => _t('Open settings', 'فتح الإعدادات');
  String get permissionNeededTitle => _t('Permission required', 'إذن مطلوب');
  String get notificationAccessTitle =>
      _t('Allow notifications?', 'السماح بالإشعارات؟');
  String get notificationAccessBody => _t(
    'Yalla 5roga sends updates about outings, votes, and group activity. Allow notifications so you don’t miss anything.',
    'يلا خروجة ترسل تحديثات عن الخروجات والتصويت ونشاط المجموعات. اسمح بالإشعارات حتى لا يفوتك شيء.',
  );
  String get locationOpenSettingsBody => _t(
    'Location access is turned off. Open app settings and enable location to pin where you are.',
    'إذن الموقع مغلق. افتح إعدادات التطبيق وفعّل الموقع لتحديد مكانك.',
  );
  String get useSavedOuting => _t('Use this outing', 'استخدم هذه الخروجة');
  String get whoIsGoing => _t("Who's going", 'من سيذهب');
  String votedFor(String place) => _t('Voted for $place', 'صوّت لـ $place');
  String get votedGoing => _t('Going', 'سيذهب');
  String get notVotedYet => _t('Not voted yet', 'لم يصوّت بعد');
  // Prefer stillNotVoted / imIn / notIn for attendance UI.
  String get openingChat => _t('Opening outing chat', 'فتح محادثة الخروجة');
  String get voteUpdated => _t('Vote saved.', 'تم حفظ التصويت.');
  String get chooseLocationNext =>
      _t('Great! Let’s choose the location', 'رائع! لنختار المكان الآن');
  String get outingChat => _t('Outing chat', 'محادثة الخروجة');
  String chatTypingSingle(String name) =>
      _t('$name is typing...', '$name يكتب الآن...');
  String chatTypingDouble(String first, String second) =>
      _t('$first and $second are typing...', '$first و$second يكتبان الآن...');
  String get chatTypingSeveral =>
      _t('Several people are typing...', 'عدة أشخاص يكتبون الآن...');
  String get comingSoonFeature =>
      _t('Coming Soon feature', 'ميزة قادمة قريباً');
  String get writeMessage => _t('Write a message', 'اكتب رسالة');
  String get mentionSomeone => _t('Mention someone', 'أشّر على شخص');
  String get mentionSearchHint =>
      _t('Search participants...', 'ابحث عن مشارك...');
  String get mentionLoadingParticipants =>
      _t('Loading participants...', 'جارٍ تحميل المشاركين...');
  String get mentionParticipantsError =>
      _t('Could not load participants.', 'تعذّر تحميل المشاركين.');
  String get mentionNoMatches =>
      _t('No matching participants', 'لا يوجد مشاركون مطابقون');
  String get mentionEmptyParticipants => _t(
    'No other participants to mention',
    'لا يوجد مشاركون آخرون للإشارة إليهم',
  );
  String get mentionCloseMenu =>
      _t('Close mention menu', 'إغلاق قائمة الإشارة');
  String get mentionAll =>
      _t('Mention everyone in the group', 'أشّر على كل أعضاء المجموعة');
  String get mentionAllLabel => _t('@all', '@all');
  String get noMembersToMention =>
      _t('No group members to mention', 'لا يوجد أعضاء للإشارة إليهم');
  String get chooseLocation => _t('Choose a location', 'اختر المكان');
  String get pickAPlace => _t('Where should we meet?', 'هنتقابل فين؟');
  String get locationHint =>
      _t('Pick a custom place on the map', 'اختر مكاناً خاصاً من الخريطة');
  String get customPlace => _t('Custom place', 'مكان خاص');
  String get continueToReview => _t('Continue to review', 'متابعة للمراجعة');
  String get reviewOuting => _t('Review & create', 'مراجعة وإنشاء');
  String get almostThere => _t(
    'Check the plan, then publish it to the group.',
    'راجع الخطة ثم انشرها للمجموعة.',
  );
  String get createAndGo => _t('Create outing', 'إنشاء الخروجة');
  String get outingCreated =>
      _t('Outing created successfully.', 'تم إنشاء الخروجة بنجاح.');
  String get changesSaved => _t('Changes saved.', 'تم حفظ التغييرات.');
  String get messageSent => _t('Message sent.', 'تم إرسال الرسالة.');
  String get invitationReady =>
      _t('Invitation ready to send.', 'الدعوة جاهزة للإرسال.');
  String get invitationQueued =>
      _t('Invitation queued.', 'تمت جدولة الدعوة للإرسال.');
  String get invitationSent => _t('Invitation sent.', 'تم إرسال الدعوة.');
  String get photoRequired =>
      _t('Please upload an outing photo', 'ارفع صورة للخروجة');
  String get nameRequired => _t('Please add an outing name', 'أضف اسم الخروجة');
  String get locationRequired => _t('Please choose a location', 'اختر مكاناً');
  String get mapManagePlaces =>
      _t('Manage places on map', 'إدارة الأماكن على الخريطة');
  String get discoverExpandPlaces => _t('Expand places', 'توسيع الأماكن');
  String get discoverCollapsePlaces => _t('Collapse places', 'طي الأماكن');
  String get mapAppearance => _t('Map appearance', 'مظهر الخريطة');
  String get mapFollowTheme => _t('Follow app theme', 'اتباع مظهر التطبيق');
  String get mapDay => _t('Day map', 'خريطة نهارية');
  String get mapNight => _t('Night map', 'خريطة ليلية');
  String get mapResetNorth => _t('Point map north', 'توجيه الخريطة شمالاً');
  String get discoverViewDetails => _t('View details', 'عرض التفاصيل');
  String get discoverSearchHint => _t('Search places...', 'ابحث عن مكان...');
  String get discoverCategory => _t('Category', 'التصنيف');
  String get discoverRating => _t('Rating', 'التقييم');
  String get discoverBudget => _t('Budget', 'الميزانية');
  String get discoverBrand => _t('Brand', 'العلامة التجارية');
  String get discoverLocation => _t('Location', 'الموقع');
  String get discoverAnyRating => _t('Any rating', 'أي تقييم');
  String discoverExactRating(String rating) =>
      _t('$rating stars', '$rating نجوم');
  String get discoverAnyBudget => _t('Any budget', 'أي ميزانية');
  String discoverBudgetTier(String id) => switch (id) {
    'low' => _t('Low budget', 'ميزانية منخفضة'),
    'high' => _t('High budget', 'ميزانية مرتفعة'),
    _ => _t('Medium budget', 'ميزانية متوسطة'),
  };
  String get discoverAnyDistance => _t('Any distance', 'أي مسافة');
  String discoverFilterValue(String label, String value) =>
      _t('$label: $value', '$label: $value');
  String get discoverSearchOptions => _t('Search options', 'ابحث في الخيارات');
  String get discoverSearchLocations => _t('Search locations', 'ابحث عن موقع');
  String get discoverNoFilterOptions =>
      _t('No matching options', 'لا توجد خيارات مطابقة');
  String get discoverFilterOptionsUnavailable =>
      _t('No downloaded options yet', 'لم يتم تنزيل الخيارات بعد');
  String get discoverCatalogLoading =>
      _t('Looking for places…', 'جاري البحث عن أماكن…');
  String get discoverCatalogUpdating =>
      _t('Updating the place catalog…', 'جاري تحديث دليل الأماكن…');
  String get discoverCatalogDownloading =>
      _t('Downloading places…', 'جاري تنزيل الأماكن…');
  String get discoverCatalogPreparing => _t(
    'Preparing places for offline use…',
    'جاري تجهيز الأماكن للاستخدام دون إنترنت…',
  );
  String get discoverCatalogIndexing =>
      _t('Preparing offline search…', 'جاري تجهيز البحث دون إنترنت…');
  String get offlinePlaces => _t('Offline places', 'الأماكن بدون إنترنت');
  String get nearbyStorageLimited => _t(
    'Offline coverage is limited. Some nearby or past outing places were left out. Search online for more.',
    'التغطية بدون إنترنت محدودة. لم تُحفظ كل الأماكن القريبة أو أماكن الخروجات السابقة. ابحث بالإنترنت لعرض المزيد.',
  );
  String get nearbyStorageHint => _t(
    'Discover saves places near your location and from past outings. Dense areas may have limited coverage. Photos and map tiles are separate.',
    'يحفظ استكشف الأماكن القريبة من موقعك وأماكن الخروجات السابقة. قد تكون التغطية محدودة في المناطق المزدحمة. الصور والخرائط منفصلة.',
  );
  String get offlinePlacesHint => _t(
    'Choose governorates for offline search in Discover and the place picker. Map tiles and photos are separate.',
    'اختر المحافظات للبحث بدون إنترنت في استكشف وعند اختيار مكان. الخرائط والصور منفصلة.',
  );
  String offlineStorage(int bytes) => _t(
    'Local catalog uses ${_catalogSize(bytes)}. Removed space can be reused.',
    'يستخدم الدليل المحلي ${_catalogSize(bytes)}. يمكن إعادة استخدام المساحة بعد الحذف.',
  );
  String get offlineNationwide => _t('All governorates', 'كل المحافظات');
  String get offlineInstalled => _t('Downloaded', 'تم التنزيل');
  String get offlineSuggested =>
      _t('From your Discover filter', 'حسب اختيارك في استكشف');
  String get offlineDownload => _t('Download', 'تنزيل');
  String get offlineRemove => _t('Remove download', 'حذف التنزيل');
  String offlineConfirm(String name) => _t(
    'Remove “$name” from offline search? Your saved places and private pins will stay.',
    'حذف «$name» من البحث بدون إنترنت؟ ستبقى الأماكن المحفوظة والعلامات الخاصة بك.',
  );
  String offlinePlaceCount(int count) =>
      _t('${n(count)} places', '${n(count)} مكان');
  String get offlineUnavailable => _t(
    'Regional downloads are unavailable. Check your connection and try again.',
    'تنزيل المحافظات غير متاح. تحقق من اتصالك وحاول مرة أخرى.',
  );
  String get catalogStatusTitle => _t('Place catalog', 'دليل الأماكن');
  String get catalogPreparingDownload => _t(
    'Preparing Discover for first use…',
    'جاري تجهيز الاستكشاف لأول استخدام…',
  );
  String get catalogResuming =>
      _t('Resuming download…', 'جاري استئناف التنزيل…');
  String get catalogDownloaded => _t('Download complete', 'تم التنزيل');
  String get catalogVerifying =>
      _t('Verifying the catalog…', 'جاري التحقق من دليل الأماكن…');
  String get catalogDecompressing =>
      _t('Extracting the catalog…', 'جاري فك ضغط دليل الأماكن…');
  String get catalogInstalling =>
      _t('Installing local place data…', 'جاري تثبيت بيانات الأماكن…');
  String get catalogValidating =>
      _t('Checking the local catalog…', 'جاري فحص دليل الأماكن على الجهاز…');
  String get catalogActivating =>
      _t('Making Discover available…', 'جاري إتاحة الاستكشاف…');
  String get catalogApplyingDelta =>
      _t('Applying place updates…', 'جاري تطبيق تحديثات الأماكن…');
  String get catalogWaiting =>
      _t('Waiting for an internet connection', 'في انتظار الاتصال بالإنترنت');
  String get catalogPaused => _t('Download paused', 'تم إيقاف التنزيل مؤقتًا');
  String get catalogFailed => _t(
    'Could not prepare Discover. You can retry.',
    'تعذّر تجهيز الاستكشاف. يمكنك المحاولة مرة أخرى.',
  );
  String get catalogInsufficientStorage => _t(
    'Free up device storage, then retry.',
    'وفّر مساحة على الجهاز وحاول مرة أخرى.',
  );
  String get catalogReady => _t(
    'Discover is ready. Explore places and search offline.',
    'الاستكشاف جاهز. يمكنك تصفح الأماكن والبحث دون إنترنت.',
  );
  String get catalogOpenApp => _t('Open app', 'افتح التطبيق');
  String get catalogPause => _t('Pause', 'إيقاف مؤقت');
  String get catalogResume => _t('Resume', 'استئناف');
  String catalogTransferred(int bytes, int? total) {
    final size = _catalogSize(bytes);
    return total == null ? size : '$size / ${_catalogSize(total)}';
  }

  String _catalogSize(int bytes) {
    if (bytes >= 1024 * 1024) {
      final size = NumberFormat(
        '0.0',
        locale.languageCode,
      ).format(bytes / (1024 * 1024));
      return _t('$size MiB', '$size م.ب');
    }
    final size = n((bytes / 1024).floor());
    return _t('$size KiB', '$size ك.ب');
  }

  String catalogTimeRemaining(Duration duration) {
    final seconds = duration.inSeconds;
    if (seconds < 60) {
      return _t('About ${n(seconds)} sec left', 'متبقي حوالي ${n(seconds)} ث');
    }
    final minutes = n((seconds / 60).ceil());
    return _t('About $minutes min left', 'متبقي حوالي $minutes د');
  }

  String get discoverCatalogPartial => _t(
    'Showing some matches. Zoom in or refine your search.',
    'نعرض بعض النتائج. قرّب الخريطة أو حدّد بحثك.',
  );
  String get discoverCatalogOffline =>
      _t('Offline · Downloaded places', 'بدون إنترنت · الأماكن المُنزّلة');
  String get discoverCatalogOfflinePartial =>
      _t('Offline · Saved places only', 'بدون إنترنت · الأماكن المحفوظة فقط.');
  String get discoverCatalogOfflineEmpty =>
      _t('Offline · No matching places', 'بدون إنترنت · لا توجد أماكن مطابقة');
  String get discoverCatalogOfflineUnavailable => _t(
    'Offline · The place catalog hasn’t downloaded yet.',
    'بدون إنترنت · لم يُنزّل دليل الأماكن بعد.',
  );
  String get discoverCatalogOfflineRatingUnavailable => _t(
    'Offline · Top Rated needs community ratings.',
    'بدون إنترنت · الترتيب حسب التقييم يحتاج إلى تقييمات المجتمع.',
  );
  String get discoverCatalogNoResults =>
      _t('No matching places', 'لا توجد أماكن مطابقة');
  String get discoverCatalogLookupFailed =>
      _t('Could not load places.', 'تعذّر تحميل الأماكن.');
  String get mapSearchHint => _t('Search places', 'ابحث عن مكان');
  String get mapPinHint => _t(
    'Move the map or tap to place the pin.',
    'حرّك الخريطة أو اضغط عليها لتحديد الموقع.',
  );
  String get mapUseCenter => _t('Use map center', 'استخدم مركز الخريطة');
  String get mapNoResults => _t(
    'No matching places. Try another search or pick on the map.',
    'لا توجد أماكن مطابقة. جرّب البحث مرة أخرى أو اختر من الخريطة.',
  );
  String get mapLookupFailed => _t(
    'Place lookup is unavailable. You can still name a pin or use a catalog place.',
    'البحث عن الأماكن غير متاح الآن. يمكنك تسمية الموقع أو اختيار مكان من القائمة.',
  );
  String get mapAlreadySelected =>
      _t('This place is already selected.', 'هذا المكان محدد بالفعل.');
  String get mapAddPlace => _t('Add this place', 'أضف هذا المكان');
  String get mapUsePlaces =>
      _t('Use selected places', 'استخدم الأماكن المحددة');
  String get mapMoveUp => _t('Move up', 'انقل لأعلى');
  String get mapMoveDown => _t('Move down', 'انقل لأسفل');
  String get mapRemovePlace => _t('Remove place', 'احذف المكان');
  String mapSelectedPlace(String name) =>
      _t('Selected place: $name', 'المكان المحدد: $name');
  String mapEditPlace(String name) => _t('Options for $name', 'خيارات $name');

  String get pickLocation => _t('Pick location', 'تحديد الموقع');
  String get pickOnMap =>
      _t('Pick this place on the map', 'حدّد المكان على الخريطة');
  String get locationPinned => _t('Location set', 'تم تحديد الموقع');
  String get changeMapLocation =>
      _t('Tap to change the pin', 'اضغط لتغيير العلامة');
  String get pickLocationRequired => _t(
    'Please pin this new place on the map',
    'حدّد المكان الجديد على الخريطة',
  );
  String get tapToPin =>
      _t('Tap the map to drop a pin', 'اضغط على الخريطة لوضع العلامة');
  String get confirmLocation => _t('Confirm location', 'تأكيد الموقع');
  String get groupRequired => _t('Please choose a group', 'اختر مجموعة');
  String hoursLeft(int hours) {
    final h = n(hours);
    return _t('${h}h left', 'متبقي $h س');
  }

  String goingCount(int count) {
    final c = n(count);
    return _t('$c going', '$c مشاركون');
  }

  // --- Notifications ---
  String get notifications => _t('Notifications', 'الإشعارات');
  String get loadingPreferences =>
      _t('Loading preferences', 'جارٍ تحميل التفضيلات');
  String get notificationMaster => _t('Push notifications', 'إشعارات الدفع');
  String get notificationMasterHint => _t(
    'Turn off to mute optional push notifications. Your inbox stays available.',
    'أوقفها لكتم الإشعارات الاختيارية. صندوق الوارد يظل متاحاً.',
  );
  String get notificationCategories =>
      _t('Notification types', 'أنواع الإشعارات');
  String get notificationMessages => _t('Messages', 'الرسائل');
  String get notificationGroupUpdates =>
      _t('Group updates', 'تحديثات المجموعات');
  String get notificationOutings => _t('Outings', 'الخروجات');
  String get notificationVoting => _t('Voting', 'التصويت');
  String get notificationInvitations => _t('Invitations', 'الدعوات');
  String get notificationSmartMeetup => _t('Smart Meetup', 'المقابلة الذكية');
  String get notificationDepartureHint => _t(
    'Timing for the reminder that tells you when to leave.',
    'توقيت التذكير الذي يخبرك بوقت التحرك.',
  );
  String get notificationSystemDenied => _t(
    'Notifications are blocked for this app in system settings.',
    'الإشعارات محظورة لهذا التطبيق من إعدادات الجهاز.',
  );
  String get notificationMutedByMaster => _t(
    'Muted while push notifications are off. Your choices are saved.',
    'مكتومة أثناء إيقاف إشعارات الدفع. اختياراتك محفوظة.',
  );
  String unreadUpdates(int count) {
    final c = n(count);
    return _t('$c unread updates', '$c إشعارات غير مقروءة');
  }

  String unreadNotifications(int count) => _t(
    count == 1 ? '1 unread notification' : '${n(count)} unread notifications',
    switch (count) {
      0 => 'لا توجد إشعارات غير مقروءة',
      1 => 'إشعار واحد غير مقروء',
      2 => 'إشعاران غير مقروءين',
      _ when count % 100 >= 3 && count % 100 <= 10 =>
        '${n(count)} إشعارات غير مقروءة',
      _ => '${n(count)} إشعار غير مقروء',
    },
  );

  String moreNotificationMessages(int count) => _t(
    '+${n(count)} more ${count == 1 ? 'message' : 'messages'}',
    switch (count) {
      1 => '+${n(count)} رسالة أخرى',
      2 => '+${n(count)} رسالتان أخريان',
      _ when count % 100 >= 3 && count % 100 <= 10 => '+${n(count)} رسائل أخرى',
      _ => '+${n(count)} رسالة أخرى',
    },
  );

  String get showFewerNotificationMessages =>
      _t('Show fewer messages', 'عرض رسائل أقل');

  String get markAllRead => _t('mark all as read', 'تحديد الكل كمقروء');
  String get allRead => _t('All read', 'تمت القراءة');
  String get unread => _t('Unread', 'غير المقروءة');
  String get earlier => _t('Earlier', 'سابقاً');
  String get allNotificationsRead =>
      _t('All notifications marked as read', 'تم تعليم كل الإشعارات كمقروءة');
  String get pushNotificationsReady => _t(
    'Push notifications are ready on this device',
    'إشعارات الدفع جاهزة على هذا الجهاز',
  );
  String get pushPermissionDenied => _t(
    'Notifications are turned off. Enable them in settings to get outing updates.',
    'الإشعارات مغلقة. فعّلها من الإعدادات لاستلام تحديثات الخروجات.',
  );
  String get pushTokenUnavailable => _t(
    'Could not get a push token right now. Try again later.',
    'تعذّر الحصول على رمز الإشعارات الآن. حاول لاحقاً.',
  );
  String get pushOpenFailed =>
      _t('Could not open that notification', 'تعذّر فتح هذا الإشعار');

  // --- Profile ---
  String get yourSpace => _t('Your space', 'مساحتك');
  String get profile => _t('Profile', 'الملف الشخصي');
  String get outingsStat => _t('Outings', 'الخروجات');
  String get groupsStat => _t('Groups', 'المجموعات');
  String get showUp => _t('Show-up', 'الحضور');
  String get about => _t('About', 'حول');
  String get activityTab => _t('Activity', 'النشاط');
  String get personalDetails => _t('Personal details', 'البيانات الشخصية');
  String get accountSettings => _t('Account setting', 'إعدادات الحساب');
  String get language => _t('Language', 'اللغة');
  String get support => _t('Support', 'الدعم');
  String get helpAndFaq => _t('Help & FAQ', 'المساعدة والأسئلة');
  String get contactUs => _t('Contact Us', 'تواصل معنا');
  String get generalSupport => _t('General support', 'دعم عام');
  String get bugReport => _t('Bug report', 'الإبلاغ عن مشكلة تقنية');
  String get featureSuggestion => _t('Feature suggestion', 'اقتراح ميزة');
  String get privacyAndSafety => _t('Privacy and safety', 'الخصوصية والأمان');
  String get accountAndDataDeletion =>
      _t('Account and data deletion', 'حذف الحساب والبيانات');
  String get contactSupport => _t('Contact support', 'تواصل مع الدعم');
  String get supportCategory => _t('Support category', 'فئة الدعم');
  String get supportSubject => _t('Subject', 'الموضوع');
  String get supportMessage => _t('Message', 'الرسالة');
  String get supportMessageRequired => _t('Enter a message.', 'اكتب رسالتك.');
  String get openEmailApp => _t('Open email app', 'افتح تطبيق البريد');
  String get noEmailApp => _t(
    'An email app couldn’t be opened. You can copy the address and use it in your email service.',
    'تعذّر فتح تطبيق البريد. يمكنك نسخ العنوان واستخدامه في خدمة البريد الخاصة بك.',
  );
  String get copyEmailAddress => _t('Copy email address', 'انسخ عنوان البريد');
  String get emailAddressCopied =>
      _t('Email address copied.', 'تم نسخ عنوان البريد.');
  String get aboutYalla5roga => _t('About Yalla 5roga', 'عن يلا خروجة');
  String get privacyPolicy => _t('Privacy Policy', 'سياسة الخصوصية');
  String get termsAndConditions => _t('Terms & Conditions', 'الشروط والأحكام');
  String get developer => _t('Developer', 'المطوّر');
  String get faqCreateOuting =>
      _t('How do I create an outing?', 'إزاي أعمل خروجة؟');
  String get faqCreateOutingAnswer => _t(
    'Open Outings or a group, tap Plan or Create outing, then add a photo, place, date, and invite your group.',
    'افتح الخروجات أو مجموعة، اضغط خطّط أو إنشاء خروجة، ثم أضف صورة ومكان وتاريخ وادعُ مجموعتك.',
  );
  String get faqGroups => _t('How do groups work?', 'المجموعات بتشتغل إزاي؟');
  String get faqGroupsAnswer => _t(
    'Create a group, add people by phone, then plan outings together and vote on the details.',
    'أنشئ مجموعة، أضف الناس برقم الهاتف، ثم خططوا الخروجات مع بعض وصوّتوا على التفاصيل.',
  );
  String get faqInvite => _t('How do I invite friends?', 'إزاي أدعو أصحابي؟');
  String get faqInviteAnswer => _t(
    'From a group, tap Add people and enter an Egyptian phone number. They will be invited to that group.',
    'من صفحة المجموعة اضغط إضافة أشخاص وأدخل رقم هاتف مصري. هيتضافوا للمجموعة.',
  );
  String get aboutAppBody => _t(
    'Yalla 5roga helps friends plan real outings. Create a group, vote on the place and time, and make the plan actually happen.',
    'يلا خروجة بتساعد الأصحاب يخططوا خروجات بجد. كوّنوا مجموعة، صوّتوا على المكان والوقت، وخلّوا الخطة تحصل.',
  );
  String get privacyPolicyBody => _t(
    'We store your name, phone number, and the photos you choose to upload so you can sign in and plan outings with your groups. We do not sell your personal data. You can delete your account from Profile at any time.',
    'بنحفظ اسمك ورقم هاتفك والصور اللي ترفعها عشان تسجّل وتخطط الخروجات مع مجموعاتك. مش بنبيع بياناتك. تقدر تحذف حسابك من الملف الشخصي في أي وقت.',
  );
  String get termsBody => _t(
    'By using Yalla 5roga you agree to use the app respectfully, invite only people you know, and keep group chats and photos appropriate. Plans and votes are for coordinating outings, not for commercial spam.',
    'باستخدام يلا خروجة بتوافق تستخدم التطبيق باحترام، وتدعو ناس تعرفهم، وتحافظ على المحادثات والصور بشكل لائق. الخطط والتصويت للتنسيق على الخروجات مش للإعلانات.',
  );
  String get memberSince => _t('Member since', 'عضو منذ');
  String get verified => _t('Verified', 'موثّق');
  String get verifyPhoneNumber => _t('Verify phone number', 'تأكيد رقم الهاتف');
  String get verifyPhoneChip => _t('Verify phone', 'وثّق الرقم');
  String get deleteOuting => _t('Delete outing', 'حذف الخروجة');
  String get deleteOutingTitle => _t('Delete this outing?', 'حذف هذه الخروجة؟');
  String get deleteOutingBody => _t(
    'This permanently removes the outing for everyone.',
    'سيتم حذف الخروجة نهائياً للجميع.',
  );
  String get outingDeleted => _t('Outing deleted.', 'تم حذف الخروجة.');
  String get findNearbyPlaces =>
      _t('Find places near me', 'ابحث عن أماكن قريبة مني');
  String get nearbyLocationHint => _t(
    'Use your current location to see the closest places.',
    'استخدم موقعك الحالي لعرض أقرب الأماكن.',
  );
  String distanceInKm(double distance) {
    final amount = digits(distance.toStringAsFixed(1));
    return _t('$amount km', '$amount كم');
  }

  String get noNearbyPlaces => _t(
    'No nearby places match this filter.',
    'لا توجد أماكن قريبة تطابق هذا التصنيف.',
  );
  String get notVerified => _t('Not verified', 'غير موثّق');
  String get preferences => _t('Preferences', 'التفضيلات');
  String get pushNotifications => _t('Push notifications', 'الإشعارات');
  String get votesPlansReminders =>
      _t('Votes, plans, reminders', 'التصويتات والخطط والتذكيرات');
  String get locationSuggestions =>
      _t('Location suggestions', 'اقتراحات الأماكن');
  String get betterNearby =>
      _t('Better nearby recommendations', 'اقتراحات أفضل بالقرب منك');
  String get appTheme => _t('Theme', 'المظهر');
  String get deviceDefault => _t('Device default', 'إعداد الجهاز');
  String get lightTheme => _t('Light', 'فاتح');
  String get darkTheme => _t('Dark', 'داكن');
  String switchAppLanguage(String language) =>
      _t('Switch to $language', 'التبديل إلى $language');
  String get appLanguage => _t('App language', 'لغة التطبيق');
  String get englishUS => _t('English (US)', 'الإنجليزية (US)');
  String get themeChanged => _t('Theme updated', 'تم تحديث المظهر');
  String get languageChanged => _t('Language updated', 'تم تحديث اللغة');
  String get logOut => _t('Log out', 'تسجيل الخروج');
  String get signedOut => _t('Signed out safely', 'تم تسجيل الخروج بأمان');
  String get editProfile => _t('Edit profile', 'تعديل الملف');
  String get profileSettings => _t('Profile settings', 'إعدادات الملف');
  String get contactDetails => _t('Contact details', 'بيانات التواصل');
  String get securityDetails =>
      _t('Sign-in & security', 'تسجيل الدخول والأمان');
  String get changePhoto => _t('Change photo', 'تغيير الصورة');
  String get currentPassword => _t('Current password', 'كلمة المرور الحالية');
  String get newPassword => _t('New password', 'كلمة المرور الجديدة');
  String get confirmNewPassword =>
      _t('Confirm new password', 'تأكيد كلمة المرور الجديدة');
  String get passwordsDoNotMatch =>
      _t('Passwords do not match', 'كلمتا المرور غير متطابقتين');
  String get emailChangeSent => _t(
    'Check your new email and confirm the change',
    'تحقق من بريدك الجديد وأكّد التغيير',
  );
  String get passwordUpdated => _t('Password updated', 'تم تحديث كلمة المرور');
  String get phoneVerified =>
      _t('Phone number verified', 'تم التحقق من رقم الهاتف');
  String get phoneUpdated => _t('Phone number updated', 'تم تحديث رقم الهاتف');
  String get verifyNewPhoneFirst => _t(
    'Verify the new phone number with the code we send you',
    'تحقق من رقم الهاتف الجديد برمز التحقق',
  );
  String get verifyNewPhoneHint => _t(
    'We’ll send a one-time code to confirm this number.',
    'سنرسل رمزاً لمرة واحدة لتأكيد هذا الرقم.',
  );
  String get socialAccountHint => _t(
    'Signed in with Google or Apple — email and password are managed by that provider.',
    'سجّلت الدخول عبر Google أو Apple — البريد وكلمة المرور يديرهما مزوّد الحساب.',
  );
  String get logoutConfirmTitle => _t('Log out?', 'تسجيل الخروج؟');
  String get logoutConfirmBody => _t(
    'You can sign back in anytime with your email or social account.',
    'يمكنك العودة في أي وقت ببريدك أو حساب التواصل الاجتماعي.',
  );
  String get changeProfileImage =>
      _t('Choose a profile photo', 'اختر صورة الملف');
  String get saveChanges => _t('Save changes', 'حفظ التغييرات');
  String get profileUpdated => _t('Changes saved.', 'تم حفظ التغييرات.');
  String get requiresRecentLogin => _t(
    'Please sign in again to change this info',
    'سجّل الدخول مرة أخرى لتغيير هذه البيانات',
  );
  String get deleteAccount => _t('Delete account', 'حذف الحساب');
  String get deleteAccountTitle => _t('Delete account?', 'حذف الحساب؟');
  String get deleteAccountBody => _t(
    'This permanently removes your profile, saved locations, feedback and messages. Your scheduled outings are cancelled. Shared history and records needed to prevent account reuse may remain. You will be signed out. This cannot be undone.',
    'هيتم حذف ملفك وأماكنك المحفوظة وملاحظاتك ورسائلك نهائيًا وإلغاء خروجاتك المجدولة. ممكن يفضل جزء من السجل المشترك وسجلات منع إعادة استخدام الحساب. هتخرج من حسابك ومش هتقدر تتراجع.',
  );
  String get accountDeleted => _t('Account deleted', 'تم حذف الحساب');
  String get accountDeletionAccepted => _t(
    'Account deletion started. You’ve been signed out.',
    'بدأ حذف الحساب وتم تسجيل خروجك.',
  );
  String get accountDeletionInProgress => _t(
    'Your previous account is still being deleted. Try registering again later.',
    'جارٍ حذف حسابك السابق. حاول التسجيل مرة أخرى لاحقًا.',
  );
  String get accountDeletionReauth => _t(
    'Confirm your password or verify your phone to delete your account.',
    'أكّد كلمة المرور أو تحقّق من رقم هاتفك لحذف حسابك.',
  );
  String get signupPhoneUnavailable => _t(
    'This phone can’t be used to register right now. If you recently deleted an account, try again later.',
    'لا يمكن التسجيل بهذا الرقم الآن. إذا حذفت حسابًا مؤخرًا، حاول مرة أخرى لاحقًا.',
  );
  String get aboutDeveloper => _t('About Developer', 'عن المطوّر');
  String get developerName => _t('Mohamed Mohamed Salah', 'محمد محمد صلاح');
  String get developerRole => _t('CREATOR & DEVELOPER', 'صاحب الفكرة والمطوّر');
  String get developerTitle => _t('Software Engineer', 'مهندس برمجيات');
  String get developerLocation => _t('Egypt 🇪🇬', 'مصر 🇪🇬');
  String get developerAboutHeading => _t('About Me', 'نبذة عنّي');
  String get developerAboutBody => _t(
    "I'm a software engineer passionate about creating meaningful digital experiences that simplify everyday life. I created Yalla 5roga to bring people closer together, make planning easier, and help friends create unforgettable memories.",
    'أنا مهندس برمجيات شغوف بابتكار تجارب رقمية هادفة تُسهّل الحياة اليومية. أنشأت يلا خروجة لأقرّب الناس من بعضهم، وأسهّل التخطيط، وأساعد الأصدقاء على صنع ذكريات لا تُنسى.',
  );
  String get developerStoryHeading =>
      _t('From an Idea to an Experience', 'من فكرة إلى تجربة');
  String get developerStoryBody => _t(
    "Great memories shouldn't require complicated planning. Yalla 5roga was created with a simple vision: bring friends together, make discovering new places easier, and turn every outing into something worth remembering.",
    'الذكريات الجميلة لا تحتاج إلى تخطيط معقّد. انطلقت يلا خروجة برؤية بسيطة: جمع الأصدقاء، وتسهيل اكتشاف أماكن جديدة، وتحويل كل خروجة إلى تجربة تستحق أن نتذكّرها.',
  );
  String get developerConnect => _t('Connect With Me', 'تواصل معي');
  String get github => 'GitHub';
  String get viewMyProjects => _t('Explore my projects.', 'تصفّح مشاريعي.');
  String get portfolio => _t('Portfolio', 'معرض الأعمال');
  String get viewMyPortfolio => _t('Explore my work.', 'تصفّح أعمالي.');
  String get linkedIn => 'LinkedIn';
  String get developerLinkedInSubtitle =>
      _t("Let's connect professionally.", 'لنتواصل مهنيًا.');
  String get getInTouch => _t('Get in touch.', 'تواصل معي.');
  String get developerFooterPassion =>
      _t('Designed & Developed with Passion', 'صُمّم وطُوّر بشغف');
  String get developerFooterLove =>
      _t('Made with love in Egypt 🇪🇬', 'صُنع بحب في مصر 🇪🇬');
  String developerCopyright(int year) =>
      '© ${digits(year.toString())} $developerName';
  String get couldNotOpenLink =>
      _t('Could not open this link', 'تعذّر فتح هذا الرابط');

  // --- Images ---
  String get uploadPhoto =>
      _t('Upload photo from device', 'رفع صورة من الجهاز');
  String get chooseFromGallery => _t('Choose from gallery', 'اختيار من المعرض');
  String get takePhoto => _t('Take a photo', 'التقاط صورة');
  String get imageCompressing => _t('Compressing image', 'جارٍ ضغط الصورة');
  String get imageUploading => _t('Uploading image', 'جارٍ رفع الصورة');
  String get imageVerifying => _t('Verifying image', 'جارٍ التحقق من الصورة');

  String get imageUploadFailed => _t(
    'Could not upload the image. Check your connection and try again.',
    'تعذّر رفع الصورة. تحقّق من اتصالك وحاول مرة أخرى.',
  );

  // --- Phone-Based Group Invitations & WhatsApp Sharing ---
  String get createGroupAndSendInvitations =>
      _t('Create Group & Send Invitations', 'إنشاء الجروب وإرسال الدعوات');
  String get registeredOnYalla => _t('Registered', 'مشترك');
  String get notRegisteredOnYalla => _t('Not Registered', 'غير مشترك');
  String get checkingRegistration => _t('Checking...', 'جارٍ التحقق...');
  String get inviteeLookupFailed => _t(
    'Could not verify phone numbers right now. You can still create the group.',
    'تعذّر التحقق من الأرقام الآن. يمكنك متابعة إنشاء الجروب.',
  );
  String get selfPhoneExcluded => _t(
    'Your own number is already added as group owner.',
    'تمت إضافة رقمك تلقائيًا كمالك للجروب.',
  );
  String inviteeSummaryTitle(int total) => total == 1
      ? _t('1 selected friend', 'صديق واحد محدد')
      : _t('$total selected friends', '${n(total)} أصدقاء محددين');
  String inviteeSummaryRegistered(int count) => count == 1
      ? _t('1 already uses Yalla 5roga.', 'صديق واحد يستخدم يلا خروجة بالفعل.')
      : _t(
          '$count already use Yalla 5roga.',
          '${n(count)} يستخدمون يلا خروجة بالفعل.',
        );
  String inviteeSummaryUnregistered(int count) => count == 1
      ? _t('1 needs a WhatsApp invitation.', 'صديق واحد يحتاج دعوة واتساب.')
      : _t(
          '$count need a WhatsApp invitation.',
          '${n(count)} يحتاجون دعوة واتساب.',
        );
  String get shareWhatsAppTitle =>
      _t('Invite via WhatsApp', 'الدعوة عبر واتساب');
  String shareWhatsAppSubtitle(int count) => _t(
    'Your group and invitations are saved. Share with $count unregistered friend(s) from your own WhatsApp.',
    'تم حفظ الجروب والدعوات. شارك الدعوة مع ${n(count)} صديق غير مشترك من حسابك على واتساب.',
  );
  String get shareWithMultipleFriends =>
      _t('Share with Multiple Friends', 'مشاركة مع أكثر من صديق');
  String get shareWithMultipleHint => _t(
    'Opens the share sheet. Choose WhatsApp and manually select the intended unregistered friends.',
    'تفتح قائمة المشاركة. اختر واتساب وحدد الأصدقاء غير المشتركين يدويًا.',
  );
  String get inviteIndividually =>
      _t('Invite Individually', 'دعوة كل صديق على حدة');
  String get sendOnWhatsApp => _t('WhatsApp', 'واتساب');
  String get whatsappNotInstalledFallback => _t(
    'WhatsApp could not be opened. Invitation message copied to clipboard.',
    'تعذّر فتح واتساب. تم نسخ رسالة الدعوة.',
  );
  String get invitationMessageCopied =>
      _t('Invitation message copied', 'تم نسخ رسالة الدعوة');
  String get copyInvitationMessage => _t('Copy Message', 'نسخ الرسالة');
  String get doneGoToGroup =>
      _t('Done — Go to Group', 'تم — الذهاب إلى الجروب');
  String get pendingInvitationsTitle =>
      _t('Pending Invitations', 'الدعوات المعلقة');
  String get pendingRegisteredAwaitingResponse => _t(
    'Registered user — awaiting response',
    'مستخدم مشترك — في انتظار الرد',
  );
  String get pendingUnregisteredAwaitingSignup => _t(
    'Not registered — awaiting registration',
    'غير مشترك — في انتظار التسجيل',
  );
  String get pendingAwaitingAcceptance => _t(
    'Pending invitation — awaiting acceptance',
    'دعوة معلقة — في انتظار القبول',
  );
  String get reshareOnWhatsApp =>
      _t('Reshare on WhatsApp', 'إعادة المشاركة على واتساب');
  String get revokeInvitation => _t('Revoke', 'إلغاء الدعوة');
  String get inviteAdditionalMembers => _t('Invite Members', 'دعوة أعضاء');
  String get invitationsSavedOfflineNote => _t(
    'Pending invitations stay saved even if WhatsApp is closed.',
    'تبقى الدعوات المعلقة محفوظة حتى لو تم إغلاق واتساب.',
  );

  String get recordVoiceMessage =>
      _t('Record voice message', 'تسجيل رسالة صوتية');
  String get stopAndSendVoice =>
      _t('Send voice message', 'إرسال الرسالة الصوتية');
  String get cancelVoiceRecording => _t('Cancel recording', 'إلغاء التسجيل');
  String get recordingVoiceStatus => _t('Recording…', 'جاري التسجيل…');
  String get playVoiceMessage =>
      _t('Play voice message', 'تشغيل الرسالة الصوتية');
  String get pauseVoiceMessage => _t('Pause voice message', 'إيقاف مؤقت');
  String get voiceMessageLabel => _t('Voice message', 'رسالة صوتية');
  String get voiceMessageTooShort => _t(
    'Hold or record a bit longer to send a voice note.',
    'سجّل مدة أطول شوية عشان تبعت رسالة صوتية.',
  );
  String get micPermissionDenied => _t(
    'Microphone permission is required to record voice messages.',
    'لازم تسمح بالوصول للميكروفون لتسجيل الرسائل الصوتية.',
  );
  String get micPermissionPermanentlyDenied => _t(
    'Microphone access is blocked. Enable it in Settings to record voice notes.',
    'الوصول للميكروفون محظور. فعّله من الإعدادات لتسجيل الرسائل الصوتية.',
  );
  String get voiceRecordingFailed => _t(
    'Could not record voice note. Please try again.',
    'تعذّر تسجيل الرسالة الصوتية. حاول مرة أخرى.',
  );
  String get voiceRecordingInterrupted =>
      _t('Recording was interrupted.', 'تم إيقاف التسجيل بسبب مقاطعة صوتية.');
  String get voicePlaybackFailed => _t(
    'Could not play voice note. Tap to retry.',
    'تعذّر تشغيل الرسالة الصوتية. اضغط لإعادة المحاولة.',
  );
  String get voiceAudioUnavailable => _t(
    'Audio file is unavailable right now.',
    'الملف الصوتي غير متاح حالياً.',
  );
  String get voiceUploadingStatus => _t('Uploading…', 'جاري الرفع…');
  String get voiceVerifyingStatus => _t('Verifying…', 'جاري التحقق…');
  String get voiceUploadUnavailable => _t(
    'Voice messages are temporarily unavailable.',
    'الرسائل الصوتية غير متاحة حالياً.',
  );
  String get voiceErrorRecordingFailed => _t('Recording failed', 'فشل التسجيل');
  String get voiceErrorAudioInvalid => _t(
    'Audio file is invalid or too large',
    'الملف الصوتي غير صالح أو كبير جداً',
  );
  String get voiceErrorUploadFailed =>
      _t('Upload failed. Tap to retry.', 'فشل الرفع. اضغط للمحاولة مرة أخرى.');
  String get voiceErrorUploadTimeout => _t(
    'Upload timed out. Tap to retry.',
    'انتهت مهلة الرفع. اضغط للمحاولة مرة أخرى.',
  );
  String get voiceErrorAuthFailed => _t(
    'Session expired. Please sign in again.',
    'انتهت الجلسة. سجّل الدخول مرة أخرى.',
  );
  String get voiceErrorStorageUnavailable =>
      _t('Storage is temporarily unavailable.', 'التخزين غير متاح مؤقتاً.');
  String get voiceErrorPersistenceFailed => _t(
    'Could not save message. Tap to retry.',
    'تعذّر حفظ الرسالة. اضغط للمحاولة مرة أخرى.',
  );
  String get voiceErrorSocketTimeout => _t(
    'Delivery timed out. Tap to retry.',
    'انتهت مهلة الإرسال. اضغط للمحاولة مرة أخرى.',
  );
  String get voiceErrorNetworkFailed => _t(
    'No connection. Check your network and retry.',
    'لا يوجد اتصال. تحقق من الشبكة وحاول مجدداً.',
  );
  String get voiceErrorChatClosed => _t('Chat is closed', 'المحادثة مغلقة');
  String get voiceErrorForbidden =>
      _t('You cannot send messages here.', 'لا يمكنك إرسال رسائل هنا.');
  String replyingTo(String name) => _t('Replying to $name', 'رد على $name');
  String get replyPreviewVoice => _t('Voice message', 'رسالة صوتية');
  String get replyPreviewPhoto => _t('Photo', 'صورة');
  String get replyPreviewVideo => _t('Video', 'فيديو');
  String get replyOriginalDeleted =>
      _t('Original message deleted', 'تم حذف الرسالة الأصلية');
  String get replyOriginalUnavailable =>
      _t('Original message is unavailable', 'الرسالة الأصلية غير متاحة');
  String get cancelReply => _t('Cancel reply', 'إلغاء الرد');
  String get messageStatusSent => _t('Sent', 'تم الإرسال');
  String get messageStatusDelivered => _t('Delivered', 'تم التسليم');
  String get messageStatusRead => _t('Read', 'مقروءة');
  String get messageInfoTitle => _t('Message info', 'تفاصيل الرسالة');
  String get messageReadBy => _t('Read by', 'تمت القراءة بواسطة');
  String get messageDeliveredTo => _t('Delivered to', 'تم التسليم إلى');
  String get messagePendingFor => _t('Pending', 'قيد الانتظار');
  String get messageReceiptsEmpty =>
      _t('No recipient receipts yet', 'لا توجد إيصالات استلام بعد');
  String chatRecordingSingle(String name) =>
      _t('$name is recording audio…', '$name بيسجّل رسالة صوتية…');
  String chatRecordingDouble(String first, String second) => _t(
    '$first and $second are recording…',
    '$first و$second بيسجّلوا رسائل صوتية…',
  );
  String get chatRecordingSeveral =>
      _t('Several people are recording…', 'أكثر من شخص بيسجّل رسالة صوتية…');
  String get outingDetailsTooltip => _t('Outing details', 'تفاصيل الخروجة');
  String chatParticipantsSubtitle(int count) => _t(
    count == 1 ? '1 participant' : '${n(count)} participants',
    count == 1 ? 'مشارك واحد' : '${n(count)} مشاركين',
  );
  String formatAudioDuration(Duration duration) {
    final totalSeconds = duration.inSeconds.clamp(0, 3599);
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return digits('$minutes:$seconds');
  }
}

class _L10nDelegate extends LocalizationsDelegate<L10n> {
  const _L10nDelegate();

  @override
  bool isSupported(Locale locale) => ['en', 'ar'].contains(locale.languageCode);

  @override
  Future<L10n> load(Locale locale) async {
    await initializeDateFormatting(locale.languageCode);
    return L10n(locale);
  }

  @override
  bool shouldReload(_L10nDelegate old) => false;
}
