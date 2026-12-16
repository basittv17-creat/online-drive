import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:online_drive/gateway.dart';
import 'package:online_drive/main.dart';

class RideFixture extends Gateway {
  String stage = 'active';
  String? sent;
  @override
  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    uid = 'passenger';
  }

  @override
  Future<Data> send(String op, [Data args = const {}]) async {
    if (op == 'reject') stage = 'rejected';
    if (op == 'reconnect') stage = 'waiting';
    if (op == 'accept') {
      expect(args['price'], 35000);
      expect(args['version'], 5);
      stage = 'confirmed';
    }
    if (op == 'chat') sent = args['text'];
    final confirmed = stage == 'confirmed';
    final changed = stage == 'changed';
    return {
      'me': {'name': 'Ali', 'role': 'passenger', 'service': 'PK_LHE'},
      'ride': {
        'id': 'ride',
        'state': confirmed ? 'confirmed' : 'searching',
        'driver': 'Bilal',
        'from': [31.52, 74.35],
        'to': [31.53, 74.36],
        'vehicle': 'car',
        'digits': 2,
        'currency': 'PKR',
        'price': 35000,
        'messages': [
          if (sent != null) {'mine': true, 'text': sent}
        ],
        'offers': [
          {
            'who': 'd',
            'name': 'Bilal',
            'state': changed ? 'active' : stage,
            'distance': 1.2,
            'price': changed ? 35000 : 30000,
            'version': changed ? 5 : 2,
            'available': true,
            'reconnectable': stage == 'rejected',
            'tries': stage == 'waiting' || changed ? 1 : 0,
            if (changed) 'previous': [30000]
          }
        ]
      }
    };
  }
}

void main() {
  testWidgets(
      'reconnect waits, revised fare needs approval, confirmed chat sends text',
      (tester) async {
    SharedPreferences.setMockInitialValues({'ur': false});
    final api = RideFixture();
    tester.view.physicalSize = const Size(430, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(Drive(gateway: api));
    await tester.pumpAndSettle();
    Future<void> tap(String s) async {
      await tester.ensureVisible(find.text(s).first);
      await tester.tap(find.text(s).first);
      await tester.pumpAndSettle();
    }

    await tap('Reject');
    await tap('Rejected');
    await tap('Reconnect');
    expect(find.text('Private chat'), findsNothing);
    expect(find.text('Waiting for reply'), findsOneWidget);
    api.stage = 'changed';
    await tester.pump(const Duration(seconds: 8));
    await tester.pumpAndSettle();
    expect(find.text('300.00 PKR'), findsOneWidget);
    expect(find.text('350.00 PKR'), findsOneWidget);
    await tap('Accept');
    await tap('Private chat');
    await tester.enterText(find.byType(TextField), 'سلام');
    await tap('Send');
    expect(find.text('سلام'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
