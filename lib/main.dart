import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:geolocator/geolocator.dart';
import 'fare.dart';
import 'gateway.dart';
import 'places.dart';

void main() => runApp(const Drive());
const green = Color(0xff13794a);
const dark = Color(0xff123b2e);

class Drive extends StatefulWidget {
  const Drive({super.key, this.gateway});
  final Gateway? gateway;
  @override
  State<Drive> createState() => _DriveState();
}

class _DriveState extends State<Drive> with WidgetsBindingObserver {
  late final api = widget.gateway ?? Gateway();
  final messenger = GlobalKey<ScaffoldMessengerState>();
  final nav = GlobalKey<NavigatorState>();
  final name = TextEditingController(), message = TextEditingController();
  final prices = <String, TextEditingController>{};
  final roads = <String, List?>{};
  final checked = <String>{};
  Timer? timer;
  Data data = {};
  Data? get me => data['me'];
  Data? get ride => data['ride'];
  Data get cities => data['cities'] ?? {};
  bool get driver => me?['role'] == 'driver';
  bool get online => data['online'] == true;
  bool ur = true,
      ready = false,
      loading = true,
      busy = false,
      refreshing = false,
      foreground = true,
      rejected = false,
      picking = true,
      failed = false,
      locating = false,
      alertsStarted = false;
  String? role, city, service;
  String vehicle = 'car', page = 'home', gps = '', failure = '';
  List? from, to, manual;
  List history = [];
  DateTime pulse = DateTime(2000);
  String l(String a, String b) => ur ? a : b;
  Map<String, String> get vehicles => {
        'bike': l('موٹر سائیکل', 'Bike'),
        'rickshaw': l('رکشا', 'Rickshaw'),
        'car': l('کار', 'Car'),
        'van': l('سوزوکی / وین', 'Van'),
        'bus': l('بس', 'Bus'),
      };
  String state(String s) =>
      <String, String>{
        'confirmed': l(
          'رائیڈ کنفرم • ڈرائیور آ رہا ہے',
          'Confirmed • Driver approaching',
        ),
        'arrived': l('ڈرائیور پہنچ گیا', 'Driver arrived'),
        'travelling': l('سفر جاری', 'Travelling'),
        'destination': l('منزل پر پہنچ گئے', 'At destination'),
        'completed': l('مکمل', 'Completed'),
        'cancelled': l('منسوخ', 'Cancelled'),
        'searching': l('تلاش جاری', 'Searching'),
        'expired': l('وقت ختم', 'Expired'),
        'busy': l('دستیاب نہیں', 'Unavailable'),
        'active': l('موجودہ آفر', 'Active offer'),
        'waiting': l('درخواست بھیجی گئی — جواب کا انتظار', 'Waiting for reply'),
        'declined': l('ڈرائیور نے انکار کر دیا', 'Driver declined'),
        'withdrawn': l('واپس لی گئی', 'Withdrawn'),
        'rejected': l('مسترد شدہ', 'Rejected'),
        'invited': l('نئی درخواست', 'New request'),
        'limit': l(
          'حد پوری ہو گئی، کچھ دیر بعد کوشش کریں',
          'Limit reached, try later',
        ),
        'area': l('یہ مقام فعال شہر میں نہیں', 'Outside active area'),
        'stale': l('حالت بدل گئی، دوبارہ دیکھیں', 'Status changed, refresh'),
        'invalid': l('درست معلومات درج کریں', 'Check your input'),
        'suspended': l('اکاؤنٹ معطل ہے', 'Account suspended'),
        'pilot': l('آزمائشی رسائی درکار ہے', 'Pilot access required'),
        'location': l('مقام منتخب کریں', 'Select a location'),
        'retry': l(
          'رابطہ نہیں ہوا، دوبارہ کوشش کریں',
          'Connection failed, retry',
        ),
      }[s] ??
      l('درخواست مکمل نہیں ہوئی', 'Request failed');

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    timer?.cancel();
    for (final s in api.subscriptions) {
      s.cancel();
    }
    for (final c in [name, message, ...prices.values]) {
      c.dispose();
    }
    api.client.close(force: true);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState s) {
    foreground = s == AppLifecycleState.resumed;
    if (s == AppLifecycleState.paused && online && driver) {
      api.send(
          'presence', {'online': false}).catchError((_) => <String, dynamic>{});
    }
    if (foreground && ready) refresh();
  }

  Future<void> start() async {
    timer?.cancel();
    setState(() {
      loading = true;
      ready = false;
      failed = false;
    });
    try {
      await api.init();
      ur = api.prefs.getBool('ur') ?? true;
      ready = true;
      await refresh();
      timer = Timer.periodic(const Duration(seconds: 8), (_) {
        if (foreground &&
            !busy &&
            (online ||
                ride != null ||
                (page != 'settings' && page != 'history'))) refresh();
      });
      if (!failed && me == null)
        await Future<void>.delayed(const Duration(milliseconds: 900));
      if (!failed && !driver && ride == null) unawaited(locate());
    } catch (e) {
      failed = true;
      failure = e.toString();
    }
    if (mounted)
      setState(() {
        loading = false;
      });
  }

  void toast(String text) {
    messenger.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  int revision = 0;
  Future<void> refresh() async {
    if (refreshing || !ready || !foreground) return;
    refreshing = true;
    final rev = revision;
    try {
      final next = await api.send('view');
      if (!mounted || rev != revision) return;
      final old = ride?['id'];
      final oldState = ride?['state'];
      final oldOffers = ride?['offers'] as List? ?? [];
      if (old != null &&
          next['ride'] == null &&
          oldState != null &&
          oldState != 'searching') {
        history = (await api.send('history'))['items'];
        if (!mounted || rev != revision) return;
        page = 'history';
      }
      setState(() {
        data = next;
        failed = next['suspended'] == true;
        if (failed) failure = 'suspended';
        if (rejected &&
            ride?['offers'] != null &&
            (ride!['offers'] as List).any((o) =>
                o['state'] == 'active' &&
                o['previous'] != null &&
                !oldOffers.any((prior) =>
                    prior['who'] == o['who'] &&
                    prior['version'] == o['version']))) {
          rejected = false;
        }
        if (old != ride?['id']) {
          rejected = false;
          message.clear();
          if (page == 'chat') page = 'home';
          if (old != null) {
            from = null;
            to = null;
            picking = true;
          }
        }
        if (cities.isNotEmpty) {
          if (!cities.containsKey(city)) city = cities.keys.first;
          if (!cities.containsKey(service)) service = city;
        }
        final ids = [for (final r in data['requests'] ?? []) r['id']];
        for (final id in prices.keys.where((k) => !ids.contains(k)).toList()) {
          final obsolete = prices.remove(id);
          WidgetsBinding.instance
              .addPostFrameCallback((_) => obsolete?.dispose());
        }
        roads.removeWhere((k, _) => !ids.contains(k));
        checked.removeWhere((k) => !ids.contains(k));
      });
      if (!failed && me != null && !alertsStarted) {
        alertsStarted = true;
        api.alerts(refresh).catchError((_) {
          toast(l('اطلاعات دستیاب نہیں', 'Notifications unavailable'));
        });
      }
      if (driver &&
          online &&
          DateTime.now().difference(pulse).inSeconds >= 24 &&
          !locating) {
        unawaited(presence(true, heartbeat: true));
      }
    } catch (e) {
      if (mounted && rev == revision)
        setState(() {
          failed = true;
          failure = e.toString();
        });
    } finally {
      refreshing = false;
    }
  }

  Future<bool> act(String op, [Data args = const {}]) async {
    if (busy) return false;
    setState(() {
      busy = true;
      revision++;
    });
    try {
      final result = await api.send(op, args);
      if (op == 'delete') {
        await api.clear();
        alertsStarted = false;
        role = null;
        data = {};
        page = 'home';
        name.clear();
        from = null;
        to = null;
        manual = null;
        roads.clear();
        history = [];
        message.clear();
        await start();
        return true;
      }
      if (op == 'history') {
        history = result['items'];
        page = 'history';
      }
      if (op == 'route') {
        roads[args['id']] = result['road'];
        checked.add(args['id']);
      }
      if (op == 'chat') message.clear();
      if (op == 'report' || op == 'block' || op == 'ack')
        toast(l('محفوظ ہو گیا', 'Saved'));
      if (op == 'ack') history = (await api.send('history'))['items'];
      while (refreshing) {
        await Future<void>.delayed(const Duration(milliseconds: 30));
      }
      await refresh();
      return true;
    } catch (e) {
      toast(state(e.toString()));
      await refresh();
      return false;
    } finally {
      if (mounted)
        setState(() {
          busy = false;
        });
    }
  }

  Future<List?> locate() async {
    if (locating || !foreground) return null;
    locating = true;
    try {
      if (!await Geolocator.isLocationServiceEnabled()) throw 'gps';
      var p = await Geolocator.checkPermission();
      if (p == LocationPermission.denied)
        p = await Geolocator.requestPermission();
      if (![
        LocationPermission.always,
        LocationPermission.whileInUse,
      ].contains(p)) throw 'denied';
      final pos = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          timeLimit: Duration(seconds: 10),
        ),
      );
      final result = [pos.latitude, pos.longitude];
      if (mounted)
        setState(() {
          gps = '';
          if (!driver && ride == null) from ??= result;
        });
      return result;
    } catch (_) {
      if (mounted)
        setState(() {
          gps = l(
            'GPS یا اجازت دستیاب نہیں۔ نقشے سے جگہ منتخب کریں۔',
            'GPS unavailable or denied. Choose a pin.',
          );
        });
      return null;
    } finally {
      locating = false;
    }
  }

  Future<void> presence(bool on, {bool heartbeat = false}) async {
    final pos = on ? manual ?? await locate() : null;
    if (!mounted || !foreground || busy) return;
    pulse = DateTime.now();
    if (on && pos == null && !heartbeat) return;
    await act('presence', {'online': on && pos != null, 'pos': pos});
  }

  Future<bool> confirm(String title) async =>
      await showDialog<bool>(
        context: nav.currentContext!,
        builder: (c) => AlertDialog(
          title: Text(title),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: Text(l('نہیں', 'No')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(l('ہاں', 'Yes')),
            ),
          ],
        ),
      ) ??
      false;
  Future<void> report(Data r) async {
    String text = '';
    final value = await showDialog<String>(
      context: nav.currentContext!,
      builder: (c) => AlertDialog(
        title: Text(l('مسئلے کی رپورٹ', 'Report issue')),
        content: TextField(maxLength: 500, onChanged: (v) => text = v),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, text),
            child: Text(l('بھیجیں', 'Send')),
          ),
        ],
      ),
    );
    if (value != null && value.trim().isNotEmpty)
      await act('report', {'id': r['id'], 'text': value});
  }

  Widget button(String title, VoidCallback? tap, [bool outline = false]) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: outline
            ? OutlinedButton(
                onPressed: busy ? null : tap,
                child: Text(title, textAlign: TextAlign.center),
              )
            : FilledButton(
                onPressed: busy ? null : tap,
                child: Text(title, textAlign: TextAlign.center),
              ),
      );
  Widget pair(Widget a, Widget b) => Row(
        children: [
          Expanded(child: a),
          const SizedBox(width: 8),
          Expanded(child: b),
        ],
      );
  Widget box(List<Widget> children) => Container(
        margin: const EdgeInsets.symmetric(vertical: 7),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(15),
          border: Border.all(color: const Color(0xffdce7e0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        ),
      );
  Widget status(String s) => Container(
        padding: const EdgeInsets.all(9),
        decoration: BoxDecoration(
          color: const Color(0xffe5f4eb),
          borderRadius: BorderRadius.circular(9),
        ),
        child: Text(
          s,
          textAlign: TextAlign.center,
          style: const TextStyle(color: dark, fontWeight: FontWeight.bold),
        ),
      );
  Widget field(String title, TextEditingController c, {bool number = false}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: TextField(
          controller: c,
          keyboardType: number
              ? const TextInputType.numberWithOptions(decimal: true)
              : TextInputType.text,
          decoration: InputDecoration(labelText: title),
        ),
      );
  Widget heading(String s) => Text(
        s,
        style: const TextStyle(
          fontSize: 20,
          fontWeight: FontWeight.bold,
          color: dark,
        ),
      );
  Widget money(Data r, int price) => Text(
        fare(price, r['digits'], r['currency']),
        textDirection: TextDirection.ltr,
        style: const TextStyle(
          fontSize: 25,
          color: green,
          fontWeight: FontWeight.bold,
        ),
      );
  Widget dropdown(
    String title,
    String? value,
    Map values,
    ValueChanged<String> select,
  ) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: DropdownButtonFormField<String>(
          decoration: InputDecoration(labelText: title),
          isExpanded: true,
          value: values.containsKey(value) ? value : null,
          items: [
            for (final k in values.keys)
              DropdownMenuItem<String>(
                  value: k, child: Text(values[k].toString())),
          ],
          onChanged: (v) {
            if (v != null) setState(() => select(v));
          },
        ),
      );
  Widget get logo => Center(
        child: Container(
          width: 86,
          height: 86,
          margin: const EdgeInsets.all(20),
          padding: const EdgeInsets.all(9),
          decoration: BoxDecoration(
            color: dark,
            borderRadius: BorderRadius.circular(22),
          ),
          child: const CustomPaint(painter: DriveLogo()),
        ),
      );
  List<Widget> welcome() {
    final names = {
      for (final k in cities.keys)
        k: '${cities[k]['name']} · ${cities[k]['country']}',
    };
    if (role == null)
      return [
        const SizedBox(height: 32),
        logo,
        const Text(
          'ONLINE DRIVE',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: 29,
            fontWeight: FontWeight.bold,
            color: dark,
          ),
        ),
        Text(
          l('آپ کا سفر، آپ کا انتخاب', 'Your ride, your choice'),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 22),
        if (!loading) ...[
          button(
            l('🚘 ڈرائیور موڈ', '🚘 Driver mode'),
            () => setState(() => role = 'driver'),
          ),
          button(
            l('👤 مسافر موڈ', '👤 Passenger mode'),
            () => setState(() => role = 'passenger'),
            true,
          ),
          Text(
            l(
              'مفت استعمال • نقد کرایہ • کوئی کمیشن نہیں',
              'Free • Cash fares • No commission',
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ];
    return [
      heading(
        role == 'driver'
            ? l('ڈرائیور رجسٹریشن', 'Driver registration')
            : l('مسافر رجسٹریشن', 'Passenger registration'),
      ),
      field(l('نام', 'Name'), name),
      dropdown(l('اپنا شہر', 'Home city'), city, names, (v) {
        city = v;
        service = v;
      }),
      if (role == 'driver') ...[
        dropdown(
          l('سروس دینے والا شہر', 'Service city'),
          service,
          names,
          (v) => service = v,
        ),
        dropdown(
          l('گاڑی کی قسم', 'Vehicle'),
          vehicle,
          vehicles,
          (v) => vehicle = v,
        ),
      ],
      if (names.isEmpty) status(l('کوئی شہر فعال نہیں', 'No active city')),
      button(
        l('محفوظ کریں', 'Save'),
        names.isEmpty
            ? null
            : () => act('register', {
                  'name': name.text,
                  'role': role,
                  'city': city,
                  if (role == 'driver') ...{
                    'service': service,
                    'vehicle': vehicle,
                  },
                }),
      ),
      button(l('واپس', 'Back'), () => setState(() => role = null), true),
    ];
  }

  List get center => cities[me?['service']]?['center'] ?? [0, 0];
  List<Widget> passengerHome() => [
        if (gps.isNotEmpty) status(gps),
        Places(
          center: from ?? center,
          points: [from, to],
          urdu: ur,
          onPin: (p) => setState(() {
            if (picking) {
              from = p;
            } else {
              to = p;
            }
          }),
        ),
        pair(
          button(
            l('پک اپ مقام', 'Pickup'),
            () => setState(() => picking = true),
            !picking,
          ),
          button(
            l('منزل', 'Destination'),
            () => setState(() => picking = false),
            picking,
          ),
        ),
        pair(
          Text(label(from), textDirection: TextDirection.ltr),
          Text(label(to), textDirection: TextDirection.ltr),
        ),
        button(l('موجودہ مقام استعمال کریں', 'Use current location'), () async {
          final p = await locate();
          if (p != null && mounted) setState(() => from = p);
        }, true),
        Wrap(
          spacing: 6,
          children: [
            for (final k in vehicles.keys)
              ChoiceChip(
                label: Text(vehicles[k]!),
                selected: vehicle == k,
                onSelected: (_) => setState(() => vehicle = k),
              ),
          ],
        ),
        button(
          l('رائیڈ تلاش کریں', 'Find a ride'),
          from == null || to == null
              ? null
              : () async {
                  if (await confirm(
                    l(
                      'پک اپ اور منزل درست ہیں؟',
                      'Confirm pickup and destination?',
                    ),
                  )) {
                    await act('search', {
                      'from': from,
                      'to': to,
                      'vehicle': vehicle,
                    });
                  }
                },
        ),
      ];
  List<Widget> driverHome() => [
        pair(
          button(l('آن لائن', 'Online'), () => presence(true), !online),
          button(l('آف لائن', 'Offline'), () => presence(false), online),
        ),
        if (gps.isNotEmpty) status(gps),
        if (!online) ...[
          Places(
            center: center,
            points: [null, null, manual],
            urdu: ur,
            onPin: (p) => setState(() => manual = p),
          ),
          Text(
            l(
              'نقشے پر اپنا مقام منتخب کریں یا GPS استعمال کریں',
              'Select your position or use GPS',
            ),
          ),
          if (manual != null)
            button(
              '${label(manual)} • GPS',
              () => setState(() => manual = null),
              true,
            ),
        ] else if (data['requests'].isEmpty)
          status(l('نئی درخواست کا انتظار', 'Waiting for requests')),
        for (final r in data['requests'] ?? []) request(r),
      ];
  Widget request(Data r) {
    final Data o = r['offer'];
    final String id = r['id'];
    final waiting = o['state'] == 'waiting';
    final args = {'id': id, 'version': o['version']};
    final input = prices.putIfAbsent(id, () => TextEditingController());
    final road = roads[id];
    return box([
      heading(waiting ? l('دوبارہ رابطہ', 'Reconnect') : state(o['state'])),
      Text("${l('مسافر', 'Passenger')} • ${r['passenger']}"),
      Text(
        "${label(r['from'])} → ${label(r['to'])}",
        textDirection: TextDirection.ltr,
      ),
      Places(center: r['from'], points: [r['from'], r['to']], urdu: ur),
      if (road != null)
        for (int i = 0; i < 3; i++)
          Text(
            '${[
              l("ڈرائیور سے مسافر", "To pickup"),
              l("مسافر سے منزل", "Trip"),
              l("کل", "Total")
            ][i]}  ${(road[i] / 1000).toStringAsFixed(2)} km',
          )
      else ...[
        if (checked.contains(id))
          Text(l('سڑک کا فاصلہ دستیاب نہیں', 'Road distance unavailable')),
        button(
          l('سڑک کے تین فاصلے دیکھیں', 'Show road distances'),
          () => act('route', args),
          true,
        ),
      ],
      if (o['price'] != null) money(r, o['price']),
      if (waiting)
        button(
          l('پہلی قیمت پر قبول کریں', 'Accept original fare'),
          () => act('accept', {...args, 'price': o['price']}),
        ),
      if (o['state'] != 'active') ...[
        field(
          "${l('اپنا کرایہ لکھیں', 'Your fare')} (${r['currency']})",
          input,
          number: true,
        ),
        button(
          waiting
              ? l('نئی آفر دیں', 'New offer')
              : l('آفر بھیجیں', 'Send offer'),
          () {
            final value = minor(input.text, r['digits']);
            if (value == null) {
              toast(state('invalid'));
              return;
            }
            act('offer', {...args, 'price': value});
          },
        ),
      ],
      button(
        waiting
            ? l('مسترد کریں', 'Decline')
            : o['state'] == 'active'
                ? l('آفر واپس لیں', 'Withdraw')
                : l('نظر انداز', 'Ignore'),
        () => act('withdraw', args),
        true,
      ),
    ]);
  }

  Widget cancel(Data r) =>
      button(l('رائیڈ منسوخ کریں', 'Cancel ride'), () async {
        if (await confirm(l('رائیڈ منسوخ کریں؟', 'Cancel ride?')))
          await act('cancel', {'id': r['id']});
      }, true);
  List<Widget> offers(Data r) {
    final items = (r['offers'] as List).where(
      (o) =>
          (o['state'] == 'rejected' ||
              o['tries'] > 0 && o['state'] != 'active') ==
          rejected,
    );
    return [
      status(state('searching')),
      pair(
        button(
          l('موجودہ آفرز', 'Current offers'),
          () => setState(() => rejected = false),
          rejected,
        ),
        button(
          l('مسترد شدہ', 'Rejected'),
          () => setState(() => rejected = true),
          !rejected,
        ),
      ),
      if (items.isEmpty) Text(l('فی الحال کوئی آفر نہیں', 'No offers yet')),
      for (final o in items) offer(r, o),
      if (r['more'] == true)
        button(
          l('مزید ڈرائیور تلاش کریں', 'Find more drivers'),
          () => act('more', {'id': r['id'], 'group': r['group']}),
        ),
      cancel(r),
    ];
  }

  Widget offer(Data r, Data o) {
    final args = {
      'id': r['id'],
      'who': o['who'],
      'version': o['version'],
      'price': o['price'],
    };
    return box([
      heading(o['name']),
      Text(
        "${vehicles[r['vehicle']]} · ${o['distance'].toStringAsFixed(2)} km ${l('سیدھا فاصلہ', 'straight line')}",
      ),
      if (o['previous'] != null) ...[
        Text(l('پہلے مسترد شدہ کرایہ', 'Previously rejected fare')),
        for (final amount in o['previous'])
          Text(fare(amount, r['digits'], r['currency'])),
        Text(l('نئی قیمت کے لیے آپ کی منظوری ضروری ہے',
            'New price needs your approval')),
      ],
      money(r, o['price']),
      Text(state(o['state'])),
      if (o['available'] != true)
        Text(state('busy'))
      else if (o['state'] == 'active')
        pair(
          button(l('قبول کریں', 'Accept'), () => act('accept', args)),
          button(l('مسترد کریں', 'Reject'), () => act('reject', args), true),
        )
      else if (rejected && o['reconnectable'] == true)
        button(
          l('دوبارہ رابطہ کریں', 'Reconnect'),
          () => act('reconnect', args),
        ),
    ]);
  }

  List<Widget> trip(Data r) {
    final labels = {
      'confirmed': l('پہنچ گیا', 'Mark arrived'),
      'arrived': l('سفر شروع کریں', 'Start trip'),
      'travelling': l('منزل پر پہنچ گئے', 'At destination'),
      'destination': l(
        'نقد کرایہ مل گیا، مکمل کریں',
        'Cash received, complete',
      ),
    };
    final person = driver ? r['passenger'] : r['driver'];
    if (page == 'chat')
      return [
        heading(person),
        status(state(r['state'])),
        for (final m in r['messages'])
          Align(
            alignment: m['mine'] ? Alignment.centerLeft : Alignment.centerRight,
            child: Container(
              padding: const EdgeInsets.all(12),
              margin: const EdgeInsets.symmetric(vertical: 6),
              decoration: BoxDecoration(
                color: Color(m['mine'] ? 0xffd4efdf : 0xffe5eee9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(m['text']),
            ),
          ),
        field(l('اپنا پیغام لکھیں…', 'Your message…'), message),
        button(
          l('پیغام بھیجیں', 'Send'),
          () => act('chat', {'id': r['id'], 'text': message.text}),
        ),
        button(l('واپس', 'Back'), () => setState(() => page = 'home'), true),
      ];
    return [
      status(state(r['state'])),
      Places(
        center: r['from'],
        points: [r['from'], r['to'], r['position']],
        urdu: ur,
      ),
      heading("$person · ${vehicles[r['vehicle']]}"),
      Text(
        "${label(r['from'])} → ${label(r['to'])}",
        textDirection: TextDirection.ltr,
      ),
      Text(l('طے شدہ نقد کرایہ', 'Agreed cash fare')),
      money(r, r['price']),
      if (driver && !online)
        button(
          l('مقام دوبارہ شیئر کریں', 'Resume location'),
          () => presence(true),
        ),
      if (driver)
        button(
          labels[r['state']]!,
          () => act('advance', {'id': r['id'], 'state': r['state']}),
        ),
      button(l('نجی چیٹ', 'Private chat'), () => setState(() => page = 'chat')),
      cancel(r),
      button(l('مسئلے کی رپورٹ', 'Report issue'), () => report(r), true),
    ];
  }

  List<Widget> past() => [
        heading(l('ہسٹری', 'History')),
        if (history.isEmpty) Text(l('کوئی سفر نہیں', 'No rides')),
        for (final r in history)
          box([
            status(state(r['state'])),
            Text(
              "${DateTime.fromMillisecondsSinceEpoch(r['t']).toLocal().toString().substring(0, 16)} · ${r['city']} · ${vehicles[r['vehicle']]}",
            ),
            if (r['price'] != null) money(r, r['price']),
            if (r['state'] == 'completed') ...[
              Text(
                r['ack']
                    ? l('مسافر نے تصدیق کر دی', 'Passenger confirmed')
                    : l('مسافر کی تصدیق باقی',
                        'Passenger confirmation pending'),
              ),
              if (!driver && !r['ack'])
                button(
                  l('تکمیل کی تصدیق', 'Confirm completion'),
                  () => act('ack', {'id': r['id']}),
                ),
            ],
            button(l('مسئلے کی رپورٹ', 'Report issue'), () => report(r), true),
            if (r['price'] != null &&
                ['completed', 'cancelled'].contains(r['state']))
              button(l('بلاک کریں', 'Block'), () async {
                if (await confirm(
                  l('آئندہ رائیڈز روکیں؟', 'Block future matches?'),
                )) await act('block', {'id': r['id']});
              }, true),
          ]),
      ];
  List<Widget> settings() => [
        heading(me?['name'] ?? ''),
        Text('ID  ${api.uid}', textDirection: TextDirection.ltr),
        Text(
          l(
            'گمنام اکاؤنٹ ہے۔ ایپ ہٹانے یا فون بدلنے پر واپسی کی ضمانت نہیں۔',
            'Anonymous account. Reinstalling or switching phones may lose access.',
          ),
        ),
        heading(l('رازداری', 'Privacy')),
        Text(
          l(
            'مقام صرف تلاش، آن لائن دستیابی اور سفر کے لیے ہے۔ متعلقہ صارفین ہی تفصیل دیکھتے ہیں۔ سفر ختم ہوتے ہی چیٹ اور سفر کے پن ہٹا دیے جاتے ہیں۔ ہسٹری اور شکایات محدود مدت کے لیے محفوظ ہیں۔',
            'Location is used for matching, availability and travel. Only relevant users see details. Trip pins and chat are cleared at trip end. History and reports have limited retention.',
          ),
        ),
        button(
          l('ہسٹری، رپورٹ اور بلاک', 'History, report and block'),
          () => act('history'),
          true,
        ),
        button(l('اکاؤنٹ حذف کریں', 'Delete account'), () async {
          if (await confirm(
            l(
              'اکاؤنٹ اور ذاتی ڈیٹا مستقل حذف کریں؟',
              'Permanently delete account and personal data?',
            ),
          )) await act('delete');
        }, true),
      ];
  List<Widget> content() {
    if (loading) return [logo, const LinearProgressIndicator()];
    if (failed)
      return [
        status(state(failure)),
        button(l('دوبارہ کوشش', 'Retry'), start),
        if (failure == 'pilot') SelectableText('ID  ${api.uid}'),
        if (failure == 'suspended') ...[
          if (ride != null) cancel(ride!),
          ...settings(),
        ],
      ];
    if (me == null) return welcome();
    if (page == 'settings') return settings();
    if (page == 'history') return past();
    final r = ride;
    if (r != null) return r['state'] == 'searching' ? offers(r) : trip(r);
    return driver ? driverHome() : passengerHome();
  }

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
    );
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Online Drive',
      navigatorKey: nav,
      scaffoldMessengerKey: messenger,
      locale: Locale(ur ? 'ur' : 'en'),
      supportedLocales: const [Locale('ur'), Locale('en')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      theme: ThemeData(
        splashFactory: InkRipple.splashFactory,
        colorScheme: ColorScheme.fromSeed(
          seedColor: green,
        ).copyWith(primary: green),
        scaffoldBackgroundColor: Colors.white,
        appBarTheme: const AppBarTheme(
          backgroundColor: Colors.white,
          foregroundColor: dark,
        ),
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xfffbfdfc),
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(9)),
        ),
        filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
            shape: shape,
            minimumSize: const Size(0, 48),
          ),
        ),
        outlinedButtonTheme: OutlinedButtonThemeData(
          style: OutlinedButton.styleFrom(
            shape: shape,
            minimumSize: const Size(0, 48),
            side: const BorderSide(color: green),
          ),
        ),
      ),
      home: Scaffold(
        appBar: AppBar(
          title: Text(
            driver
                ? l('ڈرائیور موڈ', 'Driver')
                : l('آن لائن ڈرائیو', 'Online Drive'),
          ),
          leading: me == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.menu),
                  onPressed: () => setState(
                    () => page = page == 'settings' ? 'home' : 'settings',
                  ),
                ),
          actions: [
            TextButton(
              onPressed: !ready
                  ? null
                  : () {
                      setState(() => ur = !ur);
                      api.prefs.setBool('ur', ur);
                    },
              child: Text(l('EN', 'اردو')),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 620),
              child: RefreshIndicator(
                onRefresh: ready ? refresh : start,
                child: ListView(
                  key: ValueKey('$page-$role-${ride?["state"]}'),
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.all(16),
                  children: [
                    if (local || emulator)
                      Text(
                        l('صرف مقامی آزمائش', 'Local testing only'),
                        textAlign: TextAlign.center,
                      ),
                    if (busy) const LinearProgressIndicator(),
                    ...content(),
                  ],
                ),
              ),
            ),
          ),
        ),
        bottomNavigationBar: me == null || failed
            ? null
            : NavigationBar(
                selectedIndex: page == 'history'
                    ? 2
                    : page == 'settings'
                        ? 3
                        : page == 'offers'
                            ? 1
                            : 0,
                onDestinationSelected: (i) {
                  if (i == 2) {
                    act('history');
                    return;
                  }
                  if (i == 1 && ride == null)
                    toast(l('کوئی فعال رائیڈ نہیں', 'No active ride'));
                  setState(
                    () => page = ['home', 'offers', 'history', 'settings'][i],
                  );
                },
                destinations: [
                  NavigationDestination(
                    icon: const Icon(Icons.home_outlined),
                    label: l('ہوم', 'Home'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.local_offer_outlined),
                    label: l('آفرز', 'Offers'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.history),
                    label: l('ہسٹری', 'History'),
                  ),
                  NavigationDestination(
                    icon: const Icon(Icons.settings_outlined),
                    label: l('ترتیبات', 'Settings'),
                  ),
                ],
              ),
      ),
    );
  }
}
