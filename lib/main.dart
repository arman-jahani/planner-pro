import 'dart:convert';
import 'dart:math' as math;
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;
import 'package:timezone/data/latest.dart' as tzdata;
import 'package:table_calendar/table_calendar.dart';

// ===================== MODELS =====================
class CategoryItem {
  final String id;
  String name;
  int color1;
  int color2;
  String icon;
  List<String> subCategories;

  CategoryItem({
    required this.id,
    required this.name,
    required this.color1,
    required this.color2,
    this.icon = '📌',
    List<String>? subCategories,
  }) : subCategories = subCategories ?? [];

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color1': color1,
        'color2': color2,
        'icon': icon,
        'subCategories': subCategories,
      };

  factory CategoryItem.fromJson(Map<String, dynamic> j) => CategoryItem(
        id: j['id'],
        name: j['name'],
        color1: j['color1'] ?? 0xFF6A11CB,
        color2: j['color2'] ?? 0xFF2575FC,
        icon: j['icon'] ?? '📌',
        subCategories: List<String>.from(j['subCategories'] ?? []),
      );
}

class Task {
  final String id;
  String title;
  int hour, minute;
  String? categoryId;
  String? subCategory;
  List<int> daysOfWeek;
  String? note;
  int priority;
  bool soundEnabled;
  int snoozeMinutes;
  String? doneDate;
  final DateTime createdAt;

  Task({
    required this.id,
    required this.title,
    required this.hour,
    required this.minute,
    this.categoryId,
    this.subCategory,
    required this.daysOfWeek,
    this.note,
    this.priority = 1,
    this.soundEnabled = true,
    this.snoozeMinutes = 5,
    this.doneDate,
    required this.createdAt,
  });

  String get timeString =>
      '${hour.toString().padLeft(2, '0')}:${minute.toString().padLeft(2, '0')}';

  Map<String, dynamic> toJson() => {
        'id': id,
        'title': title,
        'hour': hour,
        'minute': minute,
        'categoryId': categoryId,
        'subCategory': subCategory,
        'daysOfWeek': daysOfWeek,
        'note': note,
        'priority': priority,
        'soundEnabled': soundEnabled,
        'snoozeMinutes': snoozeMinutes,
        'doneDate': doneDate,
        'createdAt': createdAt.toIso8601String(),
      };

  factory Task.fromJson(Map<String, dynamic> j) => Task(
        id: j['id'],
        title: j['title'],
        hour: j['hour'],
        minute: j['minute'],
        categoryId: j['categoryId'],
        subCategory: j['subCategory'],
        daysOfWeek: List<int>.from(j['daysOfWeek']),
        note: j['note'],
        priority: j['priority'] ?? 1,
        soundEnabled: j['soundEnabled'] ?? true,
        snoozeMinutes: j['snoozeMinutes'] ?? 5,
        doneDate: j['doneDate'],
        createdAt: DateTime.parse(j['createdAt']),
      );
}

// ===================== NOTIFICATIONS =====================
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  Future<void> init() async {
    const android = AndroidInitializationSettings('@mipmap/ic_launcher');
    await _plugin.initialize(const InitializationSettings(android: android));
    final a = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    await a?.requestNotificationsPermission();
    await a?.requestExactAlarmsPermission();
  }

  Future<void> scheduleTask(Task task) async {
    for (final day in task.daysOfWeek) {
      final id = _notifId(task.id, day);
      final when = _nextOccurrence(day, task.hour, task.minute);
      await _plugin.zonedSchedule(
        id,
        task.title,
        task.note?.isNotEmpty == true ? task.note! : 'زمان برنامه‌ات رسید ⏰',
        tz.TZDateTime.from(when, tz.local),
        _details(task.soundEnabled),
        androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.dayOfWeekAndTime,
        payload: task.id,
      );
    }
  }

  Future<void> scheduleSnooze(Task task) async {
    final when = DateTime.now().add(Duration(minutes: task.snoozeMinutes));
    await _plugin.zonedSchedule(
      (task.id.hashCode ^ 99999) & 0x7FFFFFFF,
      '⏰ تعویق: ${task.title}',
      task.note?.isNotEmpty == true ? task.note! : 'زمان برنامه‌ات رسید',
      tz.TZDateTime.from(when, tz.local),
      _details(task.soundEnabled),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: task.id,
    );
  }

  Future<void> cancelTask(Task task) async {
    for (final day in task.daysOfWeek) {
      await _plugin.cancel(_notifId(task.id, day));
    }
  }

  NotificationDetails _details(bool sound) => NotificationDetails(
        android: AndroidNotificationDetails(
          'planner_channel_pro',
          'برنامه‌های روزانه',
          channelDescription: 'یادآوری برنامه‌های روزانه',
          importance: Importance.max,
          priority: Priority.high,
          playSound: sound,
          enableVibration: true,
          category: AndroidNotificationCategory.alarm,
        ),
      );

  int _notifId(String taskId, int day) =>
      (taskId.hashCode ^ (day * 10000)) & 0x7FFFFFFF;

  DateTime _nextOccurrence(int persianDay, int hour, int minute) {
    final now = DateTime.now();
    final nowPersian = (now.weekday + 1) % 7;
    int daysAhead = (persianDay - nowPersian + 7) % 7;
    final target = DateTime(now.year, now.month, now.day, hour, minute);
    if (daysAhead == 0 && target.isBefore(now)) daysAhead = 7;
    return target.add(Duration(days: daysAhead));
  }
}

// ===================== APP STATE =====================
class AppState extends ChangeNotifier {
  final _notif = NotificationService();
  List<Task> tasks = [];
  List<CategoryItem> categories = [];
  SharedPreferences? _prefs;

  Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
    await _notif.init();
    _load();
    if (categories.isEmpty) _seedDefaultCategories();
  }

  void _seedDefaultCategories() {
    categories = [
      CategoryItem(
        id: 'cat_sport',
        name: 'ورزش و تناسب اندام',
        icon: '🏋️',
        color1: 0xFF00C9A7,
        color2: 0xFF005BEA,
        subCategories: ['بدنسازی', 'فوتبال', 'دویدن', 'شنا', 'کشش و یوگا'],
      ),
      CategoryItem(
        id: 'cat_fun',
        name: 'تفریح و فراغت',
        icon: '🎮',
        color1: 0xFFF857A6,
        color2: 0xFFFF5858,
        subCategories: ['گیمینگ', 'تماشای فیلم', 'کافه و گردش', 'موسیقی'],
      ),
      CategoryItem(
        id: 'cat_work',
        name: 'کار و شغل',
        icon: '💼',
        color1: 0xFF4776E6,
        color2: 0xFF8E54E9,
        subCategories: ['جلسه کاری', 'پروژه', 'ایمیل و پیگیری'],
      ),
      CategoryItem(
        id: 'cat_study',
        name: 'مطالعه و یادگیری',
        icon: '📚',
        color1: 0xFFF7971E,
        color2: 0xFFFFD200,
        subCategories: ['کتاب', 'زبان', 'دوره آموزشی'],
      ),
      CategoryItem(
        id: 'cat_health',
        name: 'سلامت و تغذیه',
        icon: '🥗',
        color1: 0xFF11998E,
        color2: 0xFF38EF7D,
        subCategories: ['آب خوردن', 'وعده اصلی', 'مکمل و ویتامین'],
      ),
      CategoryItem(
        id: 'cat_home',
        name: 'شخصی و خانه',
        icon: '🏠',
        color1: 0xFFEE9CA7,
        color2: 0xFFFFDDE1,
        subCategories: ['خرید', 'نظافت', 'خانواده'],
      ),
    ];
    _saveCats();
    notifyListeners();
  }

  void _load() {
    final rawT = _prefs?.getString('tasks_pro');
    if (rawT != null) {
      tasks =
          (jsonDecode(rawT) as List).map((e) => Task.fromJson(e)).toList();
    }
    final rawC = _prefs?.getString('cats_pro');
    if (rawC != null) {
      categories = (jsonDecode(rawC) as List)
          .map((e) => CategoryItem.fromJson(e))
          .toList();
    }
    notifyListeners();
  }

  Future<void> _saveTasks() async {
    await _prefs?.setString(
        'tasks_pro', jsonEncode(tasks.map((t) => t.toJson()).toList()));
  }

  Future<void> _saveCats() async {
    await _prefs?.setString(
        'cats_pro', jsonEncode(categories.map((c) => c.toJson()).toList()));
  }

  Future<void> addTask(Task t) async {
    tasks.add(t);
    await _saveTasks();
    await _notif.scheduleTask(t);
    notifyListeners();
  }

  Future<void> updateTask(Task t) async {
    final i = tasks.indexWhere((x) => x.id == t.id);
    if (i < 0) return;
    await _notif.cancelTask(tasks[i]);
    tasks[i] = t;
    await _saveTasks();
    await _notif.scheduleTask(t);
    notifyListeners();
  }

  Future<void> deleteTask(String id) async {
    final t = tasks.firstWhere((x) => x.id == id);
    await _notif.cancelTask(t);
    tasks.removeWhere((x) => x.id == id);
    await _saveTasks();
    notifyListeners();
  }

  Future<void> toggleDone(String id) async {
    final t = tasks.firstWhere((x) => x.id == id);
    final today = dateKey(DateTime.now());
    t.doneDate = (t.doneDate == today) ? null : today;
    await _saveTasks();
    notifyListeners();
  }

  Future<void> snoozeTask(String id) async {
    final t = tasks.firstWhere((x) => x.id == id);
    await _notif.scheduleSnooze(t);
  }

  Future<void> addCategory(CategoryItem c) async {
    categories.add(c);
    await _saveCats();
    notifyListeners();
  }

  Future<void> deleteCategory(String id) async {
    categories.removeWhere((c) => c.id == id);
    for (final t in tasks) {
      if (t.categoryId == id) {
        t.categoryId = null;
        t.subCategory = null;
      }
    }
    await _saveCats();
    await _saveTasks();
    notifyListeners();
  }

  Future<void> addSubCategory(String catId, String sub) async {
    final cat = categories.firstWhere((c) => c.id == catId);
    final s = sub.trim();
    if (s.isEmpty || cat.subCategories.contains(s)) return;
    cat.subCategories.add(s);
    await _saveCats();
    notifyListeners();
  }

  Future<void> removeSubCategory(String catId, String sub) async {
    final cat = categories.firstWhere((c) => c.id == catId);
    cat.subCategories.remove(sub);
    for (final t in tasks) {
      if (t.categoryId == catId && t.subCategory == sub) t.subCategory = null;
    }
    await _saveCats();
    await _saveTasks();
    notifyListeners();
  }

  CategoryItem? findCategory(String? id) {
    if (id == null) return null;
    for (final c in categories) {
      if (c.id == id) return c;
    }
    return null;
  }

  List<Task> getTodayTasks() {
    final today = (DateTime.now().weekday + 1) % 7;
    return tasks.where((t) => t.daysOfWeek.contains(today)).toList()
      ..sort((a, b) => a.timeString.compareTo(b.timeString));
  }

  static String dateKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

// ===================== MAIN =====================
void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  tzdata.initializeTimeZones();
  try {
    tz.setLocalLocation(tz.getLocation('Asia/Tehran'));
  } catch (_) {}
  await initializeDateFormatting('fa_IR');
  final state = AppState();
  await state.init();
  runApp(ChangeNotifierProvider.value(value: state, child: const App()));
}

class App extends StatelessWidget {
  const App({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'برنامه‌ریز پرو',
      debugShowCheckedModeBanner: false,
      locale: const Locale('fa', 'IR'),
      supportedLocales: const [Locale('fa', 'IR')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      theme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF0A0E1A),
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF00D2FF),
          brightness: Brightness.dark,
          surface: const Color(0xFF141B2D),
        ),
        fontFamily: 'Tahoma',
        inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: const Color(0xFF1A2238),
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
          focusedBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(16),
            borderSide: const BorderSide(color: Color(0xFF00D2FF), width: 1.5),
          ),
        ),
      ),
      home: const HomeScreen(),
    );
  }
}

// ===================== HELPERS =====================
const persianDays = [
  'شنبه',
  'یکشنبه',
  'دوشنبه',
  'سه‌شنبه',
  'چهارشنبه',
  'پنجشنبه',
  'جمعه'
];
const _dayShort = ['ش', 'ی', 'د', 'س', 'چ', 'پ', 'ج'];

LinearGradient catGradient(CategoryItem? cat) {
  if (cat == null) {
    return const LinearGradient(
      colors: [Color(0xFF667EEA), Color(0xFF764BA2)],
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
    );
  }
  return LinearGradient(
    colors: [Color(cat.color1), Color(cat.color2)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );
}

// صفحه انیمیشن ورود
Route<T> fancyRoute<T>(Widget page) {
  return PageRouteBuilder<T>(
    pageBuilder: (_, __, ___) => page,
    transitionDuration: const Duration(milliseconds: 420),
    reverseTransitionDuration: const Duration(milliseconds: 320),
    transitionsBuilder: (_, animation, __, child) {
      final curved = CurvedAnimation(
          parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curved,
        child: SlideTransition(
          position: Tween<Offset>(
            begin: const Offset(0.06, 0),
            end: Offset.zero,
          ).animate(curved),
          child: child,
        ),
      );
    },
  );
}

// پس‌زمینه متحرک با گوی‌های شناور
class AnimatedBackground extends StatefulWidget {
  final Widget child;
  const AnimatedBackground({super.key, required this.child});

  @override
  State<AnimatedBackground> createState() => _AnimatedBackgroundState();
}

class _AnimatedBackgroundState extends State<AnimatedBackground>
    with SingleTickerProviderStateMixin {
  late AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 18),
    )..repeat();
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value * 2 * math.pi;
        final shift = (math.sin(t) + 1) / 2;
        final shift2 = (math.cos(t) + 1) / 2;

        return Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [
                Color.lerp(
                    const Color(0xFF070B14), const Color(0xFF101828), shift)!,
                Color.lerp(
                    const Color(0xFF101828), const Color(0xFF1A1040), shift2)!,
                Color.lerp(const Color(0xFF0B132B), const Color(0xFF0F1A3A),
                    shift)!,
              ],
            ),
          ),
          child: Stack(
            children: [
              // گوی اول - آبی
              Positioned(
                top: -80 + math.sin(t) * 40,
                right: -60 + math.cos(t) * 40,
                child: _orb(const Color(0xFF00D2FF), 260, 0.25),
              ),
              // گوی دوم - بنفش
              Positioned(
                bottom: -60 + math.cos(t * 0.8) * 50,
                left: -70 + math.sin(t * 0.8) * 50,
                child: _orb(const Color(0xFF9D50BB), 280, 0.22),
              ),
              // گوی سوم - صورتی
              Positioned(
                top: 220 + math.sin(t * 1.2) * 30,
                left: 40 + math.cos(t * 1.2) * 30,
                child: _orb(const Color(0xFFFF5858), 120, 0.14),
              ),
              widget.child,
            ],
          ),
        );
      },
    );
  }

  Widget _orb(Color color, double size, double opacity) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: RadialGradient(
          colors: [color.withOpacity(opacity), Colors.transparent],
        ),
      ),
    );
  }
}

// متن گرادیانی
class GradientText extends StatelessWidget {
  final String text;
  final TextStyle style;
  final Gradient gradient;

  const GradientText(
    this.text, {
    super.key,
    required this.style,
    this.gradient = const LinearGradient(
      colors: [Color(0xFF00D2FF), Color(0xFF7F00FF), Color(0xFFFF5858)],
    ),
  });

  @override
  Widget build(BuildContext context) {
    return ShaderMask(
      shaderCallback: (bounds) => gradient.createShader(
        Rect.fromLTWH(0, 0, bounds.width, bounds.height),
      ),
      child: Text(
        text,
        style: style.copyWith(color: Colors.white),
      ),
    );
  }
}

// کارت شیشه‌ای
class GlassBox extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final double radius;
  final Color? borderColor;

  const GlassBox({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.radius = 22,
    this.borderColor,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          padding: padding,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              colors: [
                Colors.white.withOpacity(0.10),
                Colors.white.withOpacity(0.03),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(
              color: borderColor ?? Colors.white.withOpacity(0.14),
              width: 1.2,
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.35),
                blurRadius: 18,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: child,
        ),
      ),
    );
  }
}

// حلقه پیشرفت با درخشش
class ProgressRing extends StatelessWidget {
  final double percent;
  final double size;
  const ProgressRing({super.key, required this.percent, this.size = 92});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          // هاله درخشش
          Container(
            width: size,
            height: size,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF00D2FF)
                      .withOpacity(0.25 + percent / 400),
                  blurRadius: 22,
                  spreadRadius: 2,
                ),
              ],
            ),
          ),
          CustomPaint(
            size: Size(size, size),
            painter: _RingPainter(percent / 100),
          ),
          Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              GradientText(
                '${percent.round()}%',
                style: const TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const Text(
                'امروز',
                style: TextStyle(fontSize: 10, color: Colors.white60),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double progress;
  _RingPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 7;
    final bg = Paint()
      ..color = Colors.white.withOpacity(0.12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9;
    canvas.drawCircle(center, radius, bg);

    final rect = Rect.fromCircle(center: center, radius: radius);
    const grad = SweepGradient(
      colors: [Color(0xFF00D2FF), Color(0xFF7F00FF), Color(0xFFFF5858)],
    );
    final fg = Paint()
      ..shader = grad.createShader(rect)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 9
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(
      rect,
      -1.5708,
      2 * math.pi * progress.clamp(0.0, 1.0),
      false,
      fg,
    );
  }

  @override
  bool shouldRepaint(covariant _RingPainter old) => old.progress != progress;
}

// ===================== HOME =====================
class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  int tab = 0;
  int selectedDay = (DateTime.now().weekday + 1) % 7;
  String? filterCategoryId;
  String? filterSubCategory;
  late AnimationController _fabCtrl;

  @override
  void initState() {
    super.initState();
    _fabCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
      lowerBound: 0.85,
      upperBound: 1.15,
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _fabCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final todayIdx = (DateTime.now().weekday + 1) % 7;
    final todayKey = AppState.dateKey(DateTime.now());

    List<Task> baseTasks = tab == 0
        ? state.getTodayTasks()
        : (state.tasks
            .where((t) => t.daysOfWeek.contains(selectedDay))
            .toList()
          ..sort((a, b) => a.timeString.compareTo(b.timeString)));

    if (filterCategoryId != null) {
      baseTasks =
          baseTasks.where((t) => t.categoryId == filterCategoryId).toList();
    }
    if (filterSubCategory != null) {
      baseTasks =
          baseTasks.where((t) => t.subCategory == filterSubCategory).toList();
    }

    final total = baseTasks.length;
    final done = baseTasks.where((t) => t.doneDate == todayKey).length;
    final pct = total == 0 ? 0.0 : (done / total * 100);
    final filteredCat = state.findCategory(filterCategoryId);

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBodyBehindAppBar: true,
      body: AnimatedBackground(
        child: SafeArea(
          child: Column(
            children: [
              // Header
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GradientText(
                            'برنامه‌ریز هوشمند ✨',
                            style: const TextStyle(
                              fontSize: 21,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 2),
                          const Text(
                            'به روزت خوش آمدی، آرمان 👋',
                            style:
                                TextStyle(fontSize: 12, color: Colors.white60),
                          ),
                        ],
                      ),
                    ),
                    _iconGlass(
                      Icons.category_rounded,
                      () => Navigator.push(
                          context, fancyRoute(const CategoriesScreen())),
                    ),
                    const SizedBox(width: 8),
                    _iconGlass(
                      Icons.calendar_month_rounded,
                      () => Navigator.push(
                          context, fancyRoute(const CalendarScreen())),
                    ),
                  ],
                ),
              ),

              // Progress Card
              Padding(
                padding:
                    const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                child: GlassBox(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      ProgressRing(percent: pct),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              tab == 0
                                  ? 'خلاصه امروز'
                                  : 'خلاصه ${persianDays[selectedDay]}',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 15,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                _statPill(
                                    'کل', '$total', const Color(0xFF00D2FF)),
                                const SizedBox(width: 6),
                                _statPill('انجام شد', '$done',
                                    const Color(0xFF38EF7D)),
                                const SizedBox(width: 6),
                                _statPill('باقی', '${total - done}',
                                    const Color(0xFFFF5858)),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Category chips
              SizedBox(
                height: 46,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  children: [
                    _catChip(
                      label: 'همه',
                      icon: '✨',
                      selected: filterCategoryId == null,
                      onTap: () => setState(() {
                        filterCategoryId = null;
                        filterSubCategory = null;
                      }),
                    ),
                    ...state.categories.map((c) => _catChip(
                          label: c.name,
                          icon: c.icon,
                          gradient: catGradient(c),
                          selected: filterCategoryId == c.id,
                          onTap: () => setState(() {
                            filterCategoryId = c.id;
                            filterSubCategory = null;
                          }),
                        )),
                  ],
                ),
              ),

              if (filteredCat != null && filteredCat.subCategories.isNotEmpty)
                SizedBox(
                  height: 44,
                  child: ListView(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(left: 6, top: 6),
                        child: ActionChip(
                          backgroundColor: Colors.white.withOpacity(0.08),
                          label: const Text('همه زیرشاخه‌ها',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.white70)),
                          onPressed: () =>
                              setState(() => filterSubCategory = null),
                        ),
                      ),
                      ...filteredCat.subCategories.map((sub) {
                        final sel = filterSubCategory == sub;
                        return Padding(
                          padding: const EdgeInsets.only(left: 6, top: 6),
                          child: ChoiceChip(
                            selected: sel,
                            selectedColor: Color(filteredCat.color1),
                            backgroundColor: Colors.white.withOpacity(0.08),
                            label: Text(
                              sub,
                              style: TextStyle(
                                fontSize: 12,
                                color: sel ? Colors.black : Colors.white70,
                                fontWeight:
                                    sel ? FontWeight.bold : FontWeight.normal,
                              ),
                            ),
                            onSelected: (_) =>
                                setState(() => filterSubCategory = sel ? null : sub),
                          ),
                        );
                      }),
                    ],
                  ),
                ),

              if (tab == 1)
                Padding(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  child: Row(
                    children: List.generate(7, (i) {
                      final sel = selectedDay == i;
                      final cnt = state.tasks
                          .where((t) => t.daysOfWeek.contains(i))
                          .length;
                      return Expanded(
                        child: GestureDetector(
                          onTap: () => setState(() => selectedDay = i),
                          child: AnimatedContainer(
                            duration: const Duration(milliseconds: 220),
                            margin: const EdgeInsets.symmetric(horizontal: 3),
                            padding: const EdgeInsets.symmetric(vertical: 8),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(14),
                              gradient: sel
                                  ? const LinearGradient(colors: [
                                      Color(0xFF00D2FF),
                                      Color(0xFF7F00FF)
                                    ])
                                  : null,
                              color:
                                  sel ? null : Colors.white.withOpacity(0.07),
                              border: Border.all(
                                color: i == todayIdx && !sel
                                    ? const Color(0xFF00D2FF)
                                    : Colors.transparent,
                              ),
                            ),
                            child: Column(
                              children: [
                                Text(
                                  _dayShort[i],
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.bold,
                                    color: sel ? Colors.white : Colors.white70,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text('$cnt',
                                    style: TextStyle(
                                        fontSize: 10,
                                        color: sel
                                            ? Colors.white
                                            : Colors.white38)),
                              ],
                            ),
                          ),
                        ),
                      );
                    }),
                  ),
                ),

              Expanded(
                child: baseTasks.isEmpty
                    ? Center(
                        child: GlassBox(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Text('🎯',
                                  style: TextStyle(fontSize: 44)),
                              const SizedBox(height: 10),
                              Text(
                                filterCategoryId != null
                                    ? 'برنامه‌ای در این دسته/زیرشاخه نیست'
                                    : 'برنامه‌ای برای این روز نداری',
                                style:
                                    const TextStyle(color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.builder(
                        padding: const EdgeInsets.fromLTRB(12, 8, 12, 100),
                        itemCount: baseTasks.length,
                        itemBuilder: (_, i) => TaskCard(task: baseTasks[i]),
                      ),
              ),
            ],
          ),
        ),
      ),

      bottomNavigationBar: Container(
        margin: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(24),
          gradient: const LinearGradient(
            colors: [Color(0xFF1A2238), Color(0xFF141B2D)],
          ),
          border: Border.all(color: Colors.white12),
          boxShadow: [
            BoxShadow(
              color: const Color(0xFF00D2FF).withOpacity(0.15),
              blurRadius: 20,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: NavigationBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          indicatorColor: const Color(0xFF00D2FF).withOpacity(0.25),
          selectedIndex: tab,
          onDestinationSelected: (i) => setState(() {
            tab = i;
            if (i == 1) selectedDay = (DateTime.now().weekday + 1) % 7;
          }),
          destinations: const [
            NavigationDestination(
              icon: Icon(Icons.today_rounded),
              label: 'امروز',
            ),
            NavigationDestination(
              icon: Icon(Icons.view_week_rounded),
              label: 'هفته',
            ),
          ],
        ),
      ),

      // FAB پالسی با هاله نورانی
      floatingActionButton: AnimatedBuilder(
        animation: _fabCtrl,
        builder: (_, child) => Transform.scale(
          scale: _fabCtrl.value,
          child: child,
        ),
        child: Container(
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            gradient: const LinearGradient(
              colors: [Color(0xFF00D2FF), Color(0xFF7F00FF)],
            ),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF00D2FF).withOpacity(0.55),
                blurRadius: 22,
                spreadRadius: 2,
              ),
            ],
          ),
          child: FloatingActionButton(
            backgroundColor: Colors.transparent,
            elevation: 0,
            onPressed: () => Navigator.push(
              context,
              fancyRoute(AddTaskScreen(
                initialCategoryId: filterCategoryId,
                initialSubCategory: filterSubCategory,
              )),
            ),
            child: const Icon(Icons.add_rounded,
                size: 32, color: Colors.black),
          ),
        ),
      ),
    );
  }

  Widget _iconGlass(IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          color: Colors.white.withOpacity(0.08),
          border: Border.all(color: Colors.white12),
        ),
        child: Icon(icon, color: Colors.white, size: 22),
      ),
    );
  }

  Widget _statPill(String label, String value, Color color) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
        decoration: BoxDecoration(
          color: color.withOpacity(0.14),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withOpacity(0.35)),
        ),
        child: Column(
          children: [
            Text(
              value,
              style: TextStyle(
                fontWeight: FontWeight.bold,
                fontSize: 15,
                color: color,
              ),
            ),
            Text(
              label,
              style: const TextStyle(fontSize: 10, color: Colors.white70),
            ),
          ],
        ),
      ),
    );
  }

  Widget _catChip({
    required String label,
    required String icon,
    required bool selected,
    required VoidCallback onTap,
    LinearGradient? gradient,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            gradient: selected
                ? (gradient ??
                    const LinearGradient(
                        colors: [Color(0xFF00D2FF), Color(0xFF7F00FF)]))
                : null,
            color: selected ? null : Colors.white.withOpacity(0.07),
            border: Border.all(
                color: selected ? Colors.white24 : Colors.white10),
            boxShadow: selected
                ? [
                    BoxShadow(
                      color: const Color(0xFF00D2FF).withOpacity(0.3),
                      blurRadius: 14,
                    )
                  ]
                : [],
          ),
          child: Row(
            children: [
              Text(icon, style: const TextStyle(fontSize: 15)),
              const SizedBox(width: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.bold : FontWeight.normal,
                  color: selected ? Colors.black : Colors.white70,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== TASK CARD =====================
class TaskCard extends StatelessWidget {
  final Task task;
  const TaskCard({super.key, required this.task});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final cat = state.findCategory(task.categoryId);
    final today = AppState.dateKey(DateTime.now());
    final done = task.doneDate == today;
    final grad = catGradient(cat);
    final accent = cat != null ? Color(cat.color1) : const Color(0xFF00D2FF);

    return Dismissible(
      key: ValueKey(task.id),
      direction: DismissDirection.endToStart,
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        decoration: BoxDecoration(
          color: Colors.redAccent,
          borderRadius: BorderRadius.circular(20),
        ),
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.only(right: 22),
        child: const Icon(Icons.delete_rounded, color: Colors.white),
      ),
      onDismissed: (_) => state.deleteTask(task.id),
      child: GestureDetector(
        onTap: () => Navigator.push(
          context,
          fancyRoute(AddTaskScreen(task: task)),
        ),
        child: Container(
          margin: const EdgeInsets.only(bottom: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            gradient: LinearGradient(
              colors: [
                Colors.white.withOpacity(0.10),
                Colors.white.withOpacity(0.04),
              ],
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
            ),
            border: Border.all(color: accent.withOpacity(0.4)),
            boxShadow: [
              BoxShadow(
                color: accent.withOpacity(0.15),
                blurRadius: 16,
                spreadRadius: 1,
              ),
            ],
          ),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 74,
                decoration: BoxDecoration(
                  gradient: grad,
                  borderRadius: const BorderRadius.horizontal(
                      right: Radius.circular(20)),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              gradient: grad,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              task.timeString,
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 12,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          if (cat != null) ...[
                            const SizedBox(width: 8),
                            Text('${cat.icon} ${cat.name}',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.white70)),
                          ],
                          if (task.priority == 2) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.bolt_rounded,
                                size: 16, color: Color(0xFFFFD200)),
                          ],
                          if (task.priority == 1) ...[
                            const SizedBox(width: 6),
                            const Icon(Icons.flag_rounded,
                                size: 14, color: Colors.orangeAccent),
                          ],
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        task.title,
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          decoration:
                              done ? TextDecoration.lineThrough : null,
                        ),
                      ),
                      if (task.subCategory != null &&
                          task.subCategory!.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 2),
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.2),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            task.subCategory!,
                            style: TextStyle(
                              fontSize: 11,
                              color: accent,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                      if (task.note != null && task.note!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        Text(
                          task.note!,
                          style: const TextStyle(
                              fontSize: 11, color: Colors.white60),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(Icons.snooze_rounded,
                        size: 20, color: Colors.amberAccent),
                    onPressed: () => state.snoozeTask(task.id),
                  ),
                  IconButton(
                    icon: Icon(
                      done
                          ? Icons.check_circle_rounded
                          : Icons.radio_button_unchecked,
                      color: done
                          ? const Color(0xFF38EF7D)
                          : Colors.white38,
                    ),
                    onPressed: () => state.toggleDone(task.id),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
        ),
      ),
    );
  }
}

// ===================== ADD / EDIT TASK =====================
class AddTaskScreen extends StatefulWidget {
  final Task? task;
  final String? initialCategoryId;
  final String? initialSubCategory;

  const AddTaskScreen({
    super.key,
    this.task,
    this.initialCategoryId,
    this.initialSubCategory,
  });

  @override
  State<AddTaskScreen> createState() => _AddTaskScreenState();
}

class _AddTaskScreenState extends State<AddTaskScreen> {
  final _titleCtrl = TextEditingController();
  final _noteCtrl = TextEditingController();
  TimeOfDay _time = const TimeOfDay(hour: 8, minute: 0);
  final Set<int> _days = {};
  String? _categoryId;
  String? _subCategory;
  int _priority = 1;
  bool _sound = true;
  int _snooze = 5;

  @override
  void initState() {
    super.initState();
    if (widget.task != null) {
      final t = widget.task!;
      _titleCtrl.text = t.title;
      _noteCtrl.text = t.note ?? '';
      _time = TimeOfDay(hour: t.hour, minute: t.minute);
      _days.addAll(t.daysOfWeek);
      _categoryId = t.categoryId;
      _subCategory = t.subCategory;
      _priority = t.priority;
      _sound = t.soundEnabled;
      _snooze = t.snoozeMinutes;
    } else {
      _categoryId = widget.initialCategoryId;
      _subCategory = widget.initialSubCategory;
    }
  }

  Future<void> _save() async {
    if (_titleCtrl.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('عنوان برنامه را وارد کن')),
      );
      return;
    }
    if (_days.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('حداقل یک روز هفته را انتخاب کن')),
      );
      return;
    }
    final state = context.read<AppState>();
    final newTask = Task(
      id: widget.task?.id ?? DateTime.now().millisecondsSinceEpoch.toString(),
      title: _titleCtrl.text.trim(),
      hour: _time.hour,
      minute: _time.minute,
      categoryId: _categoryId,
      subCategory: _subCategory,
      daysOfWeek: _days.toList()..sort(),
      note: _noteCtrl.text.trim().isEmpty ? null : _noteCtrl.text.trim(),
      priority: _priority,
      soundEnabled: _sound,
      snoozeMinutes: _snooze,
      doneDate: widget.task?.doneDate,
      createdAt: widget.task?.createdAt ?? DateTime.now(),
    );
    if (widget.task == null) {
      await state.addTask(newTask);
    } else {
      await state.updateTask(newTask);
    }
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final selectedCat = state.findCategory(_categoryId);

    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: GradientText(
          widget.task == null ? 'برنامه جدید ✨' : 'ویرایش برنامه ✏️',
          style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(left: 12),
            child: FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF00D2FF),
                foregroundColor: Colors.black,
              ),
              onPressed: _save,
              child: const Text('ذخیره'),
            ),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          TextField(
            controller: _titleCtrl,
            decoration: const InputDecoration(
              labelText: 'عنوان برنامه (مثلاً فوتبال یا بدنسازی)',
              prefixIcon: Icon(Icons.title_rounded),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _noteCtrl,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'یادداشت و جزئیات (اختیاری)',
              prefixIcon: Icon(Icons.notes_rounded),
            ),
          ),
          const SizedBox(height: 16),

          GlassBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('⏰ ساعت هشدار',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 10),
                GestureDetector(
                  onTap: () async {
                    final picked = await showTimePicker(
                      context: context,
                      initialTime: _time,
                    );
                    if (picked != null) setState(() => _time = picked);
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(14),
                      gradient: const LinearGradient(
                        colors: [Color(0xFF00D2FF), Color(0xFF7F00FF)],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF00D2FF).withOpacity(0.35),
                          blurRadius: 14,
                        )
                      ],
                    ),
                    alignment: Alignment.center,
                    child: Text(
                      '${_time.hour.toString().padLeft(2, '0')}:${_time.minute.toString().padLeft(2, '0')}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 6,
                  children: [
                    _quickTime('صبح ۷', 7, 0),
                    _quickTime('ظهر ۱۳', 13, 0),
                    _quickTime('عصر ۱۸', 18, 0),
                    _quickTime('شب ۲۱', 21, 0),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('📅 روزهای تکرار',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.white)),
                    Row(
                      children: [
                        TextButton(
                          onPressed: () => setState(() {
                            _days.clear();
                            _days.addAll([0, 1, 2, 3, 4, 5, 6]);
                          }),
                          child: const Text('هر روز',
                              style: TextStyle(fontSize: 12)),
                        ),
                        TextButton(
                          onPressed: () => setState(_days.clear),
                          child: const Text('پاک',
                              style: TextStyle(
                                  fontSize: 12, color: Colors.white54)),
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: List.generate(7, (i) {
                    final sel = _days.contains(i);
                    return GestureDetector(
                      onTap: () => setState(() {
                        if (sel) {
                          _days.remove(i);
                        } else {
                          _days.add(i);
                        }
                      }),
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        width: 40,
                        height: 40,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: sel
                              ? const LinearGradient(colors: [
                                  Color(0xFF00D2FF),
                                  Color(0xFF7F00FF)
                                ])
                              : null,
                          color: sel ? null : Colors.white.withOpacity(0.08),
                          border: Border.all(
                              color: sel ? Colors.white24 : Colors.white12),
                        ),
                        child: Text(
                          _dayShort[i],
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: sel ? Colors.white : Colors.white70,
                          ),
                        ),
                      ),
                    );
                  }),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('🏷️ دسته‌بندی اصلی',
                    style: TextStyle(
                        fontWeight: FontWeight.bold, color: Colors.white)),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _catPickCard(null),
                    ...state.categories.map((c) => _catPickCard(c)),
                  ],
                ),
                if (selectedCat != null) ...[
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'زیرشاخه‌های ${selectedCat.name}',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: Colors.white70),
                      ),
                      TextButton.icon(
                        onPressed: () => _addSubDialog(selectedCat.id),
                        icon: const Icon(Icons.add, size: 16),
                        label: const Text('زیرشاخه جدید',
                            style: TextStyle(fontSize: 12)),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: selectedCat.subCategories.map((sub) {
                      final sel = _subCategory == sub;
                      return ChoiceChip(
                        selected: sel,
                        selectedColor: Color(selectedCat.color1),
                        backgroundColor: Colors.white.withOpacity(0.08),
                        label: Text(
                          sub,
                          style: TextStyle(
                            color: sel ? Colors.black : Colors.white,
                            fontWeight:
                                sel ? FontWeight.bold : FontWeight.normal,
                          ),
                        ),
                        onSelected: (_) =>
                            setState(() => _subCategory = sel ? null : sub),
                      );
                    }).toList(),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 14),

          GlassBox(
            padding: const EdgeInsets.all(14),
            child: Column(
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text('🚩 اولویت',
                        style: TextStyle(
                            fontWeight: FontWeight.bold, color: Colors.white)),
                    SegmentedButton<int>(
                      segments: const [
                        ButtonSegment(value: 0, label: Text('کم')),
                        ButtonSegment(value: 1, label: Text('متوسط')),
                        ButtonSegment(value: 2, label: Text('فوری')),
                      ],
                      selected: {_priority},
                      onSelectionChanged: (s) =>
                          setState(() => _priority = s.first),
                    ),
                  ],
                ),
                const Divider(color: Colors.white12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('🔊 صدای هشدار'),
                  value: _sound,
                  onChanged: (v) => setState(() => _sound = v),
                ),
                const Divider(color: Colors.white12),
                Row(
                  children: [
                    const Text('⏱️ تعویق:',
                        style: TextStyle(color: Colors.white70)),
                    Expanded(
                      child: Slider(
                        value: _snooze.toDouble(),
                        min: 1,
                        max: 60,
                        divisions: 59,
                        label: '$_snooze دقیقه',
                        onChanged: (v) =>
                            setState(() => _snooze = v.round()),
                      ),
                    ),
                    Text('$_snooze دقیقه',
                        style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFF00D2FF))),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  Widget _quickTime(String label, int h, int m) {
    return ActionChip(
      backgroundColor: Colors.white.withOpacity(0.08),
      label: Text(label,
          style: const TextStyle(fontSize: 11, color: Colors.white70)),
      onPressed: () => setState(() => _time = TimeOfDay(hour: h, minute: m)),
    );
  }

  Widget _catPickCard(CategoryItem? c) {
    final sel = _categoryId == c?.id;
    final grad = catGradient(c);
    return GestureDetector(
      onTap: () => setState(() {
        _categoryId = c?.id;
        _subCategory = null;
      }),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: sel ? grad : null,
          color: sel ? null : Colors.white.withOpacity(0.06),
          border: Border.all(color: sel ? Colors.white30 : Colors.white10),
          boxShadow: sel
              ? [
                  BoxShadow(
                    color: Color(c?.color1 ?? 0xFF00D2FF).withOpacity(0.4),
                    blurRadius: 12,
                  )
                ]
              : [],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(c?.icon ?? '✨', style: const TextStyle(fontSize: 15)),
            const SizedBox(width: 6),
            Text(
              c?.name ?? 'بدون دسته',
              style: TextStyle(
                fontSize: 12,
                fontWeight: sel ? FontWeight.bold : FontWeight.normal,
                color: sel ? Colors.white : Colors.white70,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _addSubDialog(String catId) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141B2D),
        title: const Text('زیرشاخه جدید'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'مثلاً: فوتبال، بدنسازی، گیم...'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('انصراف')),
          FilledButton(
            onPressed: () async {
              final name = ctrl.text.trim();
              if (name.isEmpty) return;
              await context.read<AppState>().addSubCategory(catId, name);
              if (mounted) setState(() => _subCategory = name);
              Navigator.pop(ctx);
            },
            child: const Text('افزودن و انتخاب'),
          ),
        ],
      ),
    );
  }
}

// ===================== CATEGORIES SCREEN =====================
class CategoriesScreen extends StatelessWidget {
  const CategoriesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: GradientText('مدیریت دسته‌بندی‌ها 🗂️',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          ...state.categories.map((c) {
            final grad = catGradient(c);
            final taskCount =
                state.tasks.where((t) => t.categoryId == c.id).length;
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(22),
                color: Colors.white.withOpacity(0.06),
                border: Border.all(color: Color(c.color1).withOpacity(0.4)),
                boxShadow: [
                  BoxShadow(
                    color: Color(c.color1).withOpacity(0.15),
                    blurRadius: 14,
                  )
                ],
              ),
              child: Column(
                children: [
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      gradient: grad,
                      borderRadius: const BorderRadius.vertical(
                          top: Radius.circular(22)),
                    ),
                    child: Row(
                      children: [
                        Text(c.icon, style: const TextStyle(fontSize: 26)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                c.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  fontSize: 16,
                                  color: Colors.white,
                                ),
                              ),
                              Text(
                                '$taskCount برنامه • ${c.subCategories.length} زیرشاخه',
                                style: const TextStyle(
                                    fontSize: 11, color: Colors.white70),
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_rounded,
                              color: Colors.white),
                          onPressed: () => state.deleteCategory(c.id),
                        ),
                      ],
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text('زیرشاخه‌ها:',
                            style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: Colors.white70)),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            ...c.subCategories.map((sub) => Chip(
                                  backgroundColor:
                                      Color(c.color1).withOpacity(0.2),
                                  side: BorderSide(
                                      color: Color(c.color1).withOpacity(0.5)),
                                  label: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(sub,
                                          style: const TextStyle(
                                              fontSize: 12,
                                              color: Colors.white)),
                                      const SizedBox(width: 4),
                                      GestureDetector(
                                        onTap: () => state.removeSubCategory(
                                            c.id, sub),
                                        child: const Icon(Icons.close,
                                            size: 14, color: Colors.white60),
                                      ),
                                    ],
                                  ),
                                )),
                            ActionChip(
                              backgroundColor: Colors.white.withOpacity(0.08),
                              avatar: const Icon(Icons.add,
                                  size: 16, color: Color(0xFF00D2FF)),
                              label: const Text('افزودن زیرشاخه',
                                  style: TextStyle(
                                      fontSize: 12,
                                      color: Color(0xFF00D2FF))),
                              onPressed: () => _addSubDialog(context, c.id),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          }),
          const SizedBox(height: 6),
          SizedBox(
            height: 52,
            child: FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF00D2FF),
                foregroundColor: Colors.black,
              ),
              onPressed: () => _showAddCategoryDialog(context),
              icon: const Icon(Icons.add_rounded),
              label: const Text('ساخت دسته‌بندی جدید',
                  style: TextStyle(fontWeight: FontWeight.bold)),
            ),
          ),
          const SizedBox(height: 30),
        ],
      ),
    );
  }

  void _addSubDialog(BuildContext context, String catId) {
    final ctrl = TextEditingController();
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141B2D),
        title: const Text('زیرشاخه جدید'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(
              hintText: 'مثلاً: بدنسازی، فوتبال، کافه...'),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('انصراف')),
          FilledButton(
            onPressed: () {
              context.read<AppState>().addSubCategory(catId, ctrl.text);
              Navigator.pop(ctx);
            },
            child: const Text('افزودن'),
          ),
        ],
      ),
    );
  }

  void _showAddCategoryDialog(BuildContext context) {
    final nameCtrl = TextEditingController();
    final iconCtrl = TextEditingController(text: '🎯');
    final subsCtrl = TextEditingController();
    int c1 = 0xFF00D2FF;
    int c2 = 0xFF7F00FF;

    final gradients = [
      [0xFF00C9A7, 0xFF005BEA],
      [0xFFF857A6, 0xFFFF5858],
      [0xFF4776E6, 0xFF8E54E9],
      [0xFFF7971E, 0xFFFFD200],
      [0xFF11998E, 0xFF38EF7D],
      [0xFF00D2FF, 0xFF7F00FF],
      [0xFFFF512F, 0xFFDD2476],
    ];

    showDialog(
      context: context,
      builder: (_) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          backgroundColor: const Color(0xFF141B2D),
          title: const Text('دسته‌بندی جدید'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                    controller: nameCtrl,
                    decoration:
                        const InputDecoration(labelText: 'نام دسته')),
                const SizedBox(height: 8),
                TextField(
                    controller: iconCtrl,
                    decoration: const InputDecoration(
                        labelText: 'ایموجی (مثلاً 🏋️ یا 🎮)')),
                const SizedBox(height: 8),
                TextField(
                  controller: subsCtrl,
                  decoration: const InputDecoration(
                      labelText: 'زیرشاخه‌ها با کاما (بدنسازی، فوتبال)'),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  children: gradients.map((g) {
                    final sel = c1 == g[0] && c2 == g[1];
                    return GestureDetector(
                      onTap: () => setState(() {
                        c1 = g[0];
                        c2 = g[1];
                      }),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          gradient: LinearGradient(
                              colors: [Color(g[0]), Color(g[1])]),
                          border: Border.all(
                            color: sel ? Colors.white : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('انصراف')),
            FilledButton(
              onPressed: () {
                if (nameCtrl.text.trim().isEmpty) return;
                final subs = subsCtrl.text
                    .split('،')
                    .expand((e) => e.split(','))
                    .map((e) => e.trim())
                    .where((e) => e.isNotEmpty)
                    .toList();
                context.read<AppState>().addCategory(
                      CategoryItem(
                        id: DateTime.now().millisecondsSinceEpoch.toString(),
                        name: nameCtrl.text.trim(),
                        color1: c1,
                        color2: c2,
                        icon: iconCtrl.text.trim().isEmpty
                            ? '🎯'
                            : iconCtrl.text.trim(),
                        subCategories: subs,
                      ),
                    );
                Navigator.pop(ctx);
              },
              child: const Text('افزودن'),
            ),
          ],
        ),
      ),
    );
  }
}

// ===================== CALENDAR =====================
class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});
  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  DateTime _focused = DateTime.now();
  DateTime _selected = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final persianDay = (_selected.weekday + 1) % 7;
    final dayTasks = state.tasks
        .where((t) => t.daysOfWeek.contains(persianDay))
        .toList()
      ..sort((a, b) => a.timeString.compareTo(b.timeString));

    return Scaffold(
      backgroundColor: const Color(0xFF0A0E1A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: GradientText('تقویم برنامه‌ها 📅',
            style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 17)),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: GlassBox(
              padding: const EdgeInsets.all(8),
              child: TableCalendar(
                firstDay: DateTime(2020),
                lastDay: DateTime(2035),
                focusedDay: _focused,
                selectedDayPredicate: (d) => isSameDay(d, _selected),
                onDaySelected: (sel, foc) => setState(() {
                  _selected = sel;
                  _focused = foc;
                }),
                calendarFormat: CalendarFormat.month,
                locale: 'fa_IR',
                headerStyle: const HeaderStyle(
                  formatButtonVisible: false,
                  titleCentered: true,
                  titleTextStyle: TextStyle(
                      color: Colors.white, fontWeight: FontWeight.bold),
                  leftChevronIcon:
                      Icon(Icons.chevron_left, color: Colors.white70),
                  rightChevronIcon:
                      Icon(Icons.chevron_right, color: Colors.white70),
                ),
                daysOfWeekStyle: const DaysOfWeekStyle(
                  weekdayStyle: TextStyle(color: Colors.white60),
                  weekendStyle: TextStyle(color: Colors.amberAccent),
                ),
                calendarStyle: CalendarStyle(
                  outsideDaysVisible: false,
                  defaultTextStyle: const TextStyle(color: Colors.white),
                  weekendTextStyle: const TextStyle(color: Colors.white70),
                  todayDecoration: BoxDecoration(
                    color: const Color(0xFF00D2FF).withOpacity(0.35),
                    shape: BoxShape.circle,
                  ),
                  selectedDecoration: const BoxDecoration(
                    gradient: LinearGradient(
                        colors: [Color(0xFF00D2FF), Color(0xFF7F00FF)]),
                    shape: BoxShape.circle,
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: dayTasks.isEmpty
                ? const Center(
                    child: Text('برنامه‌ای برای این روز نیست',
                        style: TextStyle(color: Colors.white60)),
                  )
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: dayTasks.length,
                    itemBuilder: (_, i) => TaskCard(task: dayTasks[i]),
                  ),
          ),
        ],
      ),
    );
  }
}
