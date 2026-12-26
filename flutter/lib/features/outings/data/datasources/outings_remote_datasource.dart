import 'dart:async';

import 'package:yalla_5roga/features/outings/domain/entities/voting_deadline.dart';

import 'package:dio/dio.dart';
import 'package:yalla_5roga/features/place_reviews/data/models/place_rating_statistics_model.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/constants/api_constants.dart';
import 'package:yalla_5roga/core/error/exceptions.dart';
import 'package:yalla_5roga/core/network/api_client.dart';
import 'package:yalla_5roga/core/network/api_payload.dart';
import 'package:yalla_5roga/core/network/request_deduper.dart';
import 'package:yalla_5roga/core/utils/remote_image_url.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing.dart';
import 'package:yalla_5roga/features/outings/domain/entities/outing_enums.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_location.dart';
import 'package:yalla_5roga/features/outings/domain/entities/place_vote.dart';
import 'package:yalla_5roga/features/outings/domain/repositories/outings_repository.dart';

abstract class OutingsDataSource {
  Future<OutingSnapshot> load();

  /// Reloads votes/attendance (and optionally the outing row) for one id.
  Future<OutingSnapshot> reloadOutingDetails(
    String outingId, {
    bool includeOutingRow = true,
  });

  Future<void> delete(String outingId);
  Future<OutingSnapshot> update(String id, Map<String, dynamic> changes);
  Future<OutingSnapshot> cancel(String id);
  Future<OutingSnapshot> removeGuest(String id, String userId);
  Future<OutingSnapshot> respondToInvitation(String id, {required bool accept});
  Future<List<GroupMember>> guests(String id);

  Future<OutingCreation> add(Outing outing, {String? creatorId});
  Future<OutingSnapshot> suggestPlaces({
    required String groupId,
    required String title,
    required List<Place> places,
    required int deadlineHours,
    required String createdBy,
    String? createdById,
    String? image,
    DateTime? scheduledAt,
  });
  Future<OutingSnapshot> setBallot(
    String outingId,
    Set<String> optionIds, {
    required int roundNumber,
  });
  Future<OutingSnapshot> selectVote(String outingId, int optionIndex);
  Future<OutingSnapshot> confirmVenue(String outingId, String optionId);
  Future<OutingSnapshot> finalizeVote(String outingId);
  Future<TieBreakResult> breakTie(String outingId, [int? roundNumber]);
  Future<OutingSnapshot> startRevote(
    String outingId,
    DateTime deadline,
    int roundNumber,
  );

  Future<OutingSnapshot> clearVotes(String outingId);
  Future<OutingSnapshot> setAttendance({
    required String outingId,
    required String memberId,
    required AttendanceStatus status,
  });
  Future<OutingSnapshot> refreshLifecycle({String? outingId});
  void clearCache();
  List<Place> get catalogPlaces;
  List<GroupMember> membersForOuting(Outing outing);
  String specialEventImage(OutingOccasion occasion);
}

class OutingsRemoteDataSource implements OutingsDataSource {
  OutingsRemoteDataSource(
    this._client, {
    RequestDeduper? deduper,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now,
       _deduper = deduper ?? RequestDeduper();

  final ApiClient _client;
  final DateTime Function() _now;
  final RequestDeduper _deduper;
  int _generation = 0;

  void _checkSession(int generation) {
    if (generation != _generation) throw const AuthException('Account changed');
  }

  /// Cached vote options by outing for index Ã¢â€ â€™ option_id mapping.
  final _latestVoteStates =
      <String, ({PlaceVote vote, Outing? outing, DateTime revision})>{};
  final _optionsByOuting = <String, List<Map<String, dynamic>>>{};

  /// Last successful snapshot for single-outing merges.
  OutingSnapshot? _lastSnapshot;
  final _attendanceMembers = <String, List<GroupMember>>{};
  final _attendanceRows =
      <String, Map<String, ({AttendanceStatus status, DateTime at})>>{};

  OutingSnapshot? applyAttendanceChange(
    String outingId,
    String userId,
    AttendanceStatus status,
    DateTime updatedAt,
  ) {
    final base = _lastSnapshot;
    final roster = base?.attendanceByOuting[outingId];
    if (base == null || roster == null || !roster.containsKey(userId)) {
      return null;
    }
    final rows = _attendanceRows.putIfAbsent(outingId, () => {});
    final previous = rows[userId];
    if (previous != null && !updatedAt.isAfter(previous.at)) return base;
    rows[userId] = (status: status, at: updatedAt);
    final next = _store(
      OutingSnapshot(
        outings: base.outings,
        suggestions: base.suggestions,
        votesByOuting: base.votesByOuting,
        attendanceByOuting: {
          ...base.attendanceByOuting,
          outingId: {...roster, userId: status},
        },
      ),
    );
    _persistAttendance(outingId, next.attendanceByOuting[outingId]!);
    return next;
  }

  void _persistAttendance(
    String outingId,
    Map<String, AttendanceStatus> attendance,
  ) {
    final store = _client.snapshots;
    final key = store?.keyFor(ApiConstants.outingAttendance(outingId), null);
    if (key == null || OfflineSnapshots.cacheOnly) return;
    unawaited(
      store!.write(key, {
        'success': true,
        'data': [
          for (final row in attendance.entries)
            {
              'outing_id': outingId,
              'user_id': row.key,
              'status': row.value == AttendanceStatus.unset
                  ? 'no_response'
                  : attendanceStatusToApi(row.value.name),
              if ((_attendanceMembers[outingId] ?? const <GroupMember>[])
                      .where((m) => m.id == row.key)
                      .firstOrNull
                  case final member?)
                'users': {'name': member.name, 'image_url': member.avatar},
              if (_attendanceRows[outingId]?[row.key] case final version?)
                'updated_at': version.at.toUtc().toIso8601String(),
            },
        ],
      }, store.generation),
    );
  }

  /// Lifecycle metadata from the outing and its voting state.
  final _lifecycleHints = <String, _OutingLifecycleHint>{};

  @override
  List<Place> get catalogPlaces => const [];

  @override
  String specialEventImage(OutingOccasion occasion) => '';

  @override
  List<GroupMember> membersForOuting(Outing outing) =>
      List.unmodifiable(_attendanceMembers[outing.id] ?? const []);

  @override
  void clearCache() {
    _generation++;
    _optionsByOuting.clear();
    _latestVoteStates.clear();
    _lifecycleHints.clear();
    _lastSnapshot = null;
    _attendanceRows.clear();
    _attendanceMembers.clear();
    _deduper.clear();
  }

  @override
  Future<void> delete(String outingId) async {
    try {
      await _client.delete<Map<String, dynamic>>(ApiConstants.outing(outingId));
      _optionsByOuting.remove(outingId);
      _lifecycleHints.remove(outingId);
      _attendanceMembers.remove(outingId);
      final snapshot = _lastSnapshot;
      if (snapshot != null) _store(snapshot.withoutOuting(outingId));
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> load() async {
    final generation = _generation;
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.outingsCuser,
        queryParameters: const {'include_voting': 'true'},
        snapshotData: (body) =>
            body == null ? null : (Map.of(body)..remove('voting_details')),
      );
      _checkSession(generation);
      final items = apiObjectList(
        response.data,
        aliases: const ['outings', 'items'],
      );

      final ids = items.map((item) => apiString(item['id'])).toSet();
      final base = _lastSnapshot;
      final votesByOuting = Map.of(
        base?.votesByOuting ?? const <String, PlaceVote>{},
      )..removeWhere((id, _) => !ids.contains(id));
      final attendanceByOuting = Map.of(
        base?.attendanceByOuting ??
            const <String, Map<String, AttendanceStatus>>{},
      )..removeWhere((id, _) => !ids.contains(id));
      final details = response.data?['voting_details'] as Map?;
      final store = _client.snapshots;
      final outings = <Outing>[];
      for (final item in items) {
        final outing = _outingFromJson(item);
        outings.add(outing);
        final id = outing.id;
        if (id.isEmpty) continue;
        _lifecycleHints[id] = _hintFromJson(item);
        if (outing.status != OutingStatus.voting) continue;

        final attendanceKey = store?.keyFor(
          ApiConstants.outingAttendance(id),
          null,
        );
        if (details?[id] case final Map entry) {
          if (entry['voting'] case final Map<String, dynamic> voting) {
            final state = {...voting, 'outing': item};
            votesByOuting[id] = _parseVoteState(
              id,
              state,
              cacheFromFeed: true,
            ).vote;
          }
          if (entry['attendance'] is List) {
            attendanceByOuting[id] = _parseAttendance(
              apiObjectList(entry['attendance']),
              id,
            );
          } else {
            _attendanceRows.remove(id);
            _attendanceMembers.remove(id);
            attendanceByOuting.remove(id);
            if (attendanceKey != null) unawaited(store!.remove(attendanceKey));
          }
        } else if (response.statusCode == null && store != null) {
          // Offline startup can still restore the older per-outing snapshots.
          final voteKey = store.keyFor(
            ApiConstants.outingVotingState(id),
            null,
          );
          final cachedVote = store.read<Map<String, dynamic>>(voteKey);
          if (cachedVote != null) {
            votesByOuting[id] = _parseVoteState(
              id,
              apiPayload(cachedVote),
            ).vote;
          }
          final cachedAttendance = store.read<Map<String, dynamic>>(
            attendanceKey,
          );
          if (cachedAttendance != null) {
            attendanceByOuting[id] = _parseAttendance(
              apiObjectList(cachedAttendance),
              id,
            );
          }
        }
      }

      return _store(
        OutingSnapshot(
          outings: outings,
          suggestions: const [],
          votesByOuting: votesByOuting,
          attendanceByOuting: attendanceByOuting,
          hasCompleteOutingsList: true,
        ),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> reloadOutingDetails(
    String outingId, {
    bool includeOutingRow = true,
  }) async {
    try {
      return await _deduper.run(
        RequestDeduper.keyFor(
          method: 'GET',
          path: 'outing-details:$outingId',
          query: {
            'preview': OfflineSnapshots.cacheOnly,
            'row': includeOutingRow,
          },
        ),
        () => _reloadOutingDetailsUnlocked(
          outingId,
          includeOutingRow: includeOutingRow,
        ),
        feature: 'outings',
        source: 'OutingsRemoteDataSource',
        operation: 'reloadOutingDetails',
        endpoint: ApiConstants.outing(outingId),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  Future<OutingSnapshot> _reloadOutingDetailsUnlocked(
    String outingId, {
    required bool includeOutingRow,
  }) async {
    final generation = _generation;
    Outing? outing;
    if (includeOutingRow) {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.outing(outingId),
      );
      _checkSession(generation);
      final payload = apiPayload(response.data);
      outing = _outingFromJson(payload);
      _lifecycleHints[outingId] = _hintFromJson(payload);
    } else {
      for (final item in _lastSnapshot?.outings ?? const <Outing>[]) {
        if (item.id == outingId) {
          outing = item;
          break;
        }
      }
    }

    final status = outing?.status ?? OutingStatus.voting;
    final piece = await _hydrateOuting(
      outingId,
      loadVotes:
          status == OutingStatus.voting ||
          _lifecycleHints[outingId]?.hasWinner == true,
      loadAttendance: true,
    );
    _checkSession(generation);
    // The vote endpoint returns outing and round under one shared lock.
    final canonicalVote = _latestVoteStates[outingId];
    if (piece.vote != null && canonicalVote?.outing != null) {
      outing = canonicalVote!.outing;
    }
    // Merge against the latest snapshot after the requests complete.
    final base = _lastSnapshot;
    final outings = List<Outing>.of(base?.outings ?? const []);
    if (includeOutingRow && outing != null) {
      final index = outings.indexWhere((item) => item.id == outingId);
      if (index < 0) {
        outings.insert(0, outing);
      } else {
        outings[index] = outing;
      }
    }
    final votesByOuting = {...?base?.votesByOuting};
    final attendanceByOuting = {...?base?.attendanceByOuting};
    if (piece.vote != null) {
      votesByOuting[outingId] = canonicalVote?.vote ?? piece.vote!;
    }
    if (piece.attendance != null) {
      attendanceByOuting[outingId] = piece.attendance!;
    }

    return _store(
      OutingSnapshot(
        outings: outings,
        suggestions: base?.suggestions ?? const [],
        votesByOuting: votesByOuting,
        attendanceByOuting: attendanceByOuting,
      ),
    );
  }

  Future<OutingSnapshot> _committedRow(
    Map<String, dynamic> row,
    int generation,
  ) async {
    _checkSession(generation);
    final outing = _outingFromJson(row);
    final base = _lastSnapshot;
    final rows = List<Outing>.of(base?.outings ?? const []);
    final index = rows.indexWhere((o) => o.id == outing.id);
    if (index < 0) {
      rows.insert(0, outing);
    } else {
      rows[index] = outing;
    }
    final merged = _store(
      OutingSnapshot(
        outings: rows,
        suggestions: base?.suggestions ?? const [],
        votesByOuting: base?.votesByOuting ?? const {},
        attendanceByOuting: base?.attendanceByOuting ?? const {},
      ),
    );
    _lifecycleHints[outing.id] = _hintFromJson(row);
    await _client.snapshots?.mergeCollectionItem(
      ApiConstants.outingsCuser,
      row,
    );
    _checkSession(generation);
    return merged;
  }

  @override
  Future<OutingSnapshot> update(String id, Map<String, dynamic> changes) async {
    final generation = _generation;
    final response = await _client.patch(
      ApiConstants.outing(id),
      data: changes,
    );
    return _committedRow(apiPayload(response.data), generation);
  }

  @override
  Future<OutingSnapshot> cancel(String id) async {
    final generation = _generation;
    final response = await _client.post(ApiConstants.outingCancel(id));
    return _committedRow(apiPayload(response.data), generation);
  }

  @override
  Future<OutingSnapshot> removeGuest(String id, String userId) async {
    await _client.delete(ApiConstants.outingGuest(id, userId));
    return reloadOutingDetails(id);
  }

  @override
  Future<OutingSnapshot> respondToInvitation(
    String id, {
    required bool accept,
  }) async {
    final generation = _generation;
    await _client.post(
      accept
          ? ApiConstants.outingInvitationAccept(id)
          : ApiConstants.outingInvitationDecline(id),
    );
    _checkSession(generation);
    if (accept) return reloadOutingDetails(id);
    final store = _client.snapshots;
    await store?.mergeCollectionItem(ApiConstants.outingsCuser, {
      'id': id,
    }, remove: true);
    final key = store?.keyFor(ApiConstants.outing(id), null);
    if (key != null) await store?.removeResource(key);
    return _store((_lastSnapshot ?? await load()).withoutOuting(id));
  }

  @override
  Future<List<GroupMember>> guests(String id) async {
    final response = await _client.get(ApiConstants.outingGuests(id));
    return [
      for (final row in apiObjectList(response.data))
        GroupMember(
          id: apiString(row['user_id']) ?? '',
          name: apiString((row['users'] as Map?)?['name']) ?? '',
          avatar: apiString((row['users'] as Map?)?['image_url']) ?? '',
          isPending: row['status'] == 'pending',
          outingInvitationStatus: apiString(row['status']),
        ),
    ];
  }

  @override
  Future<OutingCreation> add(Outing outing, {String? creatorId}) async {
    final generation = _generation;
    final snapshots = _client.snapshots;
    final accountGeneration = snapshots?.generation;
    void checkCreateSession() {
      _checkSession(generation);
      if (snapshots != null &&
          (snapshots.generation != accountGeneration ||
              (creatorId != null && snapshots.userId() != creatorId))) {
        throw const AuthException('Account changed');
      }
    }

    try {
      final imageUrl = remoteImageUrlOrNull(outing.image);
      // Runs after cover upload, immediately before POST: wizard time does not
      // consume the selected duration. The backend response remains canonical.
      final deadlineHours = outing.voteDeadlineHours ?? 3;
      final submittedAt = _now();
      final deadline = VotingDeadlinePolicy.endsAt(submittedAt, deadlineHours);
      final problem = VotingDeadlinePolicy.validate(
        now: submittedAt,
        hours: deadlineHours,
        scheduledAt: outing.scheduledAt,
      );
      if (problem != null) {
        throw const ServerException(
          'Voting deadline must be in the future and before the outing starts',
        );
      }
      final body = <String, dynamic>{
        'title': outing.title,
        'image_url': ?imageUrl,
        'group_id': outing.groupId,
        'occasion': outing.occasion.name,
        if (outing.guestPhones.isNotEmpty) ...{
          'guest_phones': outing.guestPhones,
        },
        'create_request_key': ?outing.createRequestKey,
        if (outing.meetupSelection case final selection?)
          'smart_meetup_selection': selection.toCreateJson(),
        if (outing.votePlaces.isNotEmpty)
          'initial_vote_options': [
            for (final place in outing.votePlaces)
              {
                if (place.id.isNotEmpty && !place.id.startsWith('private:'))
                  'place_id': place.id,
                if (place.id.isEmpty && place.categoryId.isNotEmpty)
                  'category_id': place.categoryId,
                if (place.id.isEmpty && place.address.isNotEmpty)
                  'address': place.address,
                'label': place.name,
                'area': place.area,
                'image_url': ?remoteImageUrlOrNull(place.imageUrl),
                if (place.id.isNotEmpty) 'vibe': place.vibe.name,
                'latitude': place.latitude,
                'longitude': place.longitude,
              },
          ],
        'vote_deadline_hours': deadlineHours,
        'vote_ends_at': deadline.toUtc().toIso8601String(),
        if (outing.scheduledAt != null)
          'scheduled_at': outing.scheduledAt!.toUtc().toIso8601String(),
        if (outing.location != null) ...{
          'location_place_id': ?outing.location!.placeId,
          if (outing.location!.placeId == null &&
              outing.location!.categoryId.isNotEmpty)
            'location_category_id': outing.location!.categoryId,
          if (outing.location!.placeId == null &&
              outing.location!.address.isNotEmpty)
            'location_address': outing.location!.address,
          'location_name': outing.location!.name,
          'location_area': outing.location!.area,
          'location_latitude': outing.location!.latitude,
          'location_longitude': outing.location!.longitude,
        },
      };

      checkCreateSession();
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.outings,
        data: body,
      );
      checkCreateSession();
      final created = apiPayload(response.data);
      final outingId = apiString(created['id']) ?? '';

      _optionsByOuting.remove(outingId);

      for (final guestId in outing.guestIds) {
        checkCreateSession();
        await _client.post<Map<String, dynamic>>(
          ApiConstants.outingGuests(outingId),
          data: {'user_id': guestId},
        );
      }

      checkCreateSession();
      final snapshot = await load();
      checkCreateSession();
      return OutingCreation(
        outing:
            snapshot.outings.where((item) => item.id == outingId).firstOrNull ??
            _outingFromJson(created),
        snapshot: snapshot,
        manualWhatsAppUrls: [
          for (final url
              in created['manual_whatsapp_urls'] as List? ?? const [])
            if (url is String)
              if (Uri.tryParse(url)
                  case Uri(
                    scheme: 'https',
                    host: 'wa.me',
                    pathSegments: [final phone],
                  )
                  when RegExp(r'^\d+$').hasMatch(phone))
                url,
        ],
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> suggestPlaces({
    required String groupId,
    required String title,
    required List<Place> places,
    required int deadlineHours,
    required String createdBy,
    String? createdById,
    String? image,
    DateTime? scheduledAt,
  }) async {
    final creation = await add(
      Outing(
        id: '',
        image: image ?? '',
        title: title,
        meta: '',
        date: '',
        time: '',
        going: 0,
        groupId: groupId,
        status: OutingStatus.voting,
        votePlaces: places,
        voteDeadlineHours: deadlineHours,
        suggestedBy: createdBy,
        scheduledAt: scheduledAt,
        createdById: createdById,
      ),
    );
    return creation.snapshot;
  }

  @override
  Future<OutingSnapshot> setBallot(
    String outingId,
    Set<String> optionIds, {
    required int roundNumber,
  }) async {
    final generation = _generation;
    try {
      await _client.put<Map<String, dynamic>>(
        ApiConstants.outingVotes(outingId),
        data: {'option_ids': optionIds.toList(), 'round_number': roundNumber},
      );
      _checkSession(generation);
      return await _refreshVote(outingId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> selectVote(String outingId, int optionIndex) async {
    try {
      final options = await _ensureOptions(outingId);
      if (optionIndex < 0 || optionIndex >= options.length) {
        throw const ServerException('Invalid vote option');
      }
      final optionId = apiString(options[optionIndex]['id']);
      if (optionId == null || optionId.isEmpty) {
        throw const ServerException('Missing vote option id');
      }
      await _client.post<Map<String, dynamic>>(
        ApiConstants.outingVotes(outingId),
        data: {
          'option_id': optionId,
          'round_number':
              _lastSnapshot?.votesByOuting[outingId]?.roundNumber ?? 1,
        },
      );
      return await _refreshVote(outingId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> confirmVenue(String outingId, String optionId) async {
    try {
      await _client.put<Map<String, dynamic>>(
        ApiConstants.outingConfirmedVenue(outingId),
        data: {'option_id': optionId},
      );
      return await _refreshVote(outingId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> finalizeVote(String outingId) async {
    // Closure is server-authoritative; clients only refresh that outing.
    return reloadOutingDetails(outingId);
  }

  @override
  Future<TieBreakResult> breakTie(String outingId, [int? roundNumber]) async {
    final generation = _generation;
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.outingTieBreak(outingId),
        data: {
          'method': 'random',
          'round_number':
              roundNumber ??
              _lastSnapshot?.votesByOuting[outingId]?.roundNumber ??
              1,
        },
      );
      final payload = apiPayload(response.data);
      _checkSession(generation);
      final winning =
          apiString(payload['winningOptionId']) ??
          apiString(payload['winning_option_id']) ??
          '';
      final snapshot = await _refreshVote(outingId);
      return TieBreakResult(snapshot: snapshot, winningOptionId: winning);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> startRevote(
    String outingId,
    DateTime deadline,
    int roundNumber,
  ) async {
    final generation = _generation;
    try {
      final response = await _client.post<Map<String, dynamic>>(
        ApiConstants.outingRevote(outingId),
        data: {
          'deadline': deadline.toUtc().toIso8601String(),
          'round_number': roundNumber,
        },
      );
      _checkSession(generation);
      final state = _parseVoteState(outingId, apiPayload(response.data));
      return _mergeVoteState(outingId, state);
    } on DioException catch (error) {
      _checkSession(generation);
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> clearVotes(String outingId) async {
    try {
      final vote = await _loadVotes(outingId);
      for (final optionId in vote.cuserOptionIds) {
        await _client.delete<Map<String, dynamic>>(
          '${ApiConstants.outingVotes(outingId)}/$optionId?round_number=${vote.roundNumber}',
        );
      }
      return await _refreshVote(outingId);
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> setAttendance({
    required String outingId,
    required String memberId,
    required AttendanceStatus status,
  }) async {
    final generation = _generation;
    final snapshots = _client.snapshots;
    if (snapshots != null && snapshots.userId() != memberId) {
      throw const AuthException('Account changed');
    }
    try {
      if (status == AttendanceStatus.unset) {
        throw const ServerException(
          'No response is the default, not a submitted RSVP',
        );
      }
      // The backend derives the author from the Bearer token.
      final response = await _client.put<Map<String, dynamic>>(
        ApiConstants.outingAttendance(outingId),
        data: {'status': attendanceStatusToApi(status.name)},
      );
      _checkSession(generation);
      final rows = response.data?['items'];
      final attendance = rows is List
          ? _parseAttendance(apiObjectList(rows), outingId)
          : await _loadAttendance(outingId);
      _checkSession(generation);
      final base = _lastSnapshot;
      return _store(
        OutingSnapshot(
          outings: base?.outings ?? const [],
          suggestions: base?.suggestions ?? const [],
          votesByOuting: base?.votesByOuting ?? const {},
          attendanceByOuting: {
            ...?base?.attendanceByOuting,
            outingId: attendance,
          },
        ),
      );
    } on DioException catch (error) {
      throw _unwrap(error);
    }
  }

  @override
  Future<OutingSnapshot> refreshLifecycle({String? outingId}) {
    if (outingId != null && outingId.isNotEmpty) {
      return reloadOutingDetails(outingId);
    }
    return load();
  }

  Future<_HydratedOuting> _hydrateOuting(
    String outingId, {
    required bool loadVotes,
    required bool loadAttendance,
  }) async {
    final votes = loadVotes
        ? _optionalRead(() => _loadVotes(outingId))
        : Future<PlaceVote?>.value();
    final attendance = loadAttendance
        ? _optionalRead(() => _loadAttendance(outingId))
        : Future<Map<String, AttendanceStatus>?>.value();
    final results = await Future.wait<Object?>([votes, attendance]);
    return _HydratedOuting(
      outingId: outingId,
      vote: results[0] as PlaceVote?,
      attendance: results[1] as Map<String, AttendanceStatus>?,
    );
  }

  Future<T?> _optionalRead<T>(Future<T> Function() load) async {
    try {
      return await load();
    } on DioException catch (error) {
      final status = error.response?.statusCode;
      if (error.error is NetworkException ||
          status == 403 ||
          status == 404 ||
          (status ?? 0) >= 500) {
        return null;
      }
      rethrow;
    }
  }

  Future<List<Map<String, dynamic>>> _ensureOptions(String outingId) {
    return _deduper.run(
      RequestDeduper.keyFor(
        method: 'GET',
        path: ApiConstants.outingVoteOptions(outingId),
      ),
      () async {
        final generation = _generation;
        final cached = _optionsByOuting[outingId];
        if (cached != null) return cached;
        final response = await _client.get<Map<String, dynamic>>(
          ApiConstants.outingVoteOptions(outingId),
        );
        _checkSession(generation);
        final items = apiObjectList(response.data, aliases: const ['items']);
        _optionsByOuting[outingId] = items;
        return items;
      },
      feature: 'outings',
      source: 'OutingsRemoteDataSource',
      operation: 'voteOptions',
      endpoint: ApiConstants.outingVoteOptions(outingId),
    );
  }

  Future<PlaceVote> _loadVotes(String outingId) async =>
      (await _loadVoteState(outingId)).vote;

  Future<OutingSnapshot> _refreshVote(String outingId) async {
    final generation = _generation;
    final state = await _loadVoteState(outingId);
    _checkSession(generation);
    return _mergeVoteState(outingId, state);
  }

  OutingSnapshot _mergeVoteState(
    String outingId,
    ({PlaceVote vote, Outing? outing}) state,
  ) {
    final base = _lastSnapshot;
    final outings = List<Outing>.of(base?.outings ?? const []);
    if (state.outing case final outing?) {
      final index = outings.indexWhere((item) => item.id == outingId);
      if (index < 0) {
        outings.insert(0, outing);
      } else {
        outings[index] = outing;
      }
    }
    return _store(
      OutingSnapshot(
        outings: outings,
        suggestions: base?.suggestions ?? const [],
        votesByOuting: {...?base?.votesByOuting, outingId: state.vote},
        attendanceByOuting: base?.attendanceByOuting ?? const {},
      ),
    );
  }

  Future<({PlaceVote vote, Outing? outing})> _loadVoteState(
    String outingId,
  ) async {
    final generation = _generation;
    final response = await _client.get<Map<String, dynamic>>(
      ApiConstants.outingVotingState(outingId),
    );
    _checkSession(generation);
    return _parseVoteState(outingId, apiPayload(response.data));
  }

  ({PlaceVote vote, Outing? outing}) _parseVoteState(
    String outingId,
    Map<String, dynamic> state, {
    bool cacheFromFeed = false,
  }) {
    final revision =
        DateTime.tryParse(
          apiString((state['outing'] as Map?)?['updated_at']) ?? '',
        ) ??
        DateTime.fromMillisecondsSinceEpoch(0);
    final previous = _latestVoteStates[outingId];
    if (previous != null && revision.isBefore(previous.revision)) {
      return (vote: previous.vote, outing: previous.outing);
    }
    final options = apiObjectList(state['options']);
    _optionsByOuting[outingId] = options;
    final outing = state['outing'];
    if (outing is Map<String, dynamic>) {
      _lifecycleHints[outingId] = _hintFromJson(outing);
    }
    final hint = _lifecycleHints[outingId];
    final total = options.fold(
      0,
      (sum, option) => sum + apiInt(option['vote_count']),
    );
    final selectedId = apiString(state['my_option_id']);
    final vote = PlaceVote(
      outingId: outingId,
      eligibleVoterCount: apiInt(state['eligible_voter_count']),
      winningOptionId: apiString(
        (state['outing'] as Map?)?['winning_option_id'],
      ),
      roundNumber: apiInt(
        (state['current_round'] as Map?)?['round_number'] ?? 1,
      ),
      votingState: apiString(state['voting_state']) ?? 'active',
      canResolveTie: apiBool(state['can_resolve_tie']),
      tiedOptionIds:
          (state['tiedOptionIds'] as List?)?.whereType<String>().toList() ??
          const [],
      options: [
        for (final option in options)
          VoteOption(
            apiString(option['id']) ?? '',
            apiString(option['label']) ?? '',
            apiInt(option['vote_count']),
            total == 0
                ? 0
                : (apiInt(option['vote_count']) * 100 / total).round(),
            area: apiString(option['area']) ?? '',
            categoryId: apiString(option['category_id']) ?? '',
            address: apiString(option['address']) ?? '',
            imageUrl: apiString(option['image_url']) ?? '',
            catalogPlaceId: apiString(option['place_id']),
            ratingStatistics: PlaceRatingStatisticsModel.tryFromJson(
              option['rating_statistics'],
            ),
          ),
      ],
      cuserOptionIds: state['my_option_ids'] is List
          ? (state['my_option_ids'] as List).whereType<String>().toList()
          : [?selectedId],
      votedCount: apiInt(state['voted_count']),
      hasParticipationCounts:
          state['voted_count'] is num && state['eligible_voter_count'] is num,
      finalized: hint?.isClosed ?? apiBool(state['isClosed']),
      endsAt: hint?.voteEndsAt,
    );
    final parsedOuting = outing is Map<String, dynamic>
        ? _outingFromJson(outing)
        : null;
    _latestVoteStates[outingId] = (
      vote: vote,
      outing: parsedOuting,
      revision: revision,
    );
    if (cacheFromFeed) {
      final store = _client.snapshots;
      final key = store?.keyFor(ApiConstants.outingVotingState(outingId), null);
      if (key != null) {
        unawaited(
          store!.write(key, {'success': true, 'data': state}, store.generation),
        );
      }
    }
    return (vote: vote, outing: parsedOuting);
  }

  Future<Map<String, AttendanceStatus>> _loadAttendance(String outingId) async {
    final generation = _generation;
    final existing = _lastSnapshot?.attendanceByOuting[outingId];
    if (OfflineSnapshots.cacheOnly && existing != null) return existing;
    try {
      final response = await _client.get<Map<String, dynamic>>(
        ApiConstants.outingAttendance(outingId),
      );
      _checkSession(generation);
      return _parseAttendance(apiObjectList(response.data), outingId);
    } on DioException catch (error) {
      _checkSession(generation);
      if (error.response?.statusCode == 403 ||
          error.response?.statusCode == 404) {
        _attendanceRows.remove(outingId);
        _attendanceMembers.remove(outingId);
        final base = _lastSnapshot;
        if (base != null) {
          _lastSnapshot = OutingSnapshot(
            outings: base.outings,
            suggestions: base.suggestions,
            votesByOuting: base.votesByOuting,
            attendanceByOuting: Map.of(base.attendanceByOuting)
              ..remove(outingId),
            hasCompleteOutingsList: base.hasCompleteOutingsList,
          );
        }
      }
      rethrow;
    }
  }

  Map<String, AttendanceStatus> _parseAttendance(
    List<Map<String, dynamic>> rows,
    String outingId,
  ) {
    final previousMembers = {
      for (final member
          in _attendanceMembers[outingId] ?? const <GroupMember>[])
        member.id: member,
    };
    _attendanceMembers[outingId] = [
      for (final row in rows)
        if (apiString(row['user_id']) case final id?)
          if (row['users'] case final Map profile)
            GroupMember(
              id: id,
              name: apiString(profile['name']) ?? '',
              avatar: apiString(profile['image_url']) ?? '',
            )
          else
            ?previousMembers[id],
    ];
    final result = <String, AttendanceStatus>{};
    for (final row in rows) {
      final userId = apiString(row['user_id']) ?? '';
      if (userId.isEmpty) continue;
      final wire = attendanceStatusFromApi(apiString(row['status']));
      final status = AttendanceStatus.values.firstWhere(
        (item) => item.name == wire,
        orElse: () => AttendanceStatus.unset,
      );
      final at = DateTime.tryParse(apiString(row['updated_at']) ?? '');
      final versions = _attendanceRows.putIfAbsent(outingId, () => {});
      final previous = versions[userId];
      if (at != null && (previous == null || !at.isBefore(previous.at))) {
        versions[userId] = (status: status, at: at);
      }
      result[userId] = versions[userId]?.status ?? status;
    }
    // The roster lists current eligibility. Retain per-user revisions only for
    // participants still in it so an older RSVP cannot put a removed user back.
    _attendanceRows[outingId]?.removeWhere((id, _) => !result.containsKey(id));
    _persistAttendance(outingId, result);
    return result;
  }

  OutingSnapshot _store(OutingSnapshot snapshot) {
    snapshot = OutingSnapshot(
      outings: snapshot.outings,
      suggestions: snapshot.suggestions,
      votesByOuting: snapshot.votesByOuting,
      hasCompleteOutingsList:
          snapshot.hasCompleteOutingsList ||
          (_lastSnapshot?.hasCompleteOutingsList ?? false),
      attendanceByOuting: {
        for (final outing in snapshot.outings)
          if (_attendanceRows[outing.id] case final rows?)
            outing.id: {
              for (final row in rows.entries) row.key: row.value.status,
            },
        for (final entry in snapshot.attendanceByOuting.entries)
          entry.key: {
            ...entry.value,
            for (final row in (_attendanceRows[entry.key] ?? {}).entries)
              row.key: row.value.status,
          },
      },
    );
    _lastSnapshot = snapshot;
    return snapshot;
  }

  _OutingLifecycleHint _hintFromJson(Map<String, dynamic> json) {
    final endsAt = DateTime.tryParse(
      apiString(json['vote_ends_at']) ?? apiString(json['voteEndsAt']) ?? '',
    );
    final closed =
        apiString(json['vote_closed_at']) != null ||
        apiString(json['voteClosedAt']) != null ||
        apiBool(json['is_closed']) ||
        apiBool(json['isClosed']) ||
        apiString(json['status']) == 'confirmed';
    return _OutingLifecycleHint(
      voteEndsAt: endsAt,
      isClosed: closed,
      hasWinner: apiString(json['winning_option_id']) != null,
    );
  }

  Outing _outingFromJson(Map<String, dynamic> json) {
    final votePlacesRaw = json['votePlaces'] ?? json['vote_places'];
    final locationName = apiString(json['location_name']);
    final locationArea = apiString(json['location_area']);
    final placeId = apiString(json['location_place_id']);
    PlaceLocation? location;
    if (placeId != null ||
        locationName != null ||
        locationArea != null ||
        json['location_latitude'] != null) {
      location = PlaceLocation(
        name: locationName ?? '',
        placeId: placeId,
        address: apiString(json['location_address']) ?? '',
        categoryId: apiString(json['location_category_id']) ?? '',
        area: locationArea ?? '',
        latitude: (json['location_latitude'] as num?)?.toDouble(),
        longitude: (json['location_longitude'] as num?)?.toDouble(),
      );
    } else if (json['location'] is Map) {
      location = PlaceLocation.fromJson(
        Map<String, dynamic>.from(json['location'] as Map),
      );
    }

    final statusWire = apiString(json['status']);
    final normalizedStatus = statusWire == 'upcoming'
        ? 'confirmed'
        : statusWire;
    final occasionWire = apiString(json['occasion']) ?? 'none';
    final typeWire = apiString(json['type']) ?? 'group';
    final parsedType = switch (typeWire) {
      'special_event' || 'specialEvent' => OutingType.specialEvent,
      _ => OutingType.group,
    };

    return Outing(
      id: apiString(json['id']) ?? '',
      image:
          apiString(json['image_url']) ??
          apiString(json['image']) ??
          apiString(json['coverUrl']) ??
          '',
      title: apiString(json['title']) ?? '',
      meta: apiString(json['meta']) ?? '',
      date: apiString(json['date']) ?? '',
      time: apiString(json['time']) ?? '',
      going: apiInt(json['going']),
      groupId: apiString(json['group_id']) ?? apiString(json['groupId']),
      location: location,
      occasion: OutingOccasion.values.firstWhere(
        (item) => item.name == occasionWire,
        orElse: () => OutingOccasion.none,
      ),
      type: parsedType,
      guestIds: [
        for (final item
            in json['guestIds'] as List? ??
                json['guest_ids'] as List? ??
                const [])
          if (item is String) item,
      ],
      statusKnown: OutingStatus.values.any(
        (item) => item.name == normalizedStatus,
      ),
      status: OutingStatus.values.firstWhere(
        (item) => item.name == normalizedStatus,
        orElse: () => OutingStatus.draft,
      ),
      votePlaces: [
        if (votePlacesRaw is List)
          for (final item in votePlacesRaw)
            if (item is Map) Place.fromJson(Map<String, dynamic>.from(item)),
      ],
      voteDeadlineHours:
          json['vote_deadline_hours'] as int? ??
          json['voteDeadlineHours'] as int?,
      suggestedBy:
          apiString(json['suggested_by_user_id']) ??
          apiString(json['suggestedBy']),
      voteEndsAt: DateTime.tryParse(apiString(json['vote_ends_at']) ?? ''),
      endsAt: DateTime.tryParse(apiString(json['ends_at']) ?? ''),
      scheduledAt: DateTime.tryParse(
        apiString(json['scheduled_at']) ?? apiString(json['scheduledAt']) ?? '',
      ),
      createdById:
          apiString(json['created_by']) ?? apiString(json['createdById']),
    );
  }

  AppException _unwrap(DioException error) {
    if (error.error is AppException) return error.error as AppException;
    return ServerException(error.message ?? 'Server error');
  }
}

class _HydratedOuting {
  const _HydratedOuting({required this.outingId, this.vote, this.attendance});

  final String outingId;
  final PlaceVote? vote;
  final Map<String, AttendanceStatus>? attendance;
}

class _OutingLifecycleHint {
  const _OutingLifecycleHint({
    this.voteEndsAt,
    this.isClosed = false,
    this.hasWinner = false,
  });

  final DateTime? voteEndsAt;
  final bool isClosed;
  final bool hasWinner;
}
