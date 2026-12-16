import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:online_drive/main.dart';
import 'package:online_drive/places.dart';
import 'package:online_drive/gateway.dart';
import 'package:shared_preferences/shared_preferences.dart';

class Pilot extends Gateway {
  Data? saved;
  @override
  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    uid = 'fixture';
  }

  @override
  Future<Data> send(String op, [Data args = const {}]) async {
    if (op == 'register') saved = args;
    return {
      'cities': {
        'PK_LHE': {
          'name': 'Lahore',
          'country': 'PK',
          'center': [31.52, 74.35],
        },
      },
      'me': saved == null ? null : {...saved!, 'service': 'PK_LHE'},
      'requests': [],
    };
  }
}

void main() {
  for (final driver in [false, true]) {
    testWidgets('minimal registration and dashboard for driver=$driver', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({'ur': false});
      final pilot = Pilot();
      await tester.pumpWidget(Drive(gateway: pilot));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pumpAndSettle();
      await tester.tap(
        find.textContaining(driver ? 'Driver mode' : 'Passenger mode'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Ali');
      await tester.ensureVisible(find.text('Save'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        pilot.saved!.keys,
        unorderedEquals([
          'name',
          'city',
          'role',
          if (driver) ...['service', 'vehicle'],
        ]),
      );
      expect(find.text(driver ? 'Online' : 'Pickup'), findsOneWidget);
      if (!driver) {
        final map = find.byType(Places);
        await tester.ensureVisible(map);
        await tester.tap(map);
        await tester.pumpAndSettle();
        expect(find.text('31.52000, 74.35000'), findsOneWidget);
        await tester.tap(find.text('Destination'));
        await tester.pumpAndSettle();
        await tester.tapAt(tester.getCenter(map) + const Offset(20, 20));
        await tester.pumpAndSettle();
        final findRide = find.text('Find a ride');
        await tester.ensureVisible(findRide);
        await tester.pumpAndSettle();
        await tester.tap(findRide);
        await tester.pumpAndSettle();
        expect(find.text('Confirm pickup and destination?'), findsOneWidget);
        await tester.tap(find.text('No'));
        await tester.pumpAndSettle();
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
