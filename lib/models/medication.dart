import 'package:flutter/material.dart';

enum MealTiming {
  beforeFood('before_food', 'قبل الأكل', Icons.restaurant_outlined),
  afterFood('after_food', 'بعد الأكل', Icons.restaurant_rounded),
  withFood('with_food', 'مع الأكل', Icons.lunch_dining_rounded),
  emptyStomach('empty_stomach', 'على الريق (معدة فارغة)', Icons.wb_twilight_rounded),
  bedtime('bedtime', 'قبل النوم', Icons.bedtime_rounded),
  anytime('anytime', 'قبل أو بعد الأكل', Icons.schedule_rounded);

  const MealTiming(this.code, this.label, this.icon);

  final String code;
  final String label;
  final IconData icon;

  static MealTiming fromCode(String? code) {
    for (final v in MealTiming.values) {
      if (v.code == code) return v;
    }
    return MealTiming.anytime;
  }
}

class Medication {
  const Medication({
    required this.id,
    required this.name,
    required this.dose,
    required this.times,
    this.timeSounds = const {},
    this.mealTiming = MealTiming.anytime,
    this.guidance = '',
    this.drugImageUrl = '',
    required this.daysMask,
    this.startDate,
    this.endDate,
    required this.enabled,
    required this.createdAt,
    required this.updatedAt,
  });

  final int id;
  final String name;
  final String dose;
  final List<String> times;
  final Map<String, Map<String, dynamic>> timeSounds;
  final MealTiming mealTiming;
  final String guidance;
  final String drugImageUrl;
  final int daysMask;
  final String? startDate;
  final String? endDate;
  final bool enabled;
  final int createdAt;
  final int updatedAt;

  String get frequencySummary {
    switch (times.length) {
      case 1:
        return 'مرة يومياً';
      case 2:
        return 'مرتين يومياً';
      case 3:
        return '3 مرات يومياً';
      case 4:
        return '4 مرات يومياً';
      default:
        return '${times.length} مرات يومياً';
    }
  }

  factory Medication.fromMap(Map<dynamic, dynamic> map) {
    final rawTimes = (map['times'] as List<dynamic>? ?? const []);
    final rawSounds = (map['timeSounds'] as Map<dynamic, dynamic>?) ?? const {};
    final parsedSounds = <String, Map<String, dynamic>>{};
    rawSounds.forEach((k, v) {
      if (k != null && v is Map) {
        parsedSounds[k.toString()] = Map<String, dynamic>.from(v);
      }
    });
    return Medication(
      id: (map['id'] as num?)?.toInt() ?? 0,
      name: (map['name'] as String?) ?? '',
      dose: (map['dose'] as String?) ?? '',
      times: rawTimes.map((e) => e.toString()).toList()..sort(),
      timeSounds: parsedSounds,
      mealTiming: MealTiming.fromCode(map['mealTiming'] as String?),
      guidance: (map['guidance'] as String?) ?? '',
      drugImageUrl: (map['drugImageUrl'] as String?) ?? '',
      daysMask: (map['daysMask'] as num?)?.toInt() ?? 127,
      startDate: map['startDate'] as String?,
      endDate: map['endDate'] as String?,
      enabled: (map['enabled'] as bool?) ?? true,
      createdAt: (map['createdAt'] as num?)?.toInt() ?? 0,
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class DoseRecord {
  const DoseRecord({
    required this.id,
    required this.doseKey,
    required this.medicationId,
    required this.medName,
    required this.medDose,
    required this.scheduledDate,
    required this.scheduledTime,
    required this.scheduledAt,
    required this.status,
    required this.phase,
    required this.snoozeCount,
    this.firstRangAt,
    this.nextAlarmAt,
    this.confirmedAt,
    this.missedAt,
    required this.updatedAt,
  });

  final int id;
  final String doseKey;
  final int medicationId;
  final String medName;
  final String medDose;
  final String scheduledDate;
  final String scheduledTime;
  final int scheduledAt;
  final String status; // upcoming | ringing | waiting_confirm | taken | missed
  final int phase;
  final int snoozeCount;
  final int? firstRangAt;
  final int? nextAlarmAt;
  final int? confirmedAt;
  final int? missedAt;
  final int updatedAt;

  bool get isUpcoming => status == 'upcoming';
  bool get isRinging => status == 'ringing';
  bool get isWaiting => status == 'waiting_confirm';
  bool get isActive => isRinging || isWaiting;
  bool get isTaken => status == 'taken';
  bool get isMissed => status == 'missed';

  String get arabicStatusLabel {
    switch (status) {
      case 'ringing':
        return 'بترن دلوقتي';
      case 'waiting_confirm':
        return 'مستنية تأكيد';
      case 'taken':
        return 'اتاخدت';
      case 'missed':
        return 'فائتة';
      default:
        return 'جاية';
    }
  }

  factory DoseRecord.fromMap(Map<dynamic, dynamic> map) {
    return DoseRecord(
      id: (map['id'] as num?)?.toInt() ?? 0,
      doseKey: (map['doseKey'] as String?) ?? '',
      medicationId: (map['medicationId'] as num?)?.toInt() ?? 0,
      medName: (map['medName'] as String?) ?? '',
      medDose: (map['medDose'] as String?) ?? '',
      scheduledDate: (map['scheduledDate'] as String?) ?? '',
      scheduledTime: (map['scheduledTime'] as String?) ?? '',
      scheduledAt: (map['scheduledAt'] as num?)?.toInt() ?? 0,
      status: (map['status'] as String?) ?? 'upcoming',
      phase: (map['phase'] as num?)?.toInt() ?? 0,
      snoozeCount: (map['snoozeCount'] as num?)?.toInt() ?? 0,
      firstRangAt: (map['firstRangAt'] as num?)?.toInt(),
      nextAlarmAt: (map['nextAlarmAt'] as num?)?.toInt(),
      confirmedAt: (map['confirmedAt'] as num?)?.toInt(),
      missedAt: (map['missedAt'] as num?)?.toInt(),
      updatedAt: (map['updatedAt'] as num?)?.toInt() ?? 0,
    );
  }
}

class DashboardStats {
  const DashboardStats({
    required this.totalToday,
    required this.takenToday,
    required this.waitingToday,
    required this.upcomingToday,
    required this.missedToday,
    required this.totalTakenAll,
    required this.totalMissedAll,
    required this.adherencePercent,
  });

  final int totalToday;
  final int takenToday;
  final int waitingToday;
  final int upcomingToday;
  final int missedToday;
  final int totalTakenAll;
  final int totalMissedAll;
  final int adherencePercent;

  factory DashboardStats.empty() => const DashboardStats(
        totalToday: 0,
        takenToday: 0,
        waitingToday: 0,
        upcomingToday: 0,
        missedToday: 0,
        totalTakenAll: 0,
        totalMissedAll: 0,
        adherencePercent: 100,
      );

  factory DashboardStats.fromMap(Map<dynamic, dynamic> map) {
    return DashboardStats(
      totalToday: (map['totalToday'] as num?)?.toInt() ?? 0,
      takenToday: (map['takenToday'] as num?)?.toInt() ?? 0,
      waitingToday: (map['waitingToday'] as num?)?.toInt() ?? 0,
      upcomingToday: (map['upcomingToday'] as num?)?.toInt() ?? 0,
      missedToday: (map['missedToday'] as num?)?.toInt() ?? 0,
      totalTakenAll: (map['totalTakenAll'] as num?)?.toInt() ?? 0,
      totalMissedAll: (map['totalMissedAll'] as num?)?.toInt() ?? 0,
      adherencePercent: (map['adherencePercent'] as num?)?.toInt() ?? 100,
    );
  }
}

class PermissionStatus {
  const PermissionStatus({
    required this.notifications,
    required this.exactAlarm,
    required this.fullScreenIntent,
    required this.batteryIgnored,
    required this.sdkInt,
  });

  final bool notifications;
  final bool exactAlarm;
  final bool fullScreenIntent;
  final bool batteryIgnored;
  final int sdkInt;

  int get missingCount {
    var c = 0;
    if (!notifications) c++;
    if (!exactAlarm) c++;
    if (!fullScreenIntent) c++;
    if (!batteryIgnored) c++;
    return c;
  }

  bool get allGranted => missingCount == 0;

  factory PermissionStatus.unknown() => const PermissionStatus(
        notifications: true,
        exactAlarm: true,
        fullScreenIntent: true,
        batteryIgnored: true,
        sdkInt: 33,
      );

  factory PermissionStatus.fromMap(Map<dynamic, dynamic> map) {
    return PermissionStatus(
      notifications: (map['notifications'] as bool?) ?? false,
      exactAlarm: (map['exactAlarm'] as bool?) ?? false,
      fullScreenIntent: (map['fullScreenIntent'] as bool?) ?? false,
      batteryIgnored: (map['batteryIgnored'] as bool?) ?? false,
      sdkInt: (map['sdkInt'] as num?)?.toInt() ?? 33,
    );
  }
}
