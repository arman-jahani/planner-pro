import 'dart:convert';
import 'dart:ui' as ui;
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
  final String id; String name; int c1, c2; String icon; List<String> subs;
  Cat({required this.id, required this.name, required this.c1, required this.c2, this.icon = '📌', List<String>? subs}) : subs = subs ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'c1': c1, 'c2': c2, 'icon': icon, 'subs': subs};
  factory Cat.fromJson(Map<String, dynamic> j) => Cat(id: j['id'], name: j['name'], c1: j['c1'] ?? 0xFF6A11CB, c2: j['c2'] ?? 0xFF2575FC, icon: j['icon'] ?? '📌', subs: List<String>.from(j['subs'] ?? []));
}

class Task {
  final String id; String title; int hour, minute; String? catId, sub; List<int> days; String? note; int priority, snooze; bool sound; String? doneDate; final DateTime createdAt;
  Task({required this.id, required this.title, required this.hour, required this.minute, this.catId, this.sub, required this.days, this.note, this.priority = 1, this.snooze = 5, this.sound = true, this.doneDate, required this.createdAt});
  String get timeStr => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'hour': hour, 'minute': minute, 'catId': catId, 'sub': sub, 'days': days, 'note': note, 'priority': priority, 'snooze': snooze, 'sound': sound, 'doneDate': doneDate, 'createdAt': createdAt.toIso8601String()};
  factory Task.fromJson(Map<String, dynamic> j) => Task(id: j['id'], title: j['title'], hour: j['hour'], minute: j['minute'], catId: j['catId'], sub: j['sub'], days: List<int>.from(j['days']), note: j['note'], priority: j['priority'] ?? 1, snooze: j['snooze'] ?? 5, sound: j['sound'] ?? true, doneDate: j['doneDate'], createdAt: DateTime.parse(j['createdAt']));
}

class Notif {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void> init() async {
    await _plugin.initialize(const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')));
    final a = _plugin.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await a?.requestExactAlarmsPermission();
  }
  NotificationDetails _det(bool s) => NotificationDetails(android: AndroidNotificationDetails('planner_ch', 'برنامه‌ها', importance: Importance.max, priority: Priority.high, playSound: s, enableVibration: true));
  int _id(String id, int d) => (id.hashCode ^ (d * 10000)) & 0x7FFFFFFF;
  DateTime _next(int pd, int h, int m) {
    final n = DateTime.now(); final np = (n.weekday + 1) % 7;
    int ahead = (pd - np + 7) % 7;
    final t = DateTime(n.year, n.month, n.day, h, m);
    if (ahead == 0 && t.isBefore(n)) ahead = 7;
    return t.add(Duration(days: ahead));
  }
  Future<void> schedule(Task t) async {
    for (final d in t.days) {
      await _plugin.zonedSchedule(_id(t.id, d), t.title, t.note?.isNotEmpty == true ? t.note! : 'زمان برنامه رسید ⏰', tz.TZDateTime.from(_next(d, t.hour, t.minute), tz.local), _det(t.sound), androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime, payload: t.id);
    }
  }
  Future<void> snooze(Task t) async {
    final w = DateTime.now().add(Duration(minutes: t.snooze));
    await _plugin.zonedSchedule((t.id.hashCode ^ 99999) & 0x7FFFFFFF, '⏰ تعویق: ${t.title}', t.note ?? 'زمان برنامه رسید', tz.TZDateTime.from(w, tz.local), _det(t.sound), androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle, payload: t.id);
  }
  Future<void> cancel(Task t) async {
    for (final d in t.days) { await _plugin.cancel(_id(t.id, d)); }
  }
}

class AppState extends ChangeNotifier {
  final _notif = Notif();
  List<Task> tasks = []; List<Cat> cats = []; SharedPreferences? _prefs;
  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _notif.init();
    final rt = _prefs?.getString('tasks'); if (rt != null) tasks = (jsonDecode(rt) as List).map((e) => Task.fromJson(e)).toList();
    final rc = _prefs?.getString('cats'); if (rc != null) cats = (jsonDecode(rc) as List).map((e) => Cat.fromJson(e)).toList();
    if (cats.isEmpty) {
      cats = [
        Cat(id: 's', name: 'ورزش و تناسب اندام', icon: '🏋️', c1: 0xFF00C9A7, c2: 0xFF005BEA, subs: ['بدنسازی', 'فوتبال', 'دویدن', 'شنا', 'یوگا']),
        Cat(id: 'f', name: 'تفریح و فراغت', icon: '🎮', c1: 0xFFF857A6, c2: 0xFFFF5858, subs: ['گیمینگ', 'تماشای فیلم', 'کافه و گردش', 'موسیقی']),
        Cat(id: 'w', name: 'کار و شغل', icon: '💼', c1: 0xFF4776E6, c2: 0xFF8E54E9, subs: ['جلسه', 'پروژه', 'پیگیری']),
        Cat(id: 'st', name: 'مطالعه', icon: '📚', c1: 0xFFF7971E, c2: 0xFFFFD200, subs: ['کتاب', 'زبان', 'دوره']),
        Cat(id: 'h', name: 'سلامت و تغذیه', icon: '🥗', c1: 0xFF11998E, c2: 0xFF38EF7D, subs: ['آب خوردن', 'وعده اصلی', 'مکمل']),
        Cat(id: 'hm', name: 'شخصی و خانه', icon: '🏠', c1: 0xFFEE9CA7, c2: 0xFFFFDDE1, subs: ['خرید', 'نظافت', 'خانواده']),
      ];
      await _saveCats();
    }
    notifyListeners();
  }
  Future<void> _saveTasks() async { await _prefs?.setString('tasks', jsonEncode(tasks.map((t) => t.toJson()).toList())); }
  Future<void> _saveCats() async { await _prefs?.setString('cats', jsonEncode(cats.map((c) => c.toJson()).toList())); }
  Future<void> addTask(Task t) async { tasks.add(t); await _saveTasks(); await _notif.schedule(t); notifyListeners(); }
  Future<void> updateTask(Task t) async { final i = tasks.indexWhere((x) => x.id == t.id); if (i < 0) return; await _notif.cancel(tasks[i]); tasks[i] = t; await _saveTasks(); await _notif.schedule(t); notifyListeners(); }
  Future<void> deleteTask(String id) async { final t = tasks.firstWhere((x) => x.id == id); await _notif.cancel(t); tasks.removeWhere((x) => x.id == id); await _saveTasks(); notifyListeners(); }
  Future<void> toggleDone(String id) async { final t = tasks.firstWhere((x) => x.id == id); final d = dateKey(DateTime.now()); t.doneDate = t.doneDate == d ? null : d; await _saveTasks(); notifyListeners(); }
  Future<void> snoozeTask(String id) async { await _notif.snooze(tasks.firstWhere((x) => x.id == id)); }
  Future<void> addCat(Cat c) async { cats.add(c); await _saveCats(); notifyListeners(); }
  Future<void> delCat(String id) async { cats.removeWhere((c) => c.id == id); for (final t in tasks) { if (t.catId == id) { t.catId = null; t.sub = null; } } await _saveCats(); await _saveTasks(); notifyListeners(); }
  Future<void> addSub(String cid, String s) async { final c = cats.firstWhere((x) => x.id == cid); if (s.trim().isEmpty || c.subs.contains(s.trim())) return; c.subs.add(s.trim()); await _saveCats(); notifyListeners(); }
  Future<void> delSub(String cid, String s) async { final c = cats.firstWhere((x) => x.id == cid); c.subs.remove(s); for (final t in tasks) { if (t.catId == cid && t.sub == s) t.sub = null; } await _saveCats(); await _saveTasks(); notifyListeners(); }
  Cat? findCat(String? id) { if (id == null) return null; for (final c in cats) { if (c.id == id) return c; } return null; }
  static String dateKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try { tz.setLocalLocation(tz.getLocation('Asia/Tehran')); } catch (_) {}
  await initializeDateFormatting('fa_IR');
  final state = AppState();
  await state.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const App()));
}

class App extends StatelessWidget {
  const App({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false, locale: const Locale('fa', 'IR'),
    supportedLocales: const [Locale('fa', 'IR')],
    localizationsDelegates: const [GlobalMaterialLocalizations.delegate, GlobalWidgetsLocalizations.delegate, GlobalCupertinoLocalizations.delegate],
    theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF0A0E1A), colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00D2FF), brightness: Brightness.dark, surface: const Color(0xFF141B2D)), fontFamily: 'Tahoma'),
    home: const HomeScreen(),
  );
}

const daysFa = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];
const daysSh = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

LinearGradient gradOf(Cat? c) => c == null ? const LinearGradient(colors: [Color(0xFF667EEA), Color(0xFF764BA2)]) : LinearGradient(colors: [Color(c.c1), Color(c.c2)]);

class Glass extends StatelessWidget {
  final Widget child; final EdgeInsets pad;
  const Glass({super.key, required this.child, this.pad = const EdgeInsets.all(14)});
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: BackdropFilter(
      filter: ui.ImageFilter.blur(sigmaX: 8, sigmaY: 8),
      child: Container(padding: pad, decoration: BoxDecoration(borderRadius: BorderRadius.circular(20), color: Colors.white.withOpacity(0.08), border: Border.all(color: Colors.white24)), child: child),
    ),
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  int day = (DateTime.now().weekday + 1) % 7;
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
          Padding(padding: const EdgeInsets.all(14), child: Row(children: [
            const Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('برنامه‌ریز هوشمند ✨', style: TextStyle(fontSize: 20, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
              Text('به روزت خوش آمدی 👋', style: TextStyle(fontSize: 12, color: Colors.white60)),
            ])),
            IconButton(icon: const Icon(Icons.category, color: Colors.white), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CatsScreen()))),
            IconButton(icon: const Icon(Icons.calendar_month, color: Colors.white), onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CalScreen()))),
          ])),
          Padding(padding: const EdgeInsets.symmetric(horizontal: 14), child: Glass(child: Row(children: [
            SizedBox(width: 70, height: 70, child: Stack(alignment: Alignment.center, children: [
              CircularProgressIndicator(value: pct / 100, strokeWidth: 7, backgroundColor: Colors.white12, color: const Color(0xFF00D2FF)),
              Text('$pct%', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
            ])),
            const SizedBox(width: 14),
            Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(tab == 0 ? 'خلاصه امروز' : 'خلاصه ${daysFa[day]}', style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
              const SizedBox(height: 6),
              Text('کل: ${list.length}  |  انجام: $done  |  باقی: ${list.length - done}', style: const TextStyle(fontSize: 12, color: Colors.white70)),
            ])),
          ]))),
          const SizedBox(height: 10),
          SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
            Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: const Text('همه ✨'), selected: fCat == null, onSelected: (_) => setState(() { fCat = null; fSub = null; }))),
            ...s.cats.map((c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 4), child: ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: fCat == c.id, onSelected: (_) => setState(() { fCat = c.id; fSub = null; })))),
          ])),
          if (selCat != null && selCat.subs.isNotEmpty)
            SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 12), children: [
              ...selCat.subs.map((sub) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: FilterChip(label: Text(sub, style: const TextStyle(fontSize: 11)), selected: fSub == sub, onSelected: (_) => setState(() => fSub = fSub == sub ? null : sub)))),
            ])),
          if (tab == 1) Padding(padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4), child: Row(children: List.generate(7, (i) => Expanded(child: GestureDetector(onTap: () => setState(() => day = i), child: Container(margin: const EdgeInsets.all(2), padding: const EdgeInsets.symmetric(vertical: 6), decoration: BoxDecoration(borderRadius: BorderRadius.circular(10), color: day == i ? const Color(0xFF00D2FF) : Colors.white10), alignment: Alignment.center, child: Text(daysSh[i], style: TextStyle(fontWeight: FontWeight.bold, color: day == i ? Colors.black : Colors.white)))))))),
          Expanded(child: list.isEmpty ? const Center(child: Text('برنامه‌ای برای این روز نداری 🎯', style: TextStyle(color: Colors.white60))) : ListView.builder(padding: const EdgeInsets.fromLTRB(12, 6, 12, 90), itemCount: list.length, itemBuilder: (_, i) => _card(s, list[i], tKey))),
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
      key: ValueKey(t.id), direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 20), margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(16)), child: const Icon(Icons.delete, color: Colors.white)),
      onDismissed: (_) => s.deleteTask(t.id),
      child: Glass(pad: const EdgeInsets.all(12), child: Row(children: [
        Container(width: 5, height: 60, decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(8))),
        const SizedBox(width: 10),
        Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Container(padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2), decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(8)), child: Text(t.timeStr, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Colors.white))),
            if (c != null) Padding(padding: const EdgeInsets.only(right: 6), child: Text('${c.icon} ${c.name}', style: const TextStyle(fontSize: 11, color: Colors.white70))),
            if (t.priority == 2) const Icon(Icons.bolt, size: 16, color: Colors.amber),
          ]),
          const SizedBox(height: 4),
          Text(t.title, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, decoration: done ? TextDecoration.lineThrough : null)),
          if (t.sub != null) Text('↳ ${t.sub}', style: const TextStyle(fontSize: 11, color: Color(0xFF00D2FF))),
          if (t.note != null && t.note!.isNotEmpty) Text(t.note!, style: const TextStyle(fontSize: 11, color: Colors.white60)),
        ])),
        IconButton(icon: const Icon(Icons.snooze, color: Colors.amber, size: 20), onPressed: () => s.snoozeTask(t.id)),
        Checkbox(value: done, onChanged: (_) => s.toggleDone(t.id)),
      ])),
    );
  }
}

class AddScreen extends StatefulWidget {
  final Task? task; final String? initCat, initSub;
  const AddScreen({super.key, this.task, this.initCat, this.initSub});
  @override
  State<AddScreen> createState() => _AddScreenState();
}

class _AddScreenState extends State<AddScreen> {
  final _t = TextEditingController(), _n = TextEditingController();
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  final Set<int> _days = {};
  String? _cat, _sub;
  int _prio = 1; bool _snd = true; int _snz = 5;

  @override
  void initState() {
    super.initState();
    if (widget.task != null) {
      final x = widget.task!;
      _t.text = x.title; _n.text = x.note ?? ''; _time = TimeOfDay(hour: x.hour, minute: x.minute);
      _days.addAll(x.days); _cat = x.catId; _sub = x.sub; _prio = x.priority; _snd = x.sound; _snz = x.snooze;
    } else { _cat = widget.initCat; _sub = widget.initSub; }
  }

  void _save() async {
    if (_t.text.trim().isEmpty || _days.isEmpty) return;
    final s = context.read<AppState>();
    final nt = Task(
      id: widget.task?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _t.text.trim(), hour: _time.hour, minute: _time.minute,
      catId: _cat, sub: _sub, days: _days.toList()..sort(),
      note: _n.text.trim().isEmpty ? null : _n.text.trim(),
      priority: _prio, sound: _snd, snooze: _snz,
      doneDate: widget.task?.doneDate, createdAt: widget.task?.createdAt ?? DateTime.now(),
    );
    if (widget.task == null) { await s.addTask(nt); } else { await s.updateTask(nt); }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final sc = s.findCat(_cat);
    return Scaffold(
      appBar: AppBar(title: Text(widget.task == null ? 'برنامه جدید' : 'ویرایش برنامه'), actions: [TextButton(onPressed: _save, child: const Text('ذخیره'))]),
      body: ListView(padding: const EdgeInsets.all(14), children: [
        TextField(controller: _t, decoration: const InputDecoration(labelText: 'عنوان برنامه', border: OutlineInputBorder())),
        const SizedBox(height: 10),
        TextField(controller: _n, decoration: const InputDecoration(labelText: 'یادداشت', border: OutlineInputBorder())),
        const SizedBox(height: 14),
        Glass(child: Column(children: [
          ListTile(title: const Text('ساعت هشدار'), trailing: Text(_time.format(context), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))), onTap: () async { final p = await showTimePicker(context: context, initialTime: _time); if (p != null) setState(() => _time = p); }),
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
        const SizedBox(height: 12),
        Glass(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('دسته‌بندی:', style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ChoiceChip(label: const Text('بدون دسته'), selected: _cat == null, onSelected: (_) => setState(() { _cat = null; _sub = null; })),
            ...s.cats.map((c) => ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: _cat == c.id, onSelected: (_) => setState(() { _cat = c.id; _sub = null; }))),
          ]),
          if (sc != null) ...[
            const Divider(color: Colors.white24),
            Wrap(spacing: 6, runSpacing: 6, children: [
              ...sc.subs.map((sub) => ChoiceChip(label: Text(sub), selected: _sub == sub, onSelected: (_) => setState(() => _sub = _sub == sub ? null : sub))),
              ActionChip(avatar: const Icon(Icons.add, size: 16), label: const Text('زیرشاخه جدید'), onPressed: () {
                final c = TextEditingController();
                showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: c, autofocus: true), actions: [FilledButton(onPressed: () { s.addSub(sc.id, c.text); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
              }),
            ]),
          ],
        ])),
        const SizedBox(height: 12),
        Glass(child: Column(children: [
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
      body: ListView(padding: const EdgeInsets.all(14), children: [
        ...s.cats.map((c) => Glass(pad: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Text(c.icon, style: const TextStyle(fontSize: 24)), const SizedBox(width: 8),
            Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold, color: Colors.white))),
            IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: () => s.delCat(c.id)),
          ]),
          Wrap(spacing: 6, runSpacing: 6, children: [
            ...c.subs.map((sub) => Chip(label: Text(sub), onDeleted: () => s.delSub(c.id, sub))),
            ActionChip(label: const Text('+ زیرشاخه'), onPressed: () {
              final ctrl = TextEditingController();
              showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: ctrl, autofocus: true), actions: [FilledButton(onPressed: () { s.addSub(c.id, ctrl.text); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
            }),
          ]),
        ]))),
        const SizedBox(height: 10),
        FilledButton.icon(onPressed: () {
          final nc = TextEditingController(), ic = TextEditingController(text: '🎯'), sc = TextEditingController();
          showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('دسته جدید'), content: Column(mainAxisSize: MainAxisSize.min, children: [
            TextField(controller: nc, decoration: const InputDecoration(labelText: 'نام دسته')),
            TextField(controller: ic, decoration: const InputDecoration(labelText: 'ایموجی')),
            TextField(controller: sc, decoration: const InputDecoration(labelText: 'زیرشاخه‌ها با کاما')),
          ]), actions: [FilledButton(onPressed: () {
            if (nc.text.trim().isEmpty) return;
            s.addCat(Cat(id: DateTime.now().millisecondsSinceEpoch.toString(), name: nc.text.trim(), c1: 0xFF00D2FF, c2: 0xFF7F00FF, icon: ic.text.trim().isEmpty ? '🎯' : ic.text.trim(), subs: sc.text.split('،').expand((e) => e.split(',')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList()));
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
