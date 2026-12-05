import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yalla_5roga/core/cache/offline_snapshots.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_activity.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/group_activity_state.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/cards/group_activity_indicators.dart';

class _Repository implements GroupActivityRepository {
  final sent = <GroupActivityView>[];
  Map<String, GroupActivity> server = {};

  @override
  Future<Either<Failure, Map<String, GroupActivity>>> getActivity(
    Set<String> ids,
  ) async => Right(
    Map.fromEntries(server.entries.where((entry) => ids.contains(entry.key))),
  );

  @override
  Future<Either<Failure, void>> recordActivity(
    GroupActivityView view,
    String uid,
  ) async {
    expect(uid, 'reader');
    sent.add(view);
    return const Right(null);
  }
}

class _State extends ChangeNotifier with GroupActivityState {
  _State(this.activitySnapshots, this.activityRepository);

  @override
  final OfflineSnapshots activitySnapshots;
  @override
  final GroupActivityRepository activityRepository;
}

Group _group(GroupActivity activity) => Group(
  id: 'group',
  name: 'Friends',
  outings: 1,
  image: '',
  members: const [],
  activity: activity,
);

const _activity = GroupActivity([
  GroupActivityItem(
    outingId: 'outing',
    title: 'Dinner',
    messages: 3,
    latestMessageId: 'message',
    unseenOuting: true,
    votingRound: 1,
  ),
  GroupActivityItem(
    outingId: 'other',
    title: 'Coffee',
    messages: 0,
    unseenOuting: true,
    votingRound: 1,
  ),
]);

void main() {
  testWidgets(
    'only positive indicators appear with independent actions in both themes and directions',
    (tester) async {
      final taps = <GroupActivityKind>[];
      Future<void> show(
        String language,
        Brightness brightness,
        GroupActivityCounts counts,
      ) async {
        await tester.pumpWidget(
          MaterialApp(
            locale: Locale(language),
            supportedLocales: const [Locale('en'), Locale('ar')],
            localizationsDelegates: const [
              L10n.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            theme: ThemeData(brightness: brightness),
            home: Scaffold(
              body: GroupActivityIndicators(counts: counts, onTap: taps.add),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      final chat = find.byIcon(Icons.chat_bubble_outline_rounded);
      final outing = find.byIcon(Icons.calendar_month_outlined);
      final voting = find.byIcon(Icons.poll_outlined);
      for (final (locale, brightness) in [
        ('en', Brightness.light),
        ('ar', Brightness.dark),
        ('ar', Brightness.light),
        ('en', Brightness.dark),
      ]) {
        await show(locale, brightness, (chat: 105, outings: 2, voting: 1));
        final l10n = L10n(Locale(locale));
        expect(find.text(l10n.digits('99+')), findsOneWidget);
        expect(find.byTooltip(l10n.groupUnreadMessages(105)), findsOneWidget);
        expect(
          tester.getCenter(chat).dx.compareTo(tester.getCenter(voting).dx),
          locale == 'ar' ? 1 : -1,
        );
        await tester.tap(chat);
        await tester.tap(outing);
        await tester.tap(voting);
        expect(taps.skip(taps.length - 3), [
          GroupActivityKind.chat,
          GroupActivityKind.outing,
          GroupActivityKind.voting,
        ]);
        await show(locale, brightness, (chat: 0, outings: 2, voting: 0));
        expect(chat, findsNothing);
        expect(outing, findsOneWidget);
        expect(voting, findsNothing);
        await show(locale, brightness, (chat: 0, outings: 0, voting: 0));
        expect(find.byType(IconButton), findsNothing);
        expect(tester.getSize(find.byType(GroupActivityIndicators)), Size.zero);
      }
    },
  );

  test(
    'cached counters and offline views survive restart and reconcile by group',
    () async {
      SharedPreferences.setMockInitialValues({});
      final snapshots = OfflineSnapshots(
        await SharedPreferences.getInstance(),
        () => 'reader',
        'https://test.invalid',
      );
      final repository = _Repository();
      var state = _State(snapshots, repository);
      state.applyActivityList([_group(_activity)], 0);
      expect(state.activityFor('group'), (chat: 3, outings: 2, voting: 2));
      const outingView = GroupActivityView(
        kind: GroupActivityKind.outing,
        outingId: 'outing',
        groupId: 'group',
      );
      await state.recordActivityView(outingView);
      await state.recordActivityView(outingView);
      expect(state.activityFor('group'), (chat: 3, outings: 1, voting: 2));
      state.dispose();

      state = _State(snapshots, repository)..restoreActivityViews();
      state.applyActivityList([_group(_activity)], 0);
      expect(state.activityFor('group'), (chat: 3, outings: 1, voting: 2));
      expect(repository.sent, isEmpty);
      repository.server['group'] = const GroupActivity([
        GroupActivityItem(
          outingId: 'outing',
          title: 'Dinner',
          messages: 3,
          unseenOuting: false,
          votingRound: 1,
        ),
        GroupActivityItem(
          outingId: 'other',
          title: 'Coffee',
          messages: 0,
          unseenOuting: true,
          votingRound: 1,
        ),
      ]);
      await state.synchronizeActivity({'group'}, 'reader');
      expect(repository.sent, hasLength(1));
      expect(state.hasPendingActivity, isFalse);
      expect(snapshots.readActivityViews(), isEmpty);
      expect(state.activityFor('group'), (chat: 3, outings: 1, voting: 2));
      await state.synchronizeActivity({'group'}, 'reader');
      expect(repository.sent, hasLength(1));
      expect(state.activityFor('group'), (chat: 3, outings: 1, voting: 2));
      state.dispose();
    },
  );
}
