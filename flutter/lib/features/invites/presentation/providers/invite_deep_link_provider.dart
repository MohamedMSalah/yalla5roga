import 'package:yalla_5roga/core/monitoring/crashlytics_service.dart';
import 'dart:async';
import 'dart:convert';

import 'package:app_links/app_links.dart';
import 'package:flutter/foundation.dart';
import 'package:get/get.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/features/discover/data/place_share_link.dart';
import 'package:yalla_5roga/features/discover/presentation/pages/discover_place_details_page.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/invites/data/invite_link_parser.dart';
import 'package:yalla_5roga/features/invites/domain/entities/pending_group_invite.dart';
import 'package:yalla_5roga/features/invites/presentation/navigation/invite_deep_link_navigator.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

/// Dispatches incoming group invite and public place links.
///
/// Logged-out taps are stashed in prefs until [flushPendingNavigation] runs
/// from [MainShell] after auth + sync claim.
class InviteDeepLinkProvider extends ChangeNotifier {
  InviteDeepLinkProvider({
    required this._prefs,
    required this._isAuthenticated,
    required this._groups,
    required this._shell,
    this._parser = const InviteLinkParser(),
    AppLinks? appLinks,
  }) : _appLinks = appLinks ?? AppLinks();

  static const prefsKey = 'pending_group_invite';
  static const _placePrefsKey = 'pending_shared_place';

  final SharedPreferences _prefs;
  final bool Function() _isAuthenticated;
  final GroupsProvider _groups;
  final ShellProvider _shell;
  final InviteLinkParser _parser;
  final AppLinks _appLinks;

  StreamSubscription<Uri>? _sub;
  var _ready = false;
  var _initialHandled = false;
  var _flushing = false;
  PendingGroupInvite? _pending;
  String? _pendingPlaceId;
  bool _navigationReady = false;

  bool get isReady => _ready;
  PendingGroupInvite? get pending => _pending;

  Future<void> initialize() async {
    if (_ready) return;

    _pending = _readStored();
    final storedPlace = _prefs.getString(_placePrefsKey);
    if (storedPlace != null && PlaceShareLink.isPublicId(storedPlace)) {
      _pendingPlaceId = storedPlace;
      _openPendingPlace();
    }
    _sub = _appLinks.uriLinkStream.listen(
      _onUri,
      onError: (Object error, StackTrace stack) {
        unawaited(CrashlyticsService.instance.recordError(error, stack));
        debugPrint('[InviteDeepLink] stream error: ${error.runtimeType}');
      },
    );

    _ready = true;
    notifyListeners();

    if (_initialHandled) return;
    _initialHandled = true;
    try {
      final initial = await _appLinks.getInitialLink();
      if (initial != null) _onUri(initial);
    } catch (error, stack) {
      unawaited(CrashlyticsService.instance.recordError(error, stack));
      debugPrint('[InviteDeepLink] getInitialLink failed: ${error.runtimeType}');
    }
  }

  /// Call from [MainShell] once the user is authenticated and groups can load.
  Future<void> flushPendingNavigation() async {
    if (_flushing) return;
    if (!_navigationReady || !_isAuthenticated()) return;

    final invite = _pending ?? _readStored();
    if (invite == null) return;

    if (Get.key.currentState == null) return;

    _flushing = true;
    _pending = null;
    await _clearStored();
    notifyListeners();

    try {
      if (!_navigationReady || !_isAuthenticated()) {
        _pending ??= invite;
        await _store(_pending!);
        return;
      }
      await InviteDeepLinkNavigator.open(
        invite,
        groups: _groups,
        shell: _shell,
        canNavigate: () => _navigationReady && _isAuthenticated(),
      );
    } finally {
      _flushing = false;
    }
  }

  void setPlaceNavigationReady(bool ready) {
    _navigationReady = ready;
    if (ready) _openPendingPlace();
  }

  void _openPendingPlace() {
    final id = _pendingPlaceId;
    if (id == null ||
        !_navigationReady ||
        !_isAuthenticated() ||
        Get.key.currentState == null) {
      return;
    }

    _pendingPlaceId = null;
    unawaited(_prefs.remove(_placePrefsKey));
    final routeName = '/place/$id';
    if (Get.currentRoute != routeName) {
      Get.to<void>(
        () => DiscoverPlaceDetailsPage(placeId: id),
        routeName: routeName,
      );
    }
  }

  void _onUri(Uri uri) {
    if (PlaceShareLink.parse(uri) case final id?) {
      _pendingPlaceId = id;
      unawaited(_prefs.setString(_placePrefsKey, id));
      _openPendingPlace();
      return;
    }
    final invite = _parser.parse(uri);
    if (invite == null) {
      debugPrint('[InviteDeepLink] ignored invalid link');
      return;
    }

    _pending = invite;
    unawaited(_store(invite));
    notifyListeners();

    if (_navigationReady &&
        _isAuthenticated() &&
        Get.key.currentState != null) {
      unawaited(flushPendingNavigation());
    }
  }

  PendingGroupInvite? _readStored() {
    final raw = _prefs.getString(prefsKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final map = jsonDecode(raw);
      if (map is! Map<String, dynamic>) return null;
      final invite = PendingGroupInvite.fromJson(map);
      return invite.isValid ? invite : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> _store(PendingGroupInvite invite) async {
    await _prefs.setString(prefsKey, jsonEncode(invite.toJson()));
  }

  Future<void> clearPendingInvitation() async {
    _pending = null;
    await _clearStored();
    notifyListeners();
  }

  Future<void> _clearStored() async {
    await _prefs.remove(prefsKey);
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }
}
