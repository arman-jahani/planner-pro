import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Cat {
  final String id;
  String name, icon;
  int c1, c2;
  List<String> subs;
  Cat({required this.id, required this.name, required this.icon, required this.c1, required this.c2, List<String>? subs}) : subs = subs ?? [];
  Map<String, dynamic> toJson() => {'id': id, 'name': name, 'icon': icon, 'c1': c1, 'c2': c2, 'subs': subs};
  factory Cat.fromJson(Map<String, dynamic> j) => Cat(id: j['id'], name: j['name'], icon: j['icon'] ?? '📌', c1: j['c1'] ?? 0xFF00D2FF, c2: j['c2'] ?? 0xFF7F00FF, subs: List<String>.from(j['subs'] ?? []));
}

class TaskItem {
  final String id;
  String title, note, priority;
  int hour, minute, snooze;
  String? catId, sub, doneDate;
  List<int> days;
  final DateTime created;
  TaskItem({required this.id, required this.title, required this.hour, required this.minute, required this.days, this.catId, this.sub, this.note = '', this.priority = 'متوسط', this.snooze = 5, this.doneDate, required this.created});
  String get timeStr => '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';
  Map<String, dynamic> toJson() => {'id': id, 'title': title, 'hour': hour, 'minute': minute, 'days': days, 'catId': catId, 'sub': sub, 'note': note, 'priority': priority, 'snooze': snooze, 'doneDate': doneDate, 'created': created.toIso8601String()};
  factory TaskItem.fromJson(Map<String, dynamic> j) => TaskItem(id: j['id'], title: j['title'], hour: j['hour'], minute: j['minute'], days: List<int>.from(j['days'] ?? []), catId: j['catId'], sub: j['sub'], note: j['note'] ?? '', priority: j['priority'] ?? 'متوسط', snooze: j['snooze'] ?? 5, doneDate: j['doneDate'], created: DateTime.parse(j['created']));
}

class AppStore extends ChangeNotifier {
  List<TaskItem> tasks = [];
  List<Cat> cats = [];

  File _file() {
    Directory dir;
    try {
      dir = Directory('${Directory.systemTemp.parent.path}/planner_data');
      if (!dir.existsSync()) dir.createSync(recursive: true);
    } catch (_) {
      dir = Directory('${Directory.systemTemp.path}/planner_data');
      if (!dir.existsSync()) dir.createSync(recursive: true);
    }
    return File('${dir.path}/data.json');
  }

  Future<void> init() async {
    try {
      final f = _file();
      if (f.existsSync()) {
        final m = jsonDecode(f.readAsStringSync());
        tasks = (m['tasks'] as List? ?? []).map((e) => TaskItem.fromJson(e)).toList();
        cats = (m['cats'] as List? ?? []).map((e) => Cat.fromJson(e)).toList();
      }
    } catch (_) {}
    if (cats.isEmpty) {
      cats = [
        Cat(id: 'sport', name: 'ورزش', icon: '🏋️', c1: 0xFF00C9A7, c2: 0xFF005BEA, subs: ['بدنسازی', 'فوتبال', 'دویدن', 'شنا', 'یوگا']),
        Cat(id: 'fun', name: 'تفریح', icon: '🎮', c1: 0xFFF857A6, c2: 0xFFFF5858, subs: ['گیمینگ', 'فیلم', 'کافه و گردش', 'موسیقی']),
        Cat(id: 'work', name: 'کار', icon: '💼', c1: 0xFF4776E6, c2: 0xFF8E54E9, subs: ['جلسه', 'پروژه', 'پیگیری']),
        Cat(id: 'study', name: 'مطالعه', icon: '📚', c1: 0xFFF7971E, c2: 0xFFFFD200, subs: ['کتاب', 'زبان', 'دوره']),
        Cat(id: 'health', name: 'سلامت', icon: '🥗', c1: 0xFF11998E, c2: 0xFF38EF7D, subs: ['آب خوردن', 'وعده اصلی', 'مکمل']),
        Cat(id: 'home', name: 'خانه', icon: '🏠', c1: 0xFFEE9CA7, c2: 0xFFFFDDE1, subs: ['خرید', 'نظافت', 'خانواده']),
      ];
      await save();
    }
    notifyListeners();
  }

  Future<void> save() async {
    try {
      _file().writeAsStringSync(jsonEncode({'tasks': tasks.map((e) => e.toJson()).toList(), 'cats': cats.map((e) => e.toJson()).toList()}));
    } catch (_) {}
  }

  Future<void> addTask(TaskItem t) async { tasks.add(t); await save(); notifyListeners(); }
  Future<void> updateTask(TaskItem t) async { final i = tasks.indexWhere((x) => x.id == t.id); if (i >= 0) { tasks[i] = t; await save(); notifyListeners(); } }
  Future<void> delTask(String id) async { tasks.removeWhere((x) => x.id == id); await save(); notifyListeners(); }
  Future<void> toggleDone(String id) async { final t = tasks.firstWhere((x) => x.id == id); final d = dateKey(DateTime.now()); t.doneDate = t.doneDate == d ? null : d; await save(); notifyListeners(); }
  Future<void> addCat(Cat c) async { cats.add(c); await save(); notifyListeners(); }
  Future<void> delCat(String id) async { cats.removeWhere((c) => c.id == id); for (final t in tasks) { if (t.catId == id) { t.catId = null; t.sub = null; } } await save(); notifyListeners(); }
  Future<void> addSub(String cid, String s) async { final c = cats.firstWhere((x) => x.id == cid); final v = s.trim(); if (v.isEmpty || c.subs.contains(v)) return; c.subs.add(v); await save(); notifyListeners(); }
  Future<void> delSub(String cid, String s) async { final c = cats.firstWhere((x) => x.id == cid); c.subs.remove(s); for (final t in tasks) { if (t.catId == cid && t.sub == s) t.sub = null; } await save(); notifyListeners(); }
  Cat? findCat(String? id) { if (id == null) return null; for (final c in cats) { if (c.id == id) return c; } return null; }
  static String dateKey(DateTime d) => '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

final store = AppStore();

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await store.init();
  runApp(const PlannerApp());
}

const daysFa = ['شنبه', 'یکشنبه', 'دوشنبه', 'سه‌شنبه', 'چهارشنبه', 'پنجشنبه', 'جمعه'];
const daysSh = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];
const jalaliMonths = ['فروردین', 'اردیبهشت', 'خرداد', 'تیر', 'مرداد', 'شهریور', 'مهر', 'آبان', 'آذر', 'دی', 'بهمن', 'اسفند'];

List<int> toJalali(DateTime d) {
  final gm = d.month, gy = d.year, gd = d.day;
  const gdm = [0, 31, 59, 90, 120, 151, 181, 212, 243, 273, 304, 334];
  final gy2 = gm > 2 ? gy + 1 : gy;
  int days = 355666 + (365 * gy) + ((gy2 + 3) ~/ 4) - ((gy2 + 99) ~/ 100) + ((gy2 + 399) ~/ 400) + gd + gdm[gm - 1];
  int jy = -1595 + (33 * (days ~/ 12053));
  days %= 12053;
  jy += 4 * (days ~/ 1461);
  days %= 1461;
  if (days > 365) { jy += (days - 1) ~/ 365; days = (days - 1) % 365; }
  int jm, jd;
  if (days < 186) { jm = 1 + (days ~/ 31); jd = 1 + (days % 31); }
  else { jm = 7 + ((days - 186) ~/ 30); jd = 1 + ((days - 186) % 30); }
  return [jy, jm, jd];
}

LinearGradient gradOf(Cat? c) => c == null ? const LinearGradient(colors: [Color(0xFF667EEA), Color(0xFF764BA2)]) : LinearGradient(colors: [Color(c.c1), Color(c.c2)]);

class PlannerApp extends StatelessWidget {
  const PlannerApp({super.key});
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      builder: (ctx, child) => Directionality(textDirection: TextDirection.rtl, child: child!),
      theme: ThemeData(useMaterial3: true, brightness: Brightness.dark, scaffoldBackgroundColor: const Color(0xFF0A0E1A), colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF00D2FF), brightness: Brightness.dark)),
      home: const HomeScreen(),
    );
  }
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  int tab = 0;
  int selDay = (DateTime.now().weekday + 1) % 7;
  String? fCat, fSub;
  Timer? _timer;
  final Set<String> _fired = {};
  final Map<String, DateTime> _snoozed = {};

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 5), (_) => _checkAlarms());
  }

  @override
  void dispose() { _timer?.cancel(); super.dispose(); }

  void _ring(TaskItem t) {
    SystemSound.play(SystemSoundType.alert);
    HapticFeedback.vibrate();
    if (!mounted) return;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141B2D),
        title: const Text('⏰ وقت برنامه رسید!'),
        content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(t.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
          if (t.note.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 6), child: Text(t.note, style: const TextStyle(color: Colors.white70))),
        ]),
        actions: [
          TextButton(onPressed: () { _snoozed[t.id] = DateTime.now().add(Duration(minutes: t.snooze)); Navigator.pop(ctx); }, child: Text('تعویق ${t.snooze} دقیقه')),
          FilledButton(onPressed: () { store.toggleDone(t.id); Navigator.pop(ctx); }, child: const Text('انجام شد')),
        ],
      ),
    );
  }

  void _checkAlarms() {
    final now = DateTime.now();
    final todayIdx = (now.weekday + 1) % 7;
    final todayKey = AppStore.dateKey(now);
    for (final t in store.tasks) {
      if (t.doneDate == todayKey) continue;
      final sn = _snoozed[t.id];
      if (sn != null) {
        if (now.isAfter(sn)) { _snoozed.remove(t.id); _ring(t); }
        continue;
      }
      if (t.days.contains(todayIdx) && t.hour == now.hour && t.minute == now.minute) {
        final key = '${t.id}_$todayKey';
        if (!_fired.contains(key)) { _fired.add(key); _ring(t); }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final now = DateTime.now();
        final todayIdx = (now.weekday + 1) % 7;
        final todayKey = AppStore.dateKey(now);
        final j = toJalali(now);
        List<TaskItem> list = tab == 0 ? store.tasks.where((t) => t.days.contains(todayIdx)).toList() : store.tasks.where((t) => t.days.contains(selDay)).toList();
        if (fCat != null) list = list.where((t) => t.catId == fCat).toList();
        if (fSub != null) list = list.where((t) => t.sub == fSub).toList();
        list.sort((a, b) => a.timeStr.compareTo(b.timeStr));
        final done = list.where((t) => t.doneDate == todayKey).length;
        final pct = list.isEmpty ? 0 : ((done / list.length) * 100).round();
        final selCat = store.findCat(fCat);

        return Scaffold(
          body: Container(
            decoration: const BoxDecoration(gradient: LinearGradient(begin: Alignment.topRight, end: Alignment.bottomLeft, colors: [Color(0xFF070B14), Color(0xFF101828), Color(0xFF1A1040)])),
            child: SafeArea(child: Column(children: [
              Padding(padding: const EdgeInsets.all(12), child: Row(children: [
                Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('برنامه‌ریز هوشمند ✨', style: TextStyle(fontSize: 19, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
                  Text('${j[2]} ${jalaliMonths[j[1] - 1]} ${j[0]} • ${daysFa[todayIdx]}', style: const TextStyle(fontSize: 11, color: Colors.white60)),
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
                Expanded(child: Text(tab == 0 ? 'امروز: ${list.length} برنامه (انجام‌شده: $done)' : '${daysFa[selDay]}: ${list.length} برنامه', style: const TextStyle(color: Colors.white))),
              ])))),
              const SizedBox(height: 6),
              SizedBox(height: 42, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: [
                Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: const Text('همه'), selected: fCat == null, onSelected: (_) => setState(() { fCat = null; fSub = null; }))),
                ...store.cats.map((c) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: fCat == c.id, onSelected: (_) => setState(() { fCat = c.id; fSub = null; })))),
              ])),
              if (selCat != null && selCat.subs.isNotEmpty)
                SizedBox(height: 40, child: ListView(scrollDirection: Axis.horizontal, padding: const EdgeInsets.symmetric(horizontal: 10), children: selCat.subs.map((sub) => Padding(padding: const EdgeInsets.symmetric(horizontal: 3), child: FilterChip(label: Text(sub, style: const TextStyle(fontSize: 11)), selected: fSub == sub, onSelected: (_) => setState(() => fSub = fSub == sub ? null : sub)))).toList())),
              if (tab == 1)
                Padding(padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4), child: Row(children: List.generate(7, (i) => Expanded(child: GestureDetector(onTap: () => setState(() => selDay = i), child: Container(margin: const EdgeInsets.all(2), padding: const EdgeInsets.symmetric(vertical: 5), decoration: BoxDecoration(borderRadius: BorderRadius.circular(8), color: selDay == i ? const Color(0xFF00D2FF) : Colors.white10), alignment: Alignment.center, child: Text(daysSh[i], style: TextStyle(fontWeight: FontWeight.bold, color: selDay == i ? Colors.black : Colors.white)))))))),
              Expanded(child: list.isEmpty ? const Center(child: Text('برنامه‌ای برای این روز نداری 🎯', style: TextStyle(color: Colors.white60))) : ListView.builder(padding: const EdgeInsets.fromLTRB(10, 6, 10, 90), itemCount: list.length, itemBuilder: (_, i) => _card(list[i], todayKey))),
            ])),
          ),
          bottomNavigationBar: NavigationBar(selectedIndex: tab, onDestinationSelected: (i) => setState(() => tab = i), destinations: const [NavigationDestination(icon: Icon(Icons.today), label: 'امروز'), NavigationDestination(icon: Icon(Icons.view_week), label: 'هفته')]),
          floatingActionButton: FloatingActionButton(backgroundColor: const Color(0xFF00D2FF), foregroundColor: Colors.black, onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddScreen(initCat: fCat, initSub: fSub))), child: const Icon(Icons.add)),
        );
      },
    );
  }

  Widget _card(TaskItem t, String todayKey) {
    final c = store.findCat(t.catId);
    final done = t.doneDate == todayKey;
    final g = gradOf(c);
    return Dismissible(
      key: ValueKey(t.id),
      direction: DismissDirection.endToStart,
      background: Container(alignment: Alignment.centerRight, padding: const EdgeInsets.only(right: 18), margin: const EdgeInsets.only(bottom: 8), decoration: BoxDecoration(color: Colors.redAccent, borderRadius: BorderRadius.circular(14)), child: const Icon(Icons.delete, color: Colors.white)),
      onDismissed: (_) => store.delTask(t.id),
      child: Card(
        color: Colors.white10,
        margin: const EdgeInsets.only(bottom: 8),
        child: ListTile(
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => AddScreen(task: t))),
          leading: Container(width: 4, height: 46, decoration: BoxDecoration(gradient: g, borderRadius: BorderRadius.circular(6))),
          title: Text(t.title, style: TextStyle(fontWeight: FontWeight.bold, color: Colors.white, decoration: done ? TextDecoration.lineThrough : null)),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${t.timeStr}  ${c != null ? '${c.icon} ${c.name}' : ''}', style: const TextStyle(fontSize: 12, color: Color(0xFF00D2FF))),
            if (t.sub != null) Text('↳ ${t.sub}', style: const TextStyle(fontSize: 11, color: Colors.white70)),
            if (t.note.isNotEmpty) Text(t.note, style: const TextStyle(fontSize: 11, color: Colors.white60)),
          ]),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            IconButton(icon: const Icon(Icons.notifications_active, color: Colors.amber, size: 20), onPressed: () => _ring(t)),
            Checkbox(value: done, onChanged: (_) => store.toggleDone(t.id)),
          ]),
        ),
      ),
    );
  }
}

class AddScreen extends StatefulWidget {
  final TaskItem? task;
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
  String _prio = 'متوسط';
  int _snz = 5;

  @override
  void initState() {
    super.initState();
    if (widget.task != null) {
      final x = widget.task!;
      _t.text = x.title; _n.text = x.note; _time = TimeOfDay(hour: x.hour, minute: x.minute);
      _days.addAll(x.days); _cat = x.catId; _sub = x.sub; _prio = x.priority; _snz = x.snooze;
    } else { _cat = widget.initCat; _sub = widget.initSub; }
  }

  void _save() async {
    if (_t.text.trim().isEmpty || _days.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('عنوان و حداقل یک روز را انتخاب کن')));
      return;
    }
    final nt = TaskItem(
      id: widget.task?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _t.text.trim(), hour: _time.hour, minute: _time.minute,
      days: _days.toList()..sort(), catId: _cat, sub: _sub,
      note: _n.text.trim(), priority: _prio, snooze: _snz,
      doneDate: widget.task?.doneDate, created: widget.task?.created ?? DateTime.now(),
    );
    if (widget.task == null) { await store.addTask(nt); } else { await store.updateTask(nt); }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final sc = store.findCat(_cat);
        return Scaffold(
          appBar: AppBar(title: Text(widget.task == null ? 'برنامه جدید' : 'ویرایش برنامه'), actions: [TextButton(onPressed: _save, child: const Text('ذخیره'))]),
          body: ListView(padding: const EdgeInsets.all(14), children: [
            TextField(controller: _t, decoration: const InputDecoration(labelText: 'عنوان برنامه', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            TextField(controller: _n, decoration: const InputDecoration(labelText: 'یادداشت', border: OutlineInputBorder())),
            const SizedBox(height: 10),
            Card(color: Colors.white10, child: Column(children: [
              ListTile(title: const Text('ساعت هشدار'), trailing: Text(_time.format(context), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))), onTap: () async { final p = await showTimePicker(context: context, initialTime: _time); if (p != null) setState(() => _time = p); }),
              Padding(padding: const EdgeInsets.all(8), child: Wrap(spacing: 6, runSpacing: 6, children: List.generate(7, (i) => FilterChip(label: Text(daysSh[i]), selected: _days.contains(i), onSelected: (v) { setState(() { if (v) { _days.add(i); } else { _days.remove(i); } }); })))),
            ])),
            const SizedBox(height: 10),
            Card(color: Colors.white10, child: Padding(padding: const EdgeInsets.all(12), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('دسته‌بندی', style: TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                ChoiceChip(label: const Text('بدون دسته'), selected: _cat == null, onSelected: (_) => setState(() { _cat = null; _sub = null; })),
                ...store.cats.map((c) => ChoiceChip(label: Text('${c.icon} ${c.name}'), selected: _cat == c.id, onSelected: (_) => setState(() { _cat = c.id; _sub = null; }))),
              ]),
              if (sc != null) ...[
                const Divider(),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  ...sc.subs.map((sub) => ChoiceChip(label: Text(sub), selected: _sub == sub, onSelected: (_) => setState(() => _sub = _sub == sub ? null : sub))),
                  ActionChip(label: const Text('+ زیرشاخه'), onPressed: () {
                    final ctrl = TextEditingController();
                    showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: ctrl, autofocus: true), actions: [FilledButton(onPressed: () { store.addSub(sc.id, ctrl.text); setState(() => _sub = ctrl.text.trim()); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
                  }),
                ]),
              ],
            ]))),
            const SizedBox(height: 10),
            Card(color: Colors.white10, child: Column(children: [
              ListTile(title: const Text('اولویت'), trailing: DropdownButton<String>(value: _prio, items: ['کم', 'متوسط', 'فوری'].map((e) => DropdownMenuItem(value: e, child: Text(e))).toList(), onChanged: (v) => setState(() => _prio = v!))),
              ListTile(title: const Text('تعویق (دقیقه)'), trailing: Text('$_snz', style: const TextStyle(fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))), subtitle: Slider(value: _snz.toDouble(), min: 1, max: 60, divisions: 59, onChanged: (v) => setState(() => _snz = v.round()))),
            ])),
          ]),
        );
      },
    );
  }
}

class CatsScreen extends StatelessWidget {
  const CatsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        return Scaffold(
          appBar: AppBar(title: const Text('دسته‌بندی‌ها')),
          body: ListView(padding: const EdgeInsets.all(12), children: [
            ...store.cats.map((c) => Card(
              color: Colors.white10,
              child: Padding(padding: const EdgeInsets.all(10), child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(children: [
                  Text(c.icon, style: const TextStyle(fontSize: 22)), const SizedBox(width: 8),
                  Expanded(child: Text(c.name, style: const TextStyle(fontWeight: FontWeight.bold))),
                  IconButton(icon: const Icon(Icons.delete, color: Colors.redAccent), onPressed: () => store.delCat(c.id)),
                ]),
                Wrap(spacing: 6, runSpacing: 6, children: [
                  ...c.subs.map((sub) => Chip(label: Text(sub), onDeleted: () => store.delSub(c.id, sub))),
                  ActionChip(label: const Text('+ زیرشاخه'), onPressed: () {
                    final ctrl = TextEditingController();
                    showDialog(context: context, builder: (ctx) => AlertDialog(title: const Text('زیرشاخه جدید'), content: TextField(controller: ctrl, autofocus: true), actions: [FilledButton(onPressed: () { store.addSub(c.id, ctrl.text); Navigator.pop(ctx); }, child: const Text('افزودن'))]));
                  }),
                ]),
              ])),
            )),
            const SizedBox(height: 8),
            FilledButton.icon(
              onPressed: () {
                final nc = TextEditingController(), ic = TextEditingController(text: '🎯'), sc = TextEditingController();
                showDialog(context: context, builder: (ctx) => AlertDialog(
                  title: const Text('دسته جدید'),
                  content: Column(mainAxisSize: MainAxisSize.min, children: [
                    TextField(controller: nc, decoration: const InputDecoration(labelText: 'نام')),
                    TextField(controller: ic, decoration: const InputDecoration(labelText: 'ایموجی')),
                    TextField(controller: sc, decoration: const InputDecoration(labelText: 'زیرشاخه‌ها با کاما')),
                  ]),
                  actions: [
                    FilledButton(onPressed: () {
                      if (nc.text.trim().isEmpty) return;
                      store.addCat(Cat(id: DateTime.now().millisecondsSinceEpoch.toString(), name: nc.text.trim(), icon: ic.text.trim().isEmpty ? '🎯' : ic.text.trim(), c1: 0xFF00D2FF, c2: 0xFF7F00FF, subs: sc.text.split('،').expand((e) => e.split(',')).map((e) => e.trim()).where((e) => e.isNotEmpty).toList()));
                      Navigator.pop(ctx);
                    }, child: const Text('افزودن'))
                  ],
                ));
              },
              icon: const Icon(Icons.add),
              label: const Text('دسته جدید'),
            ),
          ]),
        );
      },
    );
  }
}

class CalScreen extends StatefulWidget {
  const CalScreen({super.key});
  @override
  State<CalScreen> createState() => _CalScreenState();
}

class _CalScreenState extends State<CalScreen> {
  DateTime _sel = DateTime.now();
  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: store,
      builder: (context, _) {
        final j = toJalali(_sel);
        final pd = (_sel.weekday + 1) % 7;
        final list = store.tasks.where((t) => t.days.contains(pd)).toList()..sort((a, b) => a.timeStr.compareTo(b.timeStr));
        return Scaffold(
          appBar: AppBar(title: const Text('تقویم شمسی')),
          body: Column(children: [
            Card(color: Colors.white10, margin: const EdgeInsets.all(12), child: Padding(padding: const EdgeInsets.all(16), child: Column(children: [
              Text('${j[2]} ${jalaliMonths[j[1] - 1]} ${j[0]}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: Color(0xFF00D2FF))),
              const SizedBox(height: 8),
              Text(daysFa[pd], style: const TextStyle(color: Colors.white70)),
              const SizedBox(height: 8),
              Text('برنامه‌های این روز از روی تکرار هفتگی نمایش داده می‌شوند.', textAlign: TextAlign.center, style: const TextStyle(fontSize: 11, color: Colors.white54)),
            ]))),
            Expanded(child: list.isEmpty ? const Center(child: Text('برنامه‌ای برای این روز نیست', style: TextStyle(color: Colors.white60))) : ListView(padding: const EdgeInsets.all(12), children: list.map((t) => ListTile(leading: Text(t.timeStr, style: const TextStyle(color: Color(0xFF00D2FF))), title: Text(t.title), subtitle: t.sub != null ? Text(t.sub!) : null)).toList())),
          ]),
        );
      },
    );
  }
}
