import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:yalla_5roga/core/error/failures.dart';

import '../../domain/entities/meetup_transportation.dart';
import '../../domain/usecases/get_meetup_transportation.dart';

class MeetupTransportationProvider extends ChangeNotifier {
  MeetupTransportationProvider(this._get, this.account, this.request);

  final GetMeetupTransportation _get;
  final String account;
  final MeetupTransportationRequest request;
  Completer<void>? _pending;
  List<MeetupTransportationOption>? options;
  Failure? failure;
  bool get loading => _pending != null;

  Future<void> load() async {
    if (loading) return;
    final requestToken = _pending = Completer<void>();
    failure = null;
    options = null;
    notifyListeners();
    final result = await _get(account, request, cancelled: requestToken.future);
    if (!identical(_pending, requestToken)) return;
    _pending = null;
    result.fold((error) => failure = error, (rows) => options = rows);
    notifyListeners();
  }

  void clear() {
    final pending = _pending;
    _pending = null;
    pending?.complete();
    options = null;
    failure = null;
  }

  @override
  void dispose() {
    clear();
    super.dispose();
  }
}
