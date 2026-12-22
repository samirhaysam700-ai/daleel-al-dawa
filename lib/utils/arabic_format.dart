class ArabicFormat {
  static const List<String> months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  /// Ordered starting with Saturday for Arabic UI display.
  /// `bit` matches Android Calendar.DAY_OF_WEEK - 1 (Sun=0 .. Sat=6).
  static const List<({int bit, String shortName, String fullName})> weekdays = [
    (bit: 6, shortName: 'سبت', fullName: 'السبت'),
    (bit: 0, shortName: 'أحد', fullName: 'الأحد'),
    (bit: 1, shortName: 'إثنين', fullName: 'الإثنين'),
    (bit: 2, shortName: 'ثلاثاء', fullName: 'الثلاثاء'),
    (bit: 3, shortName: 'أربعاء', fullName: 'الأربعاء'),
    (bit: 4, shortName: 'خميس', fullName: 'الخميس'),
    (bit: 5, shortName: 'جمعة', fullName: 'الجمعة'),
  ];

  static String weekdayNameFromDart(int dartWeekday) {
    const names = {
      DateTime.saturday: 'السبت',
      DateTime.sunday: 'الأحد',
      DateTime.monday: 'الإثنين',
      DateTime.tuesday: 'الثلاثاء',
      DateTime.wednesday: 'الأربعاء',
      DateTime.thursday: 'الخميس',
      DateTime.friday: 'الجمعة',
    };
    return names[dartWeekday] ?? '';
  }

  /// Formats "HH:mm" (24h) into "8:00 ص" or "9:30 م".
  static String time12h(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length != 2) return hhmm;
    final h24 = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    final period = h24 < 12 ? 'ص' : 'م';
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final mm = m.toString().padLeft(2, '0');
    return '$h12:$mm $period';
  }

  static String time12hFromMillis(int millis) {
    final dt = DateTime.fromMillisecondsSinceEpoch(millis);
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return time12h('$hh:$mm');
  }

  static String isoDate(DateTime dt) {
    final y = dt.year.toString().padLeft(4, '0');
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }

  static DateTime? parseIsoDate(String? iso) {
    if (iso == null || iso.isEmpty) return null;
    final parts = iso.split('-');
    if (parts.length != 3) return null;
    final y = int.tryParse(parts[0]);
    final m = int.tryParse(parts[1]);
    final d = int.tryParse(parts[2]);
    if (y == null || m == null || d == null) return null;
    return DateTime(y, m, d);
  }

  static String headerDate(DateTime dt) {
    final wd = weekdayNameFromDart(dt.weekday);
    final month = months[dt.month - 1];
    return '$wd، ${dt.day} $month';
  }

  static String shortDate(String? iso) {
    final dt = parseIsoDate(iso);
    if (dt == null) return '';
    return '${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String relativeDayLabel(String iso) {
    final dt = parseIsoDate(iso);
    if (dt == null) return iso;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(dt.year, dt.month, dt.day);
    final diff = today.difference(target).inDays;
    if (diff == 0) return 'اليوم • ${dt.day} ${months[dt.month - 1]}';
    if (diff == 1) return 'أمس • ${dt.day} ${months[dt.month - 1]}';
    final wd = weekdayNameFromDart(dt.weekday);
    return '$wd • ${dt.day} ${months[dt.month - 1]} ${dt.year}';
  }

  static String daysSummary(int daysMask) {
    if (daysMask == 127) return 'يومياً';
    if (daysMask == 0) return 'بدون أيام محددة';
    final selected = weekdays
        .where((w) => (daysMask & (1 << w.bit)) != 0)
        .map((w) => w.shortName)
        .toList();
    if (selected.length == 7) return 'يومياً';
    return selected.join('، ');
  }

  static String delayLabel(int scheduledAtMillis, int confirmedAtMillis) {
    final diffMin = ((confirmedAtMillis - scheduledAtMillis) / 60000).round();
    if (diffMin <= 1 && diffMin >= -1) return 'في الميعاد';
    if (diffMin < -1) return 'بدري ${diffMin.abs()} د';
    if (diffMin < 60) return 'بعد $diffMin د';
    final hours = diffMin ~/ 60;
    final mins = diffMin % 60;
    if (mins == 0) return 'بعد $hours س';
    return 'بعد $hours س و$mins د';
  }
}
