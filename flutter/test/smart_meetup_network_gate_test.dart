import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:provider/provider.dart';
import 'package:yalla_5roga/core/localization/l10n.dart';
import 'package:yalla_5roga/core/network/app_sync_provider.dart';
import 'package:yalla_5roga/core/network/network_info.dart';
import 'package:yalla_5roga/core/responsive/responsive.dart';
import 'package:yalla_5roga/features/smart_meetup/presentation/widgets/smart_meetup_network_gate.dart';

void main() {
  testWidgets('blocks entry when connectivity drops before sync notices', (
    tester,
  ) async {
    const l = L10n(Locale('en'));
    final network = _Network();
    final sync = _Sync(network);
    addTearDown(sync.dispose);
    var opened = false;

    await tester.pumpWidget(
      ChangeNotifierProvider<AppSyncProvider>.value(
        value: sync,
        child: GetMaterialApp(
          locale: l.locale,
          supportedLocales: L10n.supportedLocales,
          localizationsDelegates: const [L10n.delegate],
          builder: (context, child) {
            Responsive.init(context);
            return child!;
          },
          home: Scaffold(
            body: Builder(
              builder: (context) => TextButton(
                onPressed: () async {
                  opened = await requireSmartMeetupNetwork(context);
                },
                child: Text(l.smartMeetup),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final button = find.widgetWithText(TextButton, l.smartMeetup);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text(l.smartMeetupNetworkRequired), findsOneWidget);
    await tester.tap(find.text(l.ok));
    await tester.pumpAndSettle();
    expect(opened, isFalse);

    network.connected = true;
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.byType(AlertDialog), findsNothing);
    expect(opened, isTrue);
  });
}

class _Sync extends ChangeNotifier implements AppSyncProvider {
  _Sync(this.network);

  @override
  final NetworkInfoImpl network;
  @override
  SyncStatus get status => SyncStatus.idle;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Network extends Fake implements NetworkInfoImpl {
  bool connected = false;

  @override
  Future<bool> get isConnected async => connected;
}
