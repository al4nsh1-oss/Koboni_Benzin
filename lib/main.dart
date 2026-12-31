import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await NotificationService.instance.init();
  runApp(const FuelCouponApp());
}

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  static const String _channelId = 'fuel_coupon_renewal_channel';
  static const String _channelName = 'نوێبوونەوەی کۆبۆنی بەنزین';
  static const String _channelDesc =
      'ئاگادارکردنەوە لە هەموو ڕۆژێکی نوێبوونەوەی کۆبۆنی بەنزین (هەر ٥ ڕۆژ جارێک)';

  bool _initialized = false;

  Future<void> init() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation('Asia/Baghdad'));
    } catch (_) {
      tz.setLocalLocation(tz.UTC);
    }

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidSettings);
    await _plugin.initialize(initSettings);
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await init();
    final androidPlugin = _plugin.resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin>();
    if (androidPlugin == null) return true;
    final granted = await androidPlugin.requestNotificationsPermission();
    return granted ?? true;
  }

  NotificationDetails _details() {
    return const NotificationDetails(
      android: AndroidNotificationDetails(
        _channelId,
        _channelName,
        channelDescription: _channelDesc,
        importance: Importance.high,
        priority: Priority.high,
        playSound: true,
        enableVibration: true,
        icon: '@mipmap/ic_launcher',
      ),
    );
  }

  Future<void> showTestNotification() async {
    await init();
    await requestPermission();
    await _plugin.show(
      999,
      'کۆبۆنی بەنزین نوێ بوویەوە!',
      'ئەمە ئاگادارکردنەوەی تاقیکارییە — ڕۆژانی نوێبوونەوە بەم شێوەیە ئاگادار دەکرێیتەوە.',
      _details(),
    );
  }

  /// Schedules notifications for the next 20 renewal cycles (~100 days).
  Future<void> scheduleRenewalNotifications({
    required DateTime startDateUtc,
    required int cycleLength,
    required int hour,
    required int minute,
    required bool enabled,
  }) async {
    await init();
    await _plugin.cancelAll();
    if (!enabled) return;

    final nowTz = tz.TZDateTime.now(tz.local);
    final todayUtc = DateTime.utc(nowTz.year, nowTz.month, nowTz.day);
    final diff = todayUtc.difference(startDateUtc).inDays;
    final cycleIndex = ((diff % cycleLength) + cycleLength) % cycleLength;
    final currentCycleStart = todayUtc.subtract(Duration(days: cycleIndex));

    int scheduledCount = 0;
    for (int cycleOffset = 0; cycleOffset < 25 && scheduledCount < 20; cycleOffset++) {
      final renewalDate =
          currentCycleStart.add(Duration(days: cycleOffset * cycleLength));
      final scheduledTz = tz.TZDateTime(
        tz.local,
        renewalDate.year,
        renewalDate.month,
        renewalDate.day,
        hour,
        minute,
      );

      if (scheduledTz.isAfter(nowTz)) {
        await _plugin.zonedSchedule(
          100 + scheduledCount,
          'کۆبۆنی بەنزین نوێ بوویەوە!',
          'ئەمڕۆ (${renewalDate.day}/${renewalDate.month}/${renewalDate.year}) ڕۆژی یەکەمی خولی نوێی کۆبۆنی بەنزینە.',
          scheduledTz,
          _details(),
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          uiLocalNotificationDateInterpretation:
              UILocalNotificationDateInterpretation.absoluteTime,
        );
        scheduledCount++;
      }
    }
  }
}

class FuelCouponApp extends StatelessWidget {
  const FuelCouponApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'کۆبۆنی بەنزین',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        useMaterial3: true,
        scaffoldBackgroundColor: const Color(0xFF121518),
        colorScheme: const ColorScheme.dark(
          primary: Color(0xFF39D37B),
          surface: Color(0xFF1E2226),
        ),
      ),
      builder: (context, child) {
        return Directionality(
          textDirection: TextDirection.rtl,
          child: child ?? const SizedBox.shrink(),
        );
      },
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
  static const String _keyStartDate = 'coupon_start_date';
  static const String _keyLastFillDate = 'coupon_last_fill_date';
  static const String _keyNotifyEnabled = 'coupon_notify_enabled';
  static const String _keyNotifyHour = 'coupon_notify_hour';
  static const String _keyNotifyMinute = 'coupon_notify_minute';

  static const int _cycleLength = 5;

  static const List<String> _weekdays = [
    '',
    'دووشەممە',
    'سێشەممە',
    'چوارشەممە',
    'پێنجشەممە',
    'هەینی',
    'شەممە',
    'یەکشەممە',
  ];

  static const List<String> _shortWeekdays = [
    'یەک',
    'دوو',
    'سێ',
    'چوار',
    'پێنج',
    'هەینی',
    'شەممە',
  ];

  static const List<String> _months = [
    '',
    'کانوونی دووەم',
    'شوبات',
    'ئازار',
    'نیسان',
    'ئایار',
    'حوزەیران',
    'تەمموز',
    'ئاب',
    'ئەیلوول',
    'تشرینی یەکەم',
    'تشرینی دووەم',
    'کانوونی یەکەم',
  ];

  static const List<String> _dayTitles = [
    '',
    'ڕۆژی یەکەم',
    'ڕۆژی دووەم',
    'ڕۆژی سێیەم',
    'ڕۆژی چوارەم',
    'ڕۆژی پێنجەم و کۆتایی',
  ];

  // ڕۆژی بنەڕەتی دەستپێکی خول: 31/12/2026
  DateTime _startDate = DateTime.utc(2026, 12, 31);
  DateTime? _lastFillDate;
  bool _notifyEnabled = true;
  int _notifyHour = 8;
  int _notifyMinute = 0;

  DateTime _now = DateTime.now();
  DateTime _displayedMonth = DateTime.utc(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );
  Timer? _timer;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _loadData();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) {
        setState(() {
          _now = DateTime.now();
        });
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  DateTime _toUtcDate(DateTime d) => DateTime.utc(d.year, d.month, d.day);

  String _serializeDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  DateTime? _parseDate(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    final parts = raw.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime.utc(y, m, d);
  }

  String _formatTime(int hour, int minute) {
    final h = hour.toString().padLeft(2, '0');
    final m = minute.toString().padLeft(2, '0');
    return '$h:$m';
  }

  Future<void> _loadData() async {
    final prefs = await SharedPreferences.getInstance();
    final savedStart = _parseDate(prefs.getString(_keyStartDate));
    final savedFill = _parseDate(prefs.getString(_keyLastFillDate));
    final savedNotifyEnabled = prefs.getBool(_keyNotifyEnabled) ?? true;
    final savedHour = prefs.getInt(_keyNotifyHour) ?? 8;
    final savedMinute = prefs.getInt(_keyNotifyMinute) ?? 0;

    if (!mounted) return;
    setState(() {
      if (savedStart != null) _startDate = savedStart;
      _lastFillDate = savedFill;
      _notifyEnabled = savedNotifyEnabled;
      _notifyHour = savedHour;
      _notifyMinute = savedMinute;
      _loading = false;
    });

    if (_notifyEnabled) {
      await NotificationService.instance.requestPermission();
    }
    await _rescheduleNotifications();
  }

  Future<void> _rescheduleNotifications() async {
    await NotificationService.instance.scheduleRenewalNotifications(
      startDateUtc: _startDate,
      cycleLength: _cycleLength,
      hour: _notifyHour,
      minute: _notifyMinute,
      enabled: _notifyEnabled,
    );
  }

  Future<void> _setStartDate(DateTime date) async {
    final normalized = _toUtcDate(date);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_keyStartDate, _serializeDate(normalized));

    if (!mounted) return;
    setState(() {
      _startDate = normalized;
    });
    await _rescheduleNotifications();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'بەرواری دەستپێک گۆڕدرا بۆ ${normalized.day}/${normalized.month}/${normalized.year} و ئاگادارکردنەوەکان نوێکرانەوە',
        ),
        backgroundColor: const Color(0xFF1E4D32),
      ),
    );
  }

  Future<void> _setNotificationSettings({
    required bool enabled,
    required int hour,
    required int minute,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_keyNotifyEnabled, enabled);
    await prefs.setInt(_keyNotifyHour, hour);
    await prefs.setInt(_keyNotifyMinute, minute);

    if (enabled) {
      await NotificationService.instance.requestPermission();
    }

    if (!mounted) return;
    setState(() {
      _notifyEnabled = enabled;
      _notifyHour = hour;
      _notifyMinute = minute;
    });
    await _rescheduleNotifications();
  }

  int _cycleIndexForDate(DateTime date) {
    final diff = _toUtcDate(date).difference(_startDate).inDays;
    return ((diff % _cycleLength) + _cycleLength) % _cycleLength;
  }

  bool _isFilledInCycle(DateTime cycleStart, DateTime nextRenewal) {
    final last = _lastFillDate;
    if (last == null) return false;
    return !last.isBefore(cycleStart) && last.isBefore(nextRenewal);
  }

  Future<void> _toggleRefuel(
    DateTime todayUtc,
    DateTime cycleStart,
    DateTime nextRenewal,
  ) async {
    final prefs = await SharedPreferences.getInstance();
    final filled = _isFilledInCycle(cycleStart, nextRenewal);

    if (filled) {
      await prefs.remove(_keyLastFillDate);
      if (!mounted) return;
      setState(() {
        _lastFillDate = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تۆماری بەنزین تێکردن هەڵوەشێنرایەوە')),
      );
    } else {
      await prefs.setString(_keyLastFillDate, _serializeDate(todayUtc));
      if (!mounted) return;
      setState(() {
        _lastFillDate = todayUtc;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تێکردنی بەنزین بۆ ئەم خولە تۆمار کرا'),
          backgroundColor: Color(0xFF1E4D32),
        ),
      );
    }
  }

  Future<void> _pickStartDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateTime(_startDate.year, _startDate.month, _startDate.day),
      firstDate: DateTime(2020),
      lastDate: DateTime(2035),
      helpText: 'ڕۆژی یەکەمی نوێبوونەوە هەڵبژێرە',
      cancelText: 'داخستن',
      confirmText: 'پەسەندکردن',
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.dark(
              primary: Color(0xFF39D37B),
              onPrimary: Color(0xFF0A1F12),
              surface: Color(0xFF1E2226),
              onSurface: Colors.white,
            ),
          ),
          child: child!,
        );
      },
    );
    if (picked != null) {
      await _setStartDate(picked);
    }
  }

  void _openSettingsSheet() {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: const Color(0xFF1E2226),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (context, setModalState) {
            return Directionality(
              textDirection: TextDirection.rtl,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Center(
                      child: Container(
                        width: 44,
                        height: 4,
                        decoration: BoxDecoration(
                          color: const Color(0xFF3B434B),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'ڕێکخستنەکان و ئاگادارکردنەوە',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 12),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      activeColor: const Color(0xFF39D37B),
                      title: const Text('ئاگادارکردنەوەی نوێبوونەوە'),
                      subtitle: const Text(
                        'هەموو ٥ ڕۆژ جارێک لە ڕۆژی نوێبوونەوەدا',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9AA3AA),
                        ),
                      ),
                      value: _notifyEnabled,
                      onChanged: (val) async {
                        await _setNotificationSettings(
                          enabled: val,
                          hour: _notifyHour,
                          minute: _notifyMinute,
                        );
                        setModalState(() {});
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.access_time_rounded,
                        color: Color(0xFF39D37B),
                      ),
                      title: const Text('کاتی ئاگادارکردنەوە'),
                      trailing: Text(
                        _formatTime(_notifyHour, _notifyMinute),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF39D37B),
                        ),
                      ),
                      onTap: () async {
                        final picked = await showTimePicker(
                          context: context,
                          initialTime: TimeOfDay(
                            hour: _notifyHour,
                            minute: _notifyMinute,
                          ),
                          helpText: 'کاتی نۆتیفیکەیشن هەڵبژێرە',
                          cancelText: 'داخستن',
                          confirmText: 'پەسەندکردن',
                        );
                        if (picked != null) {
                          await _setNotificationSettings(
                            enabled: _notifyEnabled,
                            hour: picked.hour,
                            minute: picked.minute,
                          );
                          setModalState(() {});
                        }
                      },
                    ),
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      leading: const Icon(
                        Icons.calendar_today_rounded,
                        color: Color(0xFF39D37B),
                      ),
                      title: const Text('بەرواری دەستپێکی خول'),
                      trailing: Text(
                        '${_startDate.day}/${_startDate.month}/${_startDate.year}',
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      onTap: () async {
                        Navigator.of(ctx).pop();
                        await _pickStartDate();
                      },
                    ),
                    const SizedBox(height: 12),
                    OutlinedButton.icon(
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(this.context);
                        final nav = Navigator.of(ctx);
                        await NotificationService.instance
                            .showTestNotification();
                        if (!mounted) return;
                        if (nav.canPop()) nav.pop();
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('ئاگادارکردنەوەی تاقیکاری نێردرا'),
                            backgroundColor: Color(0xFF1E4D32),
                          ),
                        );
                      },
                      style: OutlinedButton.styleFrom(
                        foregroundColor: const Color(0xFF39D37B),
                        side: const BorderSide(color: Color(0xFF39D37B)),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.notifications_active_rounded),
                      label: const Text(
                        'تاقیکردنەوەی ئاگادارکردنەوە ئێستا',
                        style: TextStyle(fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _confirmSetDayAsStart(DateTime date) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF1E2226),
        title: const Text('گۆڕینی ڕۆژی نوێبوونەوە'),
        content: Text(
          'ئایا دەتەوێت بەرواری ${date.day}/${date.month}/${date.year} بکەیتە ڕۆژی یەکەم و دەستپێکی خولە ٥ ڕۆژەکە؟',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('نەخێر', style: TextStyle(color: Colors.grey)),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFF39D37B),
              foregroundColor: const Color(0xFF0A1F12),
            ),
            child: const Text('بەڵێ، بیگۆڕە'),
          ),
        ],
      ),
    );
    if (confirm == true) {
      await _setStartDate(date);
    }
  }

  void _changeMonth(int delta) {
    setState(() {
      _displayedMonth = DateTime.utc(
        _displayedMonth.year,
        _displayedMonth.month + delta,
        1,
      );
    });
  }

  String _formatCountdown(Duration raw) {
    final d = raw.isNegative ? Duration.zero : raw;
    final days = d.inDays;
    final hours = d.inHours % 24;
    final minutes = d.inMinutes % 60;
    final seconds = d.inSeconds % 60;
    return '$days ڕۆژ  •  $hours کاتژمێر  •  $minutes خولەک  •  $seconds چرکە';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Scaffold(
        body: Center(
          child: CircularProgressIndicator(color: Color(0xFF39D37B)),
        ),
      );
    }

    final todayUtc = _toUtcDate(_now);
    final cycleIndex = _cycleIndexForDate(todayUtc);
    final dayNumber = cycleIndex + 1;
    final cycleStart = todayUtc.subtract(Duration(days: cycleIndex));
    final nextRenewal = cycleStart.add(const Duration(days: _cycleLength));
    final nextRenewalLocalMidnight = DateTime(
      nextRenewal.year,
      nextRenewal.month,
      nextRenewal.day,
    );
    final remaining = nextRenewalLocalMidnight.difference(_now);
    final isFilled = _isFilledInCycle(cycleStart, nextRenewal);

    final activeColor =
        isFilled ? const Color(0xFF60A5FA) : const Color(0xFF39D37B);

    return Scaffold(
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // سەردێڕ
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'کۆبۆنی بەنزین',
                        style: TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        'خولی ٥ ڕۆژ جارێک نوێ دەبێتەوە',
                        style: TextStyle(
                          fontSize: 12,
                          color: Color(0xFF9AA3AA),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    children: [
                      IconButton.filledTonal(
                        onPressed: _openSettingsSheet,
                        tooltip: 'ئاگادارکردنەوەکان',
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF1E2226),
                        ),
                        icon: Icon(
                          _notifyEnabled
                              ? Icons.notifications_active_rounded
                              : Icons.notifications_off_outlined,
                          color: _notifyEnabled
                              ? const Color(0xFF39D37B)
                              : Colors.grey,
                        ),
                      ),
                      const SizedBox(width: 6),
                      IconButton.filledTonal(
                        onPressed: _openSettingsSheet,
                        tooltip: 'ڕێکخستنەکان',
                        style: IconButton.styleFrom(
                          backgroundColor: const Color(0xFF1E2226),
                        ),
                        icon: const Icon(Icons.settings, color: Colors.white),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 16),

              // شریتی ٥ ڕۆژەکەی ئەم خولە
              Row(
                children: List.generate(_cycleLength, (i) {
                  final date = cycleStart.add(Duration(days: i));
                  final isToday = date == todayUtc;
                  final isPast = date.isBefore(todayUtc);
                  return Expanded(
                    child: Container(
                      margin: EdgeInsets.only(
                        left: i < _cycleLength - 1 ? 6 : 0,
                      ),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      decoration: BoxDecoration(
                        color:
                            isToday ? Colors.white : const Color(0xFF1E2226),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: isToday
                              ? Colors.white
                              : isPast
                                  ? const Color(0xFF39D37B).withAlpha(90)
                                  : const Color(0xFF2B3137),
                        ),
                      ),
                      child: Column(
                        children: [
                          Text(
                            _weekdays[date.weekday],
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              color: isToday
                                  ? Colors.black87
                                  : const Color(0xFF9AA3AA),
                              fontWeight: isToday
                                  ? FontWeight.w600
                                  : FontWeight.normal,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            '${i + 1}',
                            style: TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.bold,
                              color: isToday ? Colors.black : Colors.white,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${date.day}/${date.month}',
                            style: TextStyle(
                              fontSize: 10,
                              color: isToday
                                  ? Colors.black54
                                  : const Color(0xFF7B858D),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
              ),
              const SizedBox(height: 16),

              // کارتی سەرەکی پێوەرەکە
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2226),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(color: const Color(0xFF2A3036)),
                ),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'بەشی سووتەمەنی',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFFD5DCE1),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: activeColor.withAlpha(35),
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${todayUtc.day}/${todayUtc.month}/${todayUtc.year}',
                            style: TextStyle(
                              fontSize: 12,
                              color: activeColor,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 22),

                    // پێوەری کەوانەیی ٥ بەش
                    SizedBox(
                      width: 240,
                      height: 132,
                      child: Stack(
                        alignment: Alignment.bottomCenter,
                        children: [
                          CustomPaint(
                            size: const Size(240, 132),
                            painter: FuelGaugePainter(
                              filledSegments: dayNumber,
                              activeColor: activeColor,
                              trackColor: const Color(0xFF2C333A),
                            ),
                          ),
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.local_gas_station_rounded,
                                  color: activeColor,
                                  size: 28,
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  isFilled
                                      ? 'تێکراوە (بەکارهاتووە)'
                                      : 'کۆبۆن کارایە',
                                  style: TextStyle(
                                    fontSize: 13,
                                    color: isFilled
                                        ? const Color(0xFF93C5FD)
                                        : const Color(0xFFA7F3D0),
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '$dayNumber / $_cycleLength',
                                  style: const TextStyle(
                                    fontSize: 30,
                                    fontWeight: FontWeight.bold,
                                    height: 1.15,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      _dayTitles[dayNumber],
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 18),

                    // دوگمەی تۆمارکردنی تێکردن
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: ElevatedButton.icon(
                        onPressed: () => _toggleRefuel(
                          todayUtc,
                          cycleStart,
                          nextRenewal,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: isFilled
                              ? const Color(0xFF2A323B)
                              : const Color(0xFF39D37B),
                          foregroundColor: isFilled
                              ? Colors.white
                              : const Color(0xFF0A1F12),
                          elevation: 0,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: Icon(
                          isFilled
                              ? Icons.undo_rounded
                              : Icons.check_circle_outline_rounded,
                        ),
                        label: Text(
                          isFilled
                              ? 'هەڵوەشاندنەوەی تۆمار'
                              : 'تۆمارکردنی بەنزین تێکردن',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // کارتی دوایین تێکردن
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2226),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF2A3036)),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFF39D37B).withAlpha(28),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.history_rounded,
                        color: Color(0xFF39D37B),
                        size: 20,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'دوایین تێکردن',
                      style: TextStyle(
                        fontSize: 14,
                        color: Color(0xFF9AA3AA),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      _lastFillDate == null
                          ? 'هێشتا تۆمار نەکراوە'
                          : '${_weekdays[_lastFillDate!.weekday]} ${_lastFillDate!.day} / ${_months[_lastFillDate!.month]}',
                      style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // کارتی نوێبوونەوەی داهاتوو و تایمەر
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF1E2226),
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: const Color(0xFF2A3036)),
                ),
                child: Column(
                  children: [
                    const Text(
                      'نوێبوونەوەی داهاتوو',
                      style: TextStyle(
                        fontSize: 13,
                        color: Color(0xFF9AA3AA),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      '${_weekdays[nextRenewal.weekday]}  ${nextRenewal.day} / ${_months[nextRenewal.month]}',
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF14181C),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        _formatCountdown(remaining),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF39D37B),
                        ),
                      ),
                    ),
                    if (_notifyEnabled) ...[
                      const SizedBox(height: 8),
                      Text(
                        'ئاگادارکردنەوە چالاکە — کاتژمێر ${_formatTime(_notifyHour, _notifyMinute)}',
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF8C969E),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // ڕۆژمێری مانگانە
              _buildCalendarCard(todayUtc),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCalendarCard(DateTime todayUtc) {
    final year = _displayedMonth.year;
    final month = _displayedMonth.month;
    final firstDay = DateTime.utc(year, month, 1);
    final leadingEmpty = firstDay.weekday % 7;
    final daysInMonth = DateTime.utc(year, month + 1, 0).day;
    final totalCells = ((leadingEmpty + daysInMonth + 6) ~/ 7) * 7;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF1E2226),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFF2A3036)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                onPressed: () => _changeMonth(-1),
                tooltip: 'مانگی پێشوو',
                icon: const Icon(Icons.chevron_right_rounded),
              ),
              Text(
                '${_months[month]} $year',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              IconButton(
                onPressed: () => _changeMonth(1),
                tooltip: 'مانگی داهاتوو',
                icon: const Icon(Icons.chevron_left_rounded),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'ڕۆژە سەوزەکان ڕۆژی نوێبوونەوەن — پەنجە لە هەر ڕۆژێک بدە بۆ گۆڕینی دەستپێک',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: Color(0xFF8C969E)),
          ),
          const SizedBox(height: 12),
          Row(
            children: _shortWeekdays
                .map(
                  (w) => Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 11,
                          color: Color(0xFF9AA3AA),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            itemCount: totalCells,
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 6,
              childAspectRatio: 1.05,
            ),
            itemBuilder: (context, index) {
              final cellDate = firstDay.add(
                Duration(days: index - leadingEmpty),
              );
              final isCurrentMonth = cellDate.month == month;
              final isRenewalDay = _cycleIndexForDate(cellDate) == 0;
              final isToday = cellDate == todayUtc;

              Color bgColor = Colors.transparent;
              Color textColor = isCurrentMonth
                  ? Colors.white
                  : const Color(0xFF4F575E);

              if (isRenewalDay && isCurrentMonth) {
                bgColor = const Color(0xFF39D37B);
                textColor = const Color(0xFF0A1F12);
              } else if (isRenewalDay && !isCurrentMonth) {
                bgColor = const Color(0xFF39D37B).withAlpha(55);
                textColor = const Color(0xFFB7F4CF);
              }

              return InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _confirmSetDayAsStart(cellDate),
                child: Container(
                  decoration: BoxDecoration(
                    color: bgColor,
                    borderRadius: BorderRadius.circular(10),
                    border: isToday
                        ? Border.all(color: Colors.white, width: 2)
                        : Border.all(
                            color: isCurrentMonth
                                ? const Color(0xFF2D343B)
                                : const Color(0xFF22272C),
                          ),
                  ),
                  child: Center(
                    child: Text(
                      '${cellDate.day}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isRenewalDay || isToday
                            ? FontWeight.bold
                            : FontWeight.normal,
                        color: textColor,
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

class FuelGaugePainter extends CustomPainter {
  final int filledSegments;
  final Color activeColor;
  final Color trackColor;

  FuelGaugePainter({
    required this.filledSegments,
    required this.activeColor,
    required this.trackColor,
  });

  @override
  void paint(Canvas canvas, Size size) {
    const int segments = 5;
    const double strokeWidth = 22;
    const double gap = 0.065;

    final center = Offset(size.width / 2, size.height - strokeWidth / 2);
    final radius = math.min(
      size.width / 2 - strokeWidth / 2,
      size.height - strokeWidth,
    );
    if (radius <= 0) return;

    final rect = Rect.fromCircle(center: center, radius: radius);
    const double segmentSweep = (math.pi - (segments - 1) * gap) / segments;

    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.butt;

    for (int i = 0; i < segments; i++) {
      paint.color = i < filledSegments ? activeColor : trackColor;
      final startAngle = -i * (segmentSweep + gap);
      canvas.drawArc(rect, startAngle, -segmentSweep, false, paint);
    }
  }

  @override
  bool shouldRepaint(covariant FuelGaugePainter oldDelegate) {
    return oldDelegate.filledSegments != filledSegments ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.trackColor != trackColor;
  }
}
