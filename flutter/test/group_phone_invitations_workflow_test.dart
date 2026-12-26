import 'package:dartz/dartz.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:yalla_5roga/core/config/app_config.dart';
import 'package:yalla_5roga/core/error/failures.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/groups/domain/entities/create_group_result.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_invitee_lookup.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_role.dart';
import 'package:yalla_5roga/features/groups/domain/repositories/groups_repository.dart';
import 'package:yalla_5roga/features/groups/domain/services/group_invite_message_builder.dart';
import 'package:yalla_5roga/features/groups/presentation/providers/groups_provider.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/create_group_form.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_members_section.dart';
import 'package:yalla_5roga/features/groups/presentation/widgets/group_whatsapp_share_sheet.dart';
import 'package:yalla_5roga/features/shell/presentation/providers/shell_provider.dart';

const _driveUrl =
    'https://drive.google.com/drive/folders/19yohCMPJr9UcoA8UvzYYcxw2-g-euy-W';

class _FakeGroupsRepo extends Fake implements GroupsRepository {
  final lookupCalls = <List<String>>[];
  final createKeys = <String>[];
  final createPhones = <List<String>>[];
  bool failLookup = false;
  bool failFirstCreate = false;
  int _creates = 0;

  @override
  Future<Either<Failure, GroupInviteeLookupSummary>> lookupInvitees(
    List<String> phones,
  ) async {
    lookupCalls.add(List.from(phones));
    if (failLookup) return const Left(NetworkFailure('offline'));
    return Right(
      GroupInviteeLookupSummary(
        appDownloadUrl: _driveUrl,
        total: 2,
        registered: 1,
        unregistered: 1,
        excludedSelf: 0,
        invalid: 0,
        results: [
          for (final p in phones)
            GroupInviteeLookupItem(
              input: p,
              phone: p,
              valid: true,
              isSelf: p == '+201099999999',
              registered: p == '+201011111111',
            ),
        ],
      ),
    );
  }

  @override
  Future<Either<Failure, CreateGroupResult>> createGroupWithInvitations(
    Group group, {
    required String createRequestKey,
    required List<String> inviteePhones,
  }) async {
    _creates++;
    createKeys.add(createRequestKey);
    createPhones.add(List.from(inviteePhones));
    if (failFirstCreate && _creates == 1) {
      return const Left(NetworkFailure('timeout'));
    }
    final created = group.copyWith(id: 'grp-1', cuserRole: GroupRole.owner);
    return Right(
      CreateGroupResult(
        group: created,
        replayed: _creates > 1,
        totalInvites: inviteePhones.length,
        registeredCount: inviteePhones.contains('+201011111111') ? 1 : 0,
        unregisteredCount: inviteePhones.contains('+201022222222') ? 1 : 0,
        appDownloadUrl: _driveUrl,
        unregisteredItems: [
          if (inviteePhones.contains('+201022222222'))
            const UnregisteredGroupInvitee(phone: '+201022222222'),
        ],
      ),
    );
  }
}

Widget _wrap(
  Widget child, {
  Locale locale = const Locale('en'),
  bool dark = false,
  bool scrollable = true,
}) {
  return GetMaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      L10n.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: dark ? AppTheme.dark(locale) : AppTheme.light(locale),
    home: Scaffold(body: scrollable ? SingleChildScrollView(child: child) : child),
  );
}

void main() {
  setUp(() {
    AppConfig.initialize(AppConfig.testing(downloadUrl: _driveUrl));
  });

  group('GroupInviteMessageBuilder', () {
    test('builds exact Arabic and English templates with Google Drive URL', () {
      final ar = GroupInviteMessageBuilder.buildMessage(
        inviterName: 'محمد',
        groupName: 'Weekend Friends',
        isArabic: true,
        downloadUrl: _driveUrl,
      );
      expect(ar, contains('🎉 يلا خروجة!'));
      expect(ar, contains('محمد عازمك تنضم لجروب Weekend Friends على يلا خروجة.'));
      expect(ar, contains(_driveUrl));
      expect(ar, isNot(contains('play.google.com')));
      expect(ar, isNot(contains('+20')));

      final en = GroupInviteMessageBuilder.buildMessage(
        inviterName: 'Mohamed',
        groupName: 'Weekend Friends',
        isArabic: false,
        downloadUrl: _driveUrl,
      );
      expect(en, contains('🎉 Join us on Yalla 5roga!'));
      expect(en, contains('Mohamed invited you to join Weekend Friends.'));
      expect(en, contains(_driveUrl));
      expect(en, isNot(contains('play.google.com')));

      final uri = GroupInviteMessageBuilder.buildWhatsAppUri(
        phone: '01012345678',
        message: en,
      );
      expect(uri, isNotNull);
      expect(uri!.host, 'wa.me');
      expect(uri.path, '/201012345678');
      expect(uri.queryParameters['text'], en);
    });
  });

  group('GroupsProvider pre-creation lookup and idempotent creation', () {
    test('deduplicates, excludes self, and reuses create_request_key on retry', () async {
      final repo = _FakeGroupsRepo()..failFirstCreate = true;
      final provider = GroupsProvider(repository: repo, shell: ShellProvider());
      provider.setCreatePhones([
        '01011111111',
        '+201011111111',
        '00201022222222',
        '01099999999', // self
      ]);
      expect(provider.createPhones.length, 3);
      await provider.lookupCreateInvitees(immediate: true);
      expect(provider.createPhones, ['+201011111111', '+201022222222']);
      expect(provider.createRegisteredCount, 1);
      expect(provider.createUnregisteredCount, 1);

      final first = await provider.createGroupWithInvitations(
        'Weekend Friends',
        ownerName: 'Mohamed',
      );
      expect(first, isNull);
      final retry = await provider.createGroupWithInvitations(
        'Weekend Friends',
        ownerName: 'Mohamed',
      );
      expect(retry, isNotNull);
      expect(repo.createKeys.length, 2);
      expect(repo.createKeys[0], repo.createKeys[1]);
      expect(retry!.unregisteredItems.single.phone, '+201022222222');
      // After success, create_request_key resets.
      await provider.createGroupWithInvitations('Second', ownerName: 'Mohamed');
      expect(repo.createKeys[2], isNot(repo.createKeys[0]));
    });
  });

  group('Widgets: CreateGroupForm, GroupWhatsAppShareSheet & GroupMembersSection', () {
    testWidgets('shows verification summary, badges, and primary invite CTA', (tester) async {
      await tester.pumpWidget(
        _wrap(
          CreateGroupForm(
            formKey: GlobalKey<FormState>(),
            nameController: TextEditingController(text: 'Weekend Friends'),
            bioController: TextEditingController(),
            phoneController: TextEditingController(),
            image: null,
            phones: const ['+201011111111', '+201022222222'],
            creating: false,
            callingCode: '+20',
            onPickImage: () {},
            onPickContacts: () {},
            onCallingCode: (_) {},
            onAddPhone: () {},
            onRemovePhone: (_) {},
            onCreate: () {},
              lookupResults: const {
              '+201011111111': GroupInviteeLookupItem(
                input: '+201011111111',
                phone: '+201011111111',
                valid: true,
                isSelf: false,
                registered: true,
              ),
              '+201022222222': GroupInviteeLookupItem(
                input: '+201022222222',
                phone: '+201022222222',
                valid: true,
                isSelf: false,
                registered: false,
              ),
            },
          ),
          scrollable: false,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('2 selected friends'), findsOneWidget);
      expect(find.text('1 already use Yalla 5roga.'), findsOneWidget);
      expect(find.text('1 need a WhatsApp invitation.'), findsOneWidget);
      expect(find.text('Registered'), findsOneWidget);
      expect(find.text('Not Registered'), findsOneWidget);
      expect(find.text('Create Group & Send Invitations'), findsOneWidget);
    });

    testWidgets('WhatsApp share sheet handles multi-share, individual launch, and fallback', (tester) async {
      String? sharedText;
      Uri? launchedUri;
      String? copiedText;
      var doneCalled = false;

      await tester.pumpWidget(
        _wrap(
          GroupWhatsAppShareSheet(
            groupName: 'Weekend Friends',
            inviterName: 'Mohamed',
            downloadUrl: _driveUrl,
            invitees: const [
              UnregisteredGroupInvitee(phone: '+201022222222', displayName: 'Ali'),
            ],
            onShareMultiple: (msg) async => sharedText = msg,
            onLaunchWhatsApp: (uri) async {
              launchedUri = uri;
              return false; // Simulate WhatsApp not installed -> fallback copy
            },
            onCopyMessage: (msg) async => copiedText = msg,
            onDone: () => doneCalled = true,
          ),
          locale: const Locale('ar'),
          dark: true,
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.text('مشاركة مع أكثر من صديق'));
      await tester.pumpAndSettle();
      expect(sharedText, contains(_driveUrl));

      await tester.tap(find.text('واتساب'));
      await tester.pumpAndSettle();
      expect(launchedUri?.host, 'wa.me');
      expect(launchedUri?.path, '/201022222222');
      expect(copiedText, contains(_driveUrl));

      await tester.tap(find.text('تم — الذهاب إلى الجروب'));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(doneCalled, isTrue);
    });

    testWidgets('separates accepted members from pending invites and masks private phones', (tester) async {
      var reshared = false;
      var revoked = false;
      await tester.pumpWidget(
        _wrap(
          GroupMembersSection(
            members: const [
              GroupMember(
                id: 'u1',
                name: 'Mohamed',
                avatar: '',
                role: GroupRole.owner,
              ),
              GroupMember(
                id: 'inv-1',
                name: 'Sara',
                avatar: '',
                isPending: true,
                isRegistered: true,
                phone: null,
                phoneMasked: '+20 •••• ••11',
              ),
              GroupMember(
                id: 'inv-2',
                name: '',
                avatar: '',
                isPending: true,
                isRegistered: false,
                phone: '+201022222222',
              ),
            ],
            canManage: true,
            onAddMember: () {},
            onRemoveMember: (_) => revoked = true,
            onReshareAllUnregistered: () => reshared = true,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Mohamed'), findsOneWidget);
      expect(find.text('Owner'), findsOneWidget);
      expect(find.text('Pending Invitations (2)'), findsOneWidget);
      expect(find.text('Registered user — awaiting response'), findsOneWidget);
      expect(find.text('Not registered — awaiting registration'), findsOneWidget);
      expect(find.text('+20 •••• ••11'), findsOneWidget);

      await tester.tap(find.text('Reshare on WhatsApp'));
      await tester.pumpAndSettle();
      expect(reshared, isTrue);

      await tester.tap(find.byTooltip('Revoke').first);
      await tester.pumpAndSettle();
      expect(revoked, isTrue);
    });
  });
}
