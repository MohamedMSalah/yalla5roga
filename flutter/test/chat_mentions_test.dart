import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/core/theme/app_theme.dart';
import 'package:yalla_5roga/features/chat/presentation/providers/chat_mentions.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_composer.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_picker.dart';
import 'package:yalla_5roga/features/chat/presentation/widgets/outing_chat_mention_text.dart';
import 'package:yalla_5roga/features/groups/domain/entities/group_member.dart';

Widget _wrap({
  required Widget child,
  Locale locale = const Locale('en'),
  ThemeMode themeMode = ThemeMode.light,
}) {
  return MaterialApp(
    locale: locale,
    supportedLocales: const [Locale('en'), Locale('ar')],
    localizationsDelegates: const [
      L10n.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    theme: AppTheme.light(locale),
    darkTheme: AppTheme.dark(locale),
    themeMode: themeMode,
    builder: (context, widget) {
      Responsive.init(context);
      return widget!;
    },
    home: Scaffold(body: child),
  );
}

void main() {
  test(
    'insertChatMention inserts at start, middle, and end preserving text and cursor',
    () {
      final atStart = insertChatMention(
        text: 'hello',
        replaceStart: 0,
        replaceEnd: 0,
        memberId: 'u1',
        displayName: 'Ahmed',
        existingMentions: const [],
      );
      expect(atStart.text, '@Ahmed hello');
      expect(atStart.cursor, 7);

      final inMiddle = insertChatMention(
        text: 'Hey  there',
        replaceStart: 4,
        replaceEnd: 4,
        memberId: 'u2',
        displayName: 'Sara',
        existingMentions: const [],
      );
      expect(inMiddle.text, 'Hey @Sara there');
      expect(inMiddle.cursor, 10);

      final atEnd = insertChatMention(
        text: 'Meet',
        replaceStart: 4,
        replaceEnd: 4,
        memberId: 'u3',
        displayName: 'Omar',
        existingMentions: const [],
      );
      expect(atEnd.text, 'Meet @Omar ');
      expect(atEnd.cursor, 11);
    },
  );

  test(
    'duplicate display names preserve distinct IDs and deleting either drops only that span',
    () {
      final first = insertChatMention(
        text: '',
        replaceStart: 0,
        replaceEnd: 0,
        memberId: 'u1',
        displayName: 'Ahmed',
        existingMentions: const [],
      );
      final both = insertChatMention(
        text: first.text,
        replaceStart: first.cursor,
        replaceEnd: first.cursor,
        memberId: 'u2',
        displayName: 'Ahmed',
        existingMentions: first.mentions,
      );
      expect(both.text, '@Ahmed @Ahmed ');
      expect(encodeChatMentions(both.text, both.mentions), '<@u1|Ahmed> <@u2|Ahmed>');

      // Delete FIRST "@Ahmed " with cursor at 0 -> only u2 should remain.
      final afterDeleteFirst = retainChatMentions(
        both.text,
        '@Ahmed ',
        both.mentions,
        previousCursor: 7,
        nextCursor: 0,
      );
      expect(afterDeleteFirst.length, 1);
      expect(afterDeleteFirst.single.id, 'u2');
      expect(encodeChatMentions('@Ahmed ', afterDeleteFirst), '<@u2|Ahmed>');

      // Delete SECOND "@Ahmed " -> only u1 should remain.
      final afterDeleteSecond = retainChatMentions(
        both.text,
        '@Ahmed ',
        both.mentions,
        previousCursor: 14,
        nextCursor: 7,
      );
      expect(afterDeleteSecond.length, 1);
      expect(afterDeleteSecond.single.id, 'u1');
      expect(encodeChatMentions('@Ahmed ', afterDeleteSecond), '<@u1|Ahmed>');
    },
  );

  test(
    'editing inside or adjacent to a mention invalidates the stale user ID',
    () {
      final inserted = insertChatMention(
        text: '',
        replaceStart: 0,
        replaceEnd: 0,
        memberId: 'u1',
        displayName: 'Ahmed',
        existingMentions: const [],
      );

      expect(
        retainChatMentions(inserted.text, '@Ahme ', inserted.mentions),
        isEmpty,
      );
      expect(
        retainChatMentions(inserted.text, '@Ahmeds ', inserted.mentions),
        isEmpty,
      );
      expect(
        retainChatMentions(inserted.text, 'x@Ahmed ', inserted.mentions),
        isEmpty,
      );
    },
  );

  for (final (locale, themeMode) in [
    (const Locale('en'), ThemeMode.light),
    (const Locale('ar'), ThemeMode.dark),
  ]) {
    testWidgets(
      'MessageComposer keeps @ button on physical LEFT in ${locale.languageCode} (${themeMode.name})',
      (tester) async {
        final controller = TextEditingController();
        final focusNode = FocusNode();
        addTearDown(() {
          controller.dispose();
          focusNode.dispose();
        });

        await tester.pumpWidget(
          _wrap(
            locale: locale,
            themeMode: themeMode,
            child: Align(
              alignment: Alignment.bottomCenter,
              child: MessageComposer(
                closed: false,
                controller: controller,
                focusNode: focusNode,
                hintText: 'Write a message',
                chatClosedLabel: 'Closed',
                chatClosedHint: 'Hint',
                onMention: () {},
                onSend: () {},
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        final mentionButton = find.byKey(const ValueKey('chat_mention_button'));
        final textField = find.byType(TextField);
        expect(mentionButton, findsOneWidget);
        expect(textField, findsOneWidget);

        final mentionRect = tester.getRect(mentionButton);
        final fieldRect = tester.getRect(textField);
        expect(mentionRect.center.dx, lessThan(fieldRect.center.dx));
        expect(mentionRect.width, greaterThanOrEqualTo(48));
        expect(mentionRect.height, greaterThanOrEqualTo(48));
      },
    );
  }

  testWidgets(
    'OutingChatMentionPicker handles loading, error+retry, empty, and search states',
    (tester) async {
      var retried = false;
      String? lastSearch;
      GroupMember? selected;
      final members = [
        const GroupMember(id: 'u1', name: 'Ahmed', avatar: ''),
        const GroupMember(id: 'u2', name: 'Ahmed', avatar: ''),
      ];

      await tester.pumpWidget(
        _wrap(
          child: OutingChatMentionPicker(
            members: const [],
            title: 'Mention someone',
            emptyLabel: 'No other participants',
            isLoading: true,
            onSelected: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('Loading participants...'), findsOneWidget);

      await tester.pumpWidget(
        _wrap(
          child: OutingChatMentionPicker(
            members: const [],
            title: 'Mention someone',
            emptyLabel: 'No other participants',
            errorMessage: 'Could not load participants.',
            onRetry: () => retried = true,
            onSelected: (_) {},
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Retry'));
      expect(retried, isTrue);

      await tester.pumpWidget(
        _wrap(
          child: OutingChatMentionPicker(
            members: const [],
            title: 'Mention someone',
            emptyLabel: 'No matching participants',
            showSearch: true,
            onSearchChanged: (value) => lastSearch = value,
            onSelected: (_) {},
          ),
        ),
      );
      await tester.pump();
      expect(find.text('No matching participants'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('mention_search_field')),
        'Ah',
      );
      expect(lastSearch, 'Ah');

      await tester.pumpWidget(
        _wrap(
          child: OutingChatMentionPicker(
            members: members,
            title: 'Mention someone',
            emptyLabel: 'No other participants',
            onSelected: (member) => selected = member,
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.byKey(const ValueKey('mention_option_u2')));
      expect(selected?.id, 'u2');
    },
  );

  testWidgets(
    'OutingChatMentionText renders canonical mentions and legacy messages safely',
    (tester) async {
      final members = [
        const GroupMember(id: 'u1', name: 'Ahmed Ali', avatar: ''),
        const GroupMember(id: 'u2', name: 'Ahmed Samir', avatar: ''),
      ];
      await tester.pumpWidget(
        _wrap(
          child: Column(
            children: [
              OutingChatMentionText(
                text: 'Hi <@u1|Ahmed> and <@u2|Ahmed>',
                members: members,
                style: const TextStyle(color: Colors.black),
                mentionStyle: const TextStyle(
                  color: Colors.purple,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const OutingChatMentionText(
                text: 'Legacy message without metadata',
                members: [],
                style: TextStyle(color: Colors.black),
                mentionStyle: TextStyle(color: Colors.purple),
              ),
            ],
          ),
        ),
      );
      await tester.pump();
      expect(
        find.textContaining('@Ahmed Ali', findRichText: true),
        findsOneWidget,
      );
      expect(
        find.textContaining('@Ahmed Samir', findRichText: true),
        findsOneWidget,
      );
      expect(find.text('Legacy message without metadata'), findsOneWidget);
    },
  );
}
