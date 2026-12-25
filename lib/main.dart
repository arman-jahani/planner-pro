import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:table_calendar/table_calendar.dart';

class Cat {
  final String id, name, icon;
  final int c1, c2;
  List<String> subs;
  Cat({required this.id, required this.name, required this.icon, required this.c1, required this.c2, List<String>? subs}) : subs = subs ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'icon': icon, 'c1': c1, 'c2': c2, 'subs': subs};
  factory Cat.fromJson(Map<String, dynamic> j) => Cat(id: j['id'], name: j['name'], icon: j['icon'] ?? '📌', c1: j['c1'] ?? 0xFF00D2FF, c2: j['c2'] ?? 0xFF7F00FF, subs: List<String>.from(j['subs'] ?? []));
}

class Task {
  final String id;
  String title, note;
  int h, m, prio, snooze;
  bool sound;
  String? catId, sub, doneDate;
  List<int> days;
  final DateTime created;
  Task({required this.id, required this.title, required this.h, required this.m, required this.days, this.catId, this.sub, this.note = '', this.prio = 1, this.sound = true, this.snooze = 5, this.doneDate, required this.created});
  String get timeStr => '${h.toString().padLeft(2, '0')}:${m.toString().padLeft(2, '0')}';
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'h': h, 'm': m, 'days': days, 'catId': catId, 'sub': sub, 'note': note, 'prio': prio, 'sound': sound, 'snooze': snooze, 'doneDate': doneDate, 'created': created.toIso8601String()};
  factory Task.fromJson(Map<String, dynamic> j) => Task(id: j['id'], title: j['title'], h: j['h'], m: j['m'], days: List<int>.from(j['days']), catId: j['catId'], sub: j['sub'], note: j['note'] ?? '', prio: j['prio'] ?? 1, sound: j['sound'] ?? true, snooze: j['snooze'] ?? 5, doneDate: j['doneDate'], created: DateTime.parse(j['created']));
}

class Notif {
  final _p = FlutterLocalNotificationsPlugin();
  Future<void> init() async {
    await _p.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final a = _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await a?.requestExactAlarmsPermission();
  }
  NotificationDetails _det(bool s) => NotificationDetails(android: AndroidNotificationDetails('planner_ch', 'برنامه‌ها', importance: Importance.max, priority: Priority.high, playSound: s, enableVibration: true));
  int _id(String id, int d) => (id.hashCode ^ (d * 10000)) & 0x7FFFFFFF;
  DateTime _next(int pd, int h, int m) {
    final n = DateTime.now();
    final np = (n.weekday + 1) % 7;
    int ahead = (pd - np + 7) % 7;
    final t = DateTime(n.year, n.month, n.day, h, m);
    if (ahead == 0 && t.isBefore(n)) ahead = 7;
    return t.add(Duration(days: ahead));
  }
  Future<void> schedule(Task t) async {
    for (final d in t.days) {
      await _p.zonedSchedule(_id(t.id, d), t.title, t.note.isNotEmpty ? t.note : 'زمان برنامه رسید ⏰', tz.TZDateTime.from(_next(d, t.h, t.m), tz.local), _det(t.sound), androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime, payload: t.id);
    }
  }
  Future<void> snooze(Task t) async {
    final w = DateTime.now().add(Duration(minutes: t.snooze));
    await _p.zonedSchedule((t.id.hashCode ^ 99999) & 0x7FFFFFFF, '⏰ تعویق: ${t.title}', t.note.isNotEmpty ? t.note : 'زمان برنامه رسید', tz.TZDateTime.from(w, tz.local), _det(t.sound), androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, payload: t.id);
  }
  Future<void> cancel(Task t) async {
    for (final d in t.days) {
      await _p.cancel(_id(t.id, d));
    }
  }
}

class AppState extends ChangeNotifier {
  final _notif = Notif();
  List<Task> tasks = [];
  List<Cat> cats = [];
  SharedPreferences? _prefs;
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _notif.init();
    final rt = _prefs?.getString('tasks');
    if (rt != null) tasks = (jsonDecode(rt) as List).map((e) => Task.fromJson(e)).toList();
    final rc = _prefs?.getString('cats');
    if (rc != null) cats = (jsonDecode(rc) as List).map((e) => Cat.fromJson(e)).toList();
    if (cats.isEmpty) {
      cats = [
        Cat(id: 's', name: 'ورزش', icon: '🏋️', c1: 0xFF00C9A7, c2: 0xFF005BEA, subs: ['بدنسازی', 'فوتبال', 'دویدن', 'شنا']),
        Cat(id: 'f', name: 'تفریح', icon: '🎮', c1: 0xFFF857A6, c2: 0xFFFF5858, subs: ['گیمینگ', 'فیلم', 'کافه و گردش', 'موسیقی']),
        Cat(id: 'w', name: 'کار', icon: '💼', c1: 0xFF4776E6, c2: 0xFF8E54E9, subs: ['جلسه', 'پروژه']),
        Cat(id: 'st', name: 'مطالعه', icon: '📚', c1: 0xFFF7971E, c2: 0xFFFFD200, subs: ['کتاب', 'زبان']),
        Cat(id: 'h', name: 'سلامت', icon: '🥗', c1: 0xFF11998E, c2: 0xFF38EF7D, subs: ['آب خوردن', 'وعده غذایی']),
        Cat(id: 'hm', name: 'خانه', icon: '🏠', c1: 0xFFEE9CA7, c2: 0xFFFFDDE1, subs: ['خرید', 'نظافت']),
      ];
      await _saveCats();
    }
    notifyListeners();
  }
  Future<void> _saveTasks() async {
    await _prefs?.setString('tasks', jsonEncode(tasks.map((e) => e.toJson()).toList()));
  }
  Future<void> _saveCats() async {
    await _prefs?.setString('cats', jsonEncode(cats.map((e) => e.toJson()).toList()));
  }
  Future<void> addTask(Task t) async {
    tasks.add(t);
    await _saveTasks();
    await _notif.schedule(t);
    notifyListeners();
  }
  Future<void> updateTask(Task t) async {
    final i = tasks.indexWhere((x) => x.id == t.id);
    if (i < 0) return;
    await _notif.cancel(tasks[i]);
    tasks[i] = t;
    await _saveTasks();
    await _notif.schedule(t);
    notifyListeners();
  }
  Future<void> delTask(String id) async {
    final t = tasks.firstWhere((x) => x.id == id);
    await _notif.cancel(t);
    tasks.removeWhere((x) => x.id == id);
    await _saveTasks();
    notifyListeners();
  }
  Future<void> toggleDone(String id) async {
    final t = tasks.firstWhere((x) => x.id == id);
    final d = dateKey(DateTime.now());
    t.doneDate = t.doneDate == d ? null : d;
    await _saveTasks();
    notifyListeners();
  }
  Future<void> snoozeTask(String id) async {
    await _notif.snooze(tasks.firstWhere((x) => x.id == id));
  }
  Future<void> addCat(Cat c) async {
    cats.add(c);
    await _saveCats();
    notifyListeners();
  }
  Future<void> delCat(String id) async {
    cats.removeWhere((c) => c.id == id);
    for (final t in tasks) {
      if (t.catId == id) {
        t.catId = null;
        t.sub = null;
      }
    }
    await _saveCats();
    await _saveTasks();
    notifyListeners();
  }
  Future<void> addSub(String cid, String s) async {
    final c = cats.firstWhere((x) => x.id == cid);
    final v = s.trim();
    if (v.isEmpty || c.subs.contains(v)) return;
    c.subs.add(v);
    await _saveCats();
    notifyListeners();
  }
  Cat? findCat(String? id) {
    if (id == null) return null;
    for (final c in cats) {
      if (c.id == id) return c;
    }
    return null;
  }
  static String dateKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try { tz.setLocalLocation(tz.getLocation('Asia/Tehran')); } catch (_) {}
  await initializeDateFormatting('fa_IR');
  final s = AppState();
  await s.init();
  runApp(ChangeNotifierProvider.value(value: s, child: const App()));
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    locale: const Locale('fa', 'IR'),
    supportedLocales: const [Locale('fa', 'IR')],
    localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF0A0E1A), colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00D2FF), brightness: Brightness.dark)),
    home: const Home(),
  );
}

const daysFa = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];
const daysSh = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
LinearGradient gradOf(Cat? c) => c == null ? const LinearGradient(colors: [Color(0xFF667EEA), Color(0xFF764BA2)]) : LinearGradient(colors: [Color(c.c1), Color(c.c2)]);

class Home extends StatefulWidget {
  const Home({super.key});
  @override
  State<Home> createState() => _HomeState();
}

class _HomeState extends State<Home> {
  int tab = 0, day = (DateTime.now().weekday + 1) % 7;
  String? fCat, fSub;
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final tKey = AppState.dateKey(DateTime.now());
    List<Task> list = tab == 0 ? s.tasks.where((t) => t.days.contains((DateTime.now().weekday + 1) % 7)).toList() : s.tasks.where((t) => t.days.contains(day)).toList();
    if (fCat != null) list = list.where((t) => t.catId == fCat).toList();
    if (fSub != null) list = list.where((t) => t.sub == fSub).toList();
    list.sort((a, b) => a.timeStr.compareTo(b.timeStr));
    final done = list.where((t) => t.doneDate == tKey).length;
    final pct = list.isEmpty ? 0 : ((done / list.length) * 100).round();
    final selCat = s.findCat(fCat);
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF070B14), Color(0xFF101828), Color(0xFF1A1040)])),
        child: SafeArea(child: Column(children: [
          Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('برنامه‌ریز هوشمند ✨', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
              Text('دسته‌بندی و هشدار آفلاین', style: TextStyle(fontSize: 11, color: Colors.white60)),
            ])),
            IconButton(icon: const Icon(Icons.category, color: Colors.white), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CatsScreen()))),
            IconButton(icon: const Icon(Icons.calendar_month, color: Colors.white), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalScreen()))),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 12), child: Card(color: Colors.white10, child: Padding(padding: const EdgeInsets.all(12), child: Row(children: [
            SizedBox(width: 54, height: 54, child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: pct / 100, strokeWidth: 6, backgroundColor: Colors.white12, color: const Color(0xFF00D2FF)),
              Text('$pct%', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: Colors.white)),
            ])),
            const SizedBox(width: 12),
            Expanded(child: Text(tab == 0 ? 'امروز: ${list.length} برنامه (انجام‌شده: $done)' : '${daysFa[day]}: ${list.length} برنامه', style: const TextStyle(color: Colors.white))),
          ])))),
          const SizedBox(height: 6),
          SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: const Text('همه'), selected: fCat == null, onSelected: (_) => setState(() { fCat = null; fSub = null; }))),
            ...s.cats.map((c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: fCat == c.id, onSelected: (_) => setState(() { fCat = c.id; fSub = null; })))),
          ])),
          if (selCat != null && selCat.subs.isNotEmpty)
            SizedBox(height: 38, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
              ...selCat.subs.map((sub) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: FilterChip(label: Text(sub, style: const TextStyle(fontSize: 11)), selected: fSub == sub, onSelected: (_) => setState(() => fSub = fSub == sub ? null : sub)))),
            ])),
          if (tab == 1) Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Row(children: List.generate(7, (i) => Expanded(child: GestureDetector(onTap: () => setState(() => day = i), child: Container(margin: const EdgeInsets.all(2), padding: const EdgeInsets.symmetric(vertical: 5), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: day == i ? const Color(0xFF00D2FF) : Colors.white10), alignment: Alignment.center, child: Text(daysSh[i], style: TextStyle(fontWeight: FontWeight.bold, color: day == i ? Colors.black : Colors.white)))))))),
          Expanded(child: list.isEmpty ? const Center(child: Text('برنامه‌ای برای این روز نداری 🎯', style: TextStyle(color: Colors.white60))) : ListView.builder(padding: const EdgeInsets.fromLTRB(10, 6, 10, 90), itemCount: list.length, itemBuilder: (_, i) => _card(s, list[i], tKey))),
        ])),
      ),
      bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: const [NavigationDestination(icon: Icon(Icons.today), label: 'امروز'), NavigationDestination(icon: Icon(Icons.view_week), label: 'هفته')]),
      floatingActionButton: FloatingActionButton(backgroundColor: const Color(0xFF00D2FF), foregroundColor: Colors.black, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddScreen(initCat: fCat, initSub: fSub))), child: const Icon(Icons.add)),
    );
  }
  Widget _card(AppState s, Task t, String tKey) {
    final c = s.findCat(t.catId);
    final done = t.doneDate == tKey;
    final g = gradOf(c);
    return Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 18), margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.delete, color: Colors.white)),
      onDismissed: (_) => s.delTask(t.id),
      child: Card(color: Colors.white10, margin: const EdgeInsets.only(bottom: 8), child: ListTile(
        leading: Container(width: 4, height: 46, decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(6))),
        title: Text(t.title, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, decoration: done ? TextDecoration.lineThrough : null)),
        subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('${t.timeStr}  ${c != null ? '${c.icon} ${c.name}' : ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF00D2FF))),
          if (t.sub != null) Text('↳ ${t.sub}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
          if (t.note.isNotEmpty) Text(t.note, style: const TextStyle(fontSize: 11, color: Colors.white60)),
        ]),
        trailing: Row(mainAxisSize: MainAxisSize.min, children: [
          IconButton(icon: const Icon(Icons.snooze, color: Colors.amber, size: 20), onPressed: () => s.snoozeTask(t.id)),
          Checkbox(value: done, onChanged: (_) => s.toggleDone(t.id)),
        ]),
      )),
    );
  }
}

class AddScreen extends StatefulWidget {
  final Task? task;
  final String? initCat, initSub;
  const AddScreen({super.key, this.task, this.initCat, this.initSub});
  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  final _t = TextEditingController(), _n = TextEditingController();
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  final Set<int> _days = {};
  String? _cat, _sub;
  int _prio = 1, _snz = 5;
  bool _snd = true;
  @override
  void initState() {
    super.initState();
    if (widget.task != null) {
      final x = widget.task!;
      _t.text = x.title;
      _n.text = x.note;
      _time = TimeOfDay(hour: x.h, minute: x.m);
      _days.addAll(x.days);
      _cat = x.catId;
      _sub = x.sub;
      _prio = x.prio;
      _snd = x.sound;
      _snz = x.snooze;
    } else {
      _cat = widget.initCat;
      _sub = widget.initSub;
    }
  }
  void _save() async {
    if (_t.text.trim().isEmpty || _days.isEmpty) return;
    final s = context.read<AppState>();
    final nt = Task(
      id: widget.task?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _t.text.trim(),
      h: _time.hour,
      m: _time.minute,
      days: _days.toList()..sort(),
      catId: _cat,
      sub: _sub,
      note: _n.text.trim(),
      prio: _prio,
      sound: _snd,
      snooze: _snz,
      doneDate: widget.task?.doneDate,
      created: widget.task?.created ?? DateTime.now(),
    );
    if (widget.task == null) {
      await s.addTask(nt);
    } else {
      await s.updateTask(nt);
    }
    if (mounted) Navigator.pop(context);
  }
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sc = s.findCat(_cat);
    return Scaffold(
      appBar: AppBar(title: Text(widget.task == null ? 'برنامه جدید' : 'ویرایش برنامه'), actions: [TextButton(onPressed: _save, child: const Text('ذخیره'))]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        TextField(controller: _t, decoration: const InputDecoration(labelText: 'عنوان', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: _n, decoration: const InputDecoration(labelText: 'یادداشت', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        Card(color: Colors.white10, child: Column(children: [
          ListTile(title: const Text('ساعت هشدار'), trailing: Text(_time.format(context), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))), onTap: () async {
            final p = await showTimePicker(context: context, initialTime: _time);
            if (p != null) setState(() => _time = p);
          }),
          Wrap(spacing: 6, children: List.generate(7, (i) => FilterChip(
            label: Text(daysSh[i]),
            selected: _days.contains(i),
            onSelected: (v) {
              setState(() {
                if (v) {
                  _days.add(i);
                } else {
                  _days.remove(i);
                }
              });
            },
          ))),
        ])),
        const SizedBox(height: 10),
        Card(color: Colors.white10, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('دسته‌بندی', style: TextStyle(fontWeight: FontWeight.bold)),
          const SizedBox(height: 6),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(label: const Text('بدون دسته'), selected: _cat == null, onSelected: (_) => setState(() { _cat = null; _sub = null; })),
            ...s.cats.map((c) => ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: _cat == c.id, onSelected: (_) => setState(() { _cat = c.id; _sub = null; }))),
          ]),
          if (sc != null) ...[
            const Divider(),
            Wrap(spacing: 6, runSpacing: 6, children: [
              ...sc.subs.map((sub) => ChoiceChip(label: Text(sub), selected: _sub == sub, onSelected: (_) => setState(() => _sub = _sub == sub ? null : sub))),
              ActionChip(label: const Text('+ زیرشاخه'), onPressed: () {
                final c = TextEditingController();
                showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: c, autofocus: true), actions: [FilledButton(onPressed: () { s.addSub(sc.id, c.text); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
              }),
            ]),
          ],
        ])))),
        const SizedBox(height: 10),
        Card(color: Colors.white10, child: Column(children: [
          SwitchListTile(title: const Text('صدای هشدار'), value: _snd, onChanged: (v) => setState(() => _snd = v)),
          ListTile(title: const Text('تعویق (دقیقه)'), trailing: Text('$_snz', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))), subtitle: Slider(value: _snz.toDouble(), min: 1, max: 60, divisions: 59, onChanged: (v) => setState(() => _snz = v.round()))),
        ])),
      ]),
    );
  }
}

class CatsScreen extends StatelessWidget {
  const CatsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return Scaffold(
      appBar: AppBar(title: const Text('دسته‌بندی‌ها')),
      body: ListView(padding: const EdgeInsets.all(12), children: [
        ...s.cats.map((c) => Card(color: Colors.white10, child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(c.icon, style: const TextStyle(fontSize: 22)),
            const SizedBox(width: 8),
            Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold))),
            IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: () => s.delCat(c.id)),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ...c.subs.map((sub) => Chip(label: Text(sub))),
            ActionChip(label: const Text('+ زیرشاخه'), onPressed: () {
              final ctrl = TextEditingController();
              showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: ctrl, autofocus: true), actions: [FilledButton(onPressed: () { s.addSub(c.id, ctrl.text); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
            }),
          ]),
        ])))),
        const SizedBox(height: 8),
        FilledButton.icon(onPressed: () {
          final nc = TextEditingController(), ic = TextEditingController(text: '🎯'), sc = TextEditingController();
          showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('دسته جدید'), content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nc, decoration: const InputDecoration(labelText: 'نام')),
            TextField(controller: ic, decoration: const InputDecoration(labelText: 'ایموجی')),
            TextField(controller: sc, decoration: const InputDecoration(labelText: 'زیرشاخه‌ها با کاما')),
          ]), actions: [FilledButton(onPressed: () {
            if (nc.text.trim().isEmpty) return;
            s.addCat(Cat(id: DateTime.now().millisecondsSinceEpoch.toString(), name: nc.text.trim(), icon: ic.text.trim().isEmpty ? '🎯' : ic.text.trim(), c1: 0xFF00D2FF, c2: 0xFF7F00FF, subs: sc.text.split('،').expand((e) => e.split(',')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList()));
            Navigator.pop(ctx);
          }, child: const Text('افزودن'))]));
        }, icon: const Icon(Icons.add), label: const Text('دسته جدید')),
      ]),
    );
  }
}

class CalScreen extends StatefulWidget {
  const CalScreen({super.key});
  @override
  State<CalScreen> createState() => _CalScreenState();
}

class _CalScreenState extends State<CalScreen> {
  DateTime _f = DateTime.now(), _sel = DateTime.now();
  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final pd = (_sel.weekday + 1) % 7;
    final list = s.tasks.where((t) => t.days.contains(pd)).toList()..sort((a, b) => a.timeStr.compareTo(b.timeStr));
    return Scaffold(
      appBar: AppBar(title: const Text('تقویم')),
      body: Column(children: [
        TableCalendar(firstDay: DateTime(2020), lastDay: DateTime(2035), focusedDay: _f, selectedDayPredicate: (d) => isSameDay(d, _sel), onDaySelected: (a, b) => setState(() { _sel = a; _f = b; }), locale: 'fa_IR'),
        Expanded(child: list.isEmpty ? const Center(child: Text('برنامه‌ای نیست')) : ListView(padding: const EdgeInsets.all(12), children: list.map((t) => ListTile(leading: Text(t.timeStr), title: Text(t.title), subtitle: t.sub != null ? Text(t.sub!) : null)).toList())),
      ]),
    );
  }
}
