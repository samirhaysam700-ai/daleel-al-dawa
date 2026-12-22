import 'package:flutter/services.dart';

import '../models/medication.dart';

class JoraaBridge {
  JoraaBridge._();
  static final JoraaBridge instance = JoraaBridge._();

  static const _method = MethodChannel('com.samirhaysam.daleelaldawa/alarms');
  static const _events = EventChannel('com.samirhaysam.daleelaldawa/alarm_events');

  Stream<dynamic>? _refreshStream;

  Stream<dynamic> get refreshStream {
    _refreshStream ??= _events.receiveBroadcastStream();
    return _refreshStream!;
  }

  Future<List<Medication>> getMedications() async {
    final raw = await _method.invokeMethod<List<dynamic>>('getMedications');
    return (raw ?? const [])
        .map((e) => Medication.fromMap(e as Map<dynamic, dynamic>))
        .toList();
  }

  Future<Medication> saveMedication({
    int? id,
    required String name,
    required String dose,
    required List<String> times,
    Map<String, Map<String, dynamic>> timeSounds = const {},
    MealTiming mealTiming = MealTiming.anytime,
    String guidance = '',
    String drugImageUrl = '',
    required int daysMask,
    String? startDate,
    String? endDate,
    bool enabled = true,
  }) async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'saveMedication',
      {
        'id': id,
        'name': name,
        'dose': dose,
        'times': times,
        'timeSounds': timeSounds,
        'mealTiming': mealTiming.code,
        'guidance': guidance,
        'drugImageUrl': drugImageUrl,
        'daysMask': daysMask,
        'startDate': startDate,
        'endDate': endDate,
        'enabled': enabled,
      },
    );
    return Medication.fromMap(raw ?? const {});
  }

  Future<void> toggleMedication(int id, bool enabled) async {
    await _method.invokeMethod<dynamic>(
      'toggleMedication',
      {'id': id, 'enabled': enabled},
    );
  }

  Future<void> deleteMedication(int id) async {
    await _method.invokeMethod<dynamic>('deleteMedication', {'id': id});
  }

  Future<List<DoseRecord>> getTodayDoses() async {
    final raw = await _method.invokeMethod<List<dynamic>>('getTodayDoses');
    return (raw ?? const [])
        .map((e) => DoseRecord.fromMap(e as Map<dynamic, dynamic>))
        .toList();
  }

  Future<List<DoseRecord>> getHistoryDoses({String? filter}) async {
    final raw = await _method.invokeMethod<List<dynamic>>(
      'getHistoryDoses',
      {'filter': filter},
    );
    return (raw ?? const [])
        .map((e) => DoseRecord.fromMap(e as Map<dynamic, dynamic>))
        .toList();
  }

  Future<DashboardStats> getDashboardStats() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('getDashboardStats');
    return DashboardStats.fromMap(raw ?? const {});
  }

  Future<bool> markDoseTaken(String doseKey) async {
    final ok = await _method.invokeMethod<bool>(
      'markDoseTaken',
      {'doseKey': doseKey},
    );
    return ok ?? false;
  }

  Future<void> snoozeDose(String doseKey) async {
    await _method.invokeMethod<dynamic>('snoozeDose', {'doseKey': doseKey});
  }

  Future<PermissionStatus> getPermissionStatus() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('getPermissionStatus');
    return PermissionStatus.fromMap(raw ?? const {});
  }

  Future<bool> requestNotificationPermission() async {
    final ok = await _method.invokeMethod<bool>('requestNotificationPermission');
    return ok ?? false;
  }

  Future<void> openNotificationSettings() async {
    await _method.invokeMethod<dynamic>('openNotificationSettings');
  }

  Future<void> openExactAlarmSettings() async {
    await _method.invokeMethod<dynamic>('openExactAlarmSettings');
  }

  Future<void> openFullScreenIntentSettings() async {
    await _method.invokeMethod<dynamic>('openFullScreenIntentSettings');
  }

  Future<void> requestIgnoreBatteryOptimizations() async {
    await _method.invokeMethod<dynamic>('requestIgnoreBatteryOptimizations');
  }

  Future<void> openAppSettings() async {
    await _method.invokeMethod<dynamic>('openAppSettings');
  }

  Future<void> triggerTestAlarm({int delaySeconds = 3}) async {
    await _method.invokeMethod<dynamic>(
      'triggerTestAlarm',
      {'delaySeconds': delaySeconds},
    );
  }

  Future<Map<String, dynamic>> getSoundSettings() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('getSoundSettings');
    return Map<String, dynamic>.from(raw ?? const {});
  }

  Future<Map<String, dynamic>> setGlobalSound(Map<String, dynamic> sound) async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'setGlobalSound',
      {'sound': sound},
    );
    return Map<String, dynamic>.from(raw ?? const {});
  }

  Future<bool> isSoundFilePresent(String id) async {
    final ok = await _method.invokeMethod<bool>(
      'isSoundFilePresent',
      {'id': id},
    );
    return ok ?? false;
  }

  Future<Map<String, dynamic>?> pickSystemRingtone() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('pickSystemRingtone');
    if (raw == null) return null;
    return Map<String, dynamic>.from(raw);
  }

  Future<Map<String, dynamic>?> pickAudioFile() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('pickAudioFile');
    if (raw == null) return null;
    return Map<String, dynamic>.from(raw);
  }

  Future<Map<String, dynamic>> resetCustomSound() async {
    final raw =
        await _method.invokeMethod<Map<dynamic, dynamic>>('resetCustomSound');
    return Map<String, dynamic>.from(raw ?? const {});
  }

  Future<Map<String, dynamic>> setVibrationEnabled(bool enabled) async {
    final raw = await _method.invokeMethod<Map<dynamic, dynamic>>(
      'setVibrationEnabled',
      {'enabled': enabled},
    );
    return Map<String, dynamic>.from(raw ?? const {});
  }

  Future<void> previewAlarmSound({Map<String, dynamic>? sound}) async {
    await _method.invokeMethod<dynamic>(
      'previewAlarmSound',
      {'sound': sound},
    );
  }

  Future<void> stopPreviewSound() async {
    await _method.invokeMethod<dynamic>('stopPreviewSound');
  }
}
