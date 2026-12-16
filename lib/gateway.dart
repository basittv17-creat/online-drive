import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'package:firebase_database/firebase_database.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_app_check/firebase_app_check.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:cloud_functions/cloud_functions.dart';
import 'package:shared_preferences/shared_preferences.dart';

typedef Data = Map<String, dynamic>;
const local = bool.fromEnvironment('LOCAL', defaultValue: true);
const emulator = bool.fromEnvironment('EMULATOR');
const maps = bool.fromEnvironment('MAPS');
const host = String.fromEnvironment('HOST', defaultValue: '127.0.0.1');

class Gateway {
  late SharedPreferences prefs;
  late String uid;
  final subscriptions = <StreamSubscription<dynamic>>[];
  final client = HttpClient()..connectionTimeout = const Duration(seconds: 5);
  Future<void> init() async {
    prefs = await SharedPreferences.getInstance();
    if (local) {
      uid =
          prefs.getString('localId') ??
          List.generate(
            24,
            (_) => Random.secure().nextInt(16).toRadixString(16),
          ).join();
      await prefs.setString('localId', uid);
      return;
    }
    if (Firebase.apps.isEmpty) await Firebase.initializeApp();
    if (emulator) {
      await FirebaseAuth.instance.useAuthEmulator(host, 9099);
      FirebaseFunctions.instance.useFunctionsEmulator(host, 5001);
    } else {
      await FirebaseAppCheck.instance.activate();
    }
    final auth = FirebaseAuth.instance;
    uid = (auth.currentUser ?? (await auth.signInAnonymously()).user!).uid;
    if (!emulator) await auth.currentUser!.getIdToken(true);
  }

  String? connection;
  Future<void> availability(Data data) async {
    if (local || emulator) return;
    final ref = FirebaseDatabase.instance.ref('connections/$uid');
    if (data['online'] == true) {
      final nonce =
          connection ??
          List.generate(
            24,
            (_) => Random.secure().nextInt(16).toRadixString(16),
          ).join();
      await ref.onDisconnect().remove().timeout(const Duration(seconds: 5));
      await ref.set(nonce).timeout(const Duration(seconds: 5));
      data['session'] = connection = nonce;
    } else if (connection != null) {
      connection = null;
      await ref.remove().timeout(const Duration(seconds: 5));
    }
  }

  Future<Data> send(String op, [Data args = const {}]) async {
    final data = {'op': op, ...args};
    if (op == 'presence') await availability(data);
    if (local) {
      if (!['127.0.0.1', '10.0.2.2', 'localhost'].contains(host)) {
        throw 'invalid';
      }
      final req = await client.postUrl(Uri.http('$host:8787', '/'));
      req.headers.set('Content-Type', 'application/json');
      req.add(utf8.encode(jsonEncode({...data, 'uid': uid})));
      final response = await req.close().timeout(const Duration(seconds: 8));
      final body = jsonDecode(await utf8.decoder.bind(response).join()) as Data;
      if (body.containsKey('error')) throw body['error'];
      return body;
    }
    try {
      final result = await FirebaseFunctions.instance
          .httpsCallable('drive')
          .call(data);
      return jsonDecode(jsonEncode(result.data)) as Data;
    } on FirebaseFunctionsException catch (e) {
      throw e.message ?? 'retry';
    }
  }

  Future<void> alerts(void Function() refresh) async {
    if (local || emulator || subscriptions.isNotEmpty) return;
    final f = FirebaseMessaging.instance;
    await f.requestPermission();
    subscriptions.add(FirebaseMessaging.onMessage.listen((_) => refresh()));
    subscriptions.add(
      FirebaseMessaging.onMessageOpenedApp.listen((_) => refresh()),
    );
    subscriptions.add(
      f.onTokenRefresh.listen((t) async {
        try {
          await send('token', {'token': t});
        } catch (_) {}
      }),
    );
    final token = await f.getToken();
    if (token != null) await send('token', {'token': token});
  }

  Future<void> clear() async {
    for (final s in subscriptions) {
      await s.cancel();
    }
    subscriptions.clear();
    await prefs.remove('localId');
    connection = null;
    if (!local) await FirebaseAuth.instance.signOut();
  }
}
