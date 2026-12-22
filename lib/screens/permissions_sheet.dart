import 'package:flutter/material.dart';

import '../models/medication.dart';
import '../services/joraa_bridge.dart';
import '../theme/app_theme.dart';
import 'alarm_sound_sheet.dart';

class PermissionsSheet extends StatefulWidget {
  const PermissionsSheet({super.key, this.onChanged});

  final VoidCallback? onChanged;

  static Future<void> show(BuildContext context, {VoidCallback? onChanged}) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: PermissionsSheet(onChanged: onChanged),
      ),
    );
  }

  @override
  State<PermissionsSheet> createState() => _PermissionsSheetState();
}

class _PermissionsSheetState extends State<PermissionsSheet>
    with WidgetsBindingObserver {
  PermissionStatus _status = PermissionStatus.unknown();
  bool _loading = true;
  bool _testScheduled = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadStatus();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadStatus();
    }
  }

  Future<void> _loadStatus() async {
    try {
      final status = await JoraaBridge.instance.getPermissionStatus();
      if (!mounted) return;
      setState(() {
        _status = status;
        _loading = false;
      });
      widget.onChanged?.call();
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _requestNotifications() async {
    final granted = await JoraaBridge.instance.requestNotificationPermission();
    if (!granted && mounted) {
      await JoraaBridge.instance.openNotificationSettings();
    }
    await _loadStatus();
  }

  Future<void> _triggerTest() async {
    setState(() => _testScheduled = true);
    await JoraaBridge.instance.triggerTestAlarm(delaySeconds: 3);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('سيرن منبه التجربة بعد 3 ثوانٍ — يمكنك قفل الشاشة الآن'),
        duration: Duration(seconds: 3),
      ),
    );
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _testScheduled = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.darkBg : AppPalette.lightBg;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 12),
          Container(
            width: 44,
            height: 5,
            decoration: BoxDecoration(
              color: border,
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.shield_rounded, color: accent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'أذونات عمل المنبه',
                        style: TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        _status.allGranted
                            ? 'كل الأذونات مفعّلة بنجاح وجاهزة!'
                            : 'فعّل الأذونات التالية ليصلك المنبه في موعده دائماً',
                        style: TextStyle(fontSize: 12.5, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.all(32),
              child: CircularProgressIndicator(),
            )
          else
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  children: [
                    _PermissionCard(
                      icon: Icons.notifications_active_rounded,
                      title: 'إذن الإشعارات',
                      description:
                          'ضروري لإظهار تنبيه الجرعة في شريط الإشعارات مع أزرار "إيقاف الصوت" و"أخدته" و"لسه مأخدتوش".',
                      granted: _status.notifications,
                      buttonLabel: 'تفعيل الإشعارات',
                      onTap: _requestNotifications,
                    ),
                    const SizedBox(height: 12),
                    _PermissionCard(
                      icon: Icons.alarm_on_rounded,
                      title: 'إذن المنبه الدقيق',
                      description:
                          'يضمن أن يرن المنبه في الثانية المحددة بالضبط حتى لو كان الهاتف في وضع السكون العميق أو مغلقاً.',
                      granted: _status.exactAlarm,
                      buttonLabel: 'فتح إعدادات المنبه',
                      onTap: () => JoraaBridge.instance.openExactAlarmSettings(),
                    ),
                    const SizedBox(height: 12),
                    _PermissionCard(
                      icon: Icons.fullscreen_rounded,
                      title: 'العرض فوق شاشة القفل',
                      description:
                          'يسمح بفتح شاشة المنبه الكاملة فوق شاشة القفل مع اسم العلاج والجرعة وأزرار التأكيد فور حلول الموعد.',
                      granted: _status.fullScreenIntent,
                      buttonLabel: 'تفعيل الشاشة الكاملة',
                      onTap: () =>
                          JoraaBridge.instance.openFullScreenIntentSettings(),
                    ),
                    const SizedBox(height: 12),
                    _PermissionCard(
                      icon: Icons.battery_saver_rounded,
                      title: 'استثناء توفير البطارية',
                      description:
                          'يمنع النظام من إيقاف التطبيق أو تأخير المنبه في الخلفية وبعد إعادة تشغيل الهاتف.',
                      granted: _status.batteryIgnored,
                      buttonLabel: 'استثناء دليل الدواء',
                      onTap: () => JoraaBridge.instance
                          .requestIgnoreBatteryOptimizations(),
                    ),
                    const SizedBox(height: 18),
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: chipBg.withValues(alpha: isDark ? 0.55 : 0.72),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(
                          color: AppPalette.secondary.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Icon(Icons.volume_up_rounded,
                                  color: accent, size: 20),
                              const SizedBox(width: 8),
                              Text(
                                'اختبر صوت المنبه وشاشة القفل',
                                style: TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: textPrimary,
                                  fontSize: 14,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'اضغط بالأسفل واقفل الشاشة: سيرن منبه تجريبي بصوت عالٍ بعد 3 ثوانٍ للتأكد من جاهزية جهازك (لن يُحفظ في السجل).',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: textMuted,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          OutlinedButton.icon(
                            onPressed: _testScheduled ? null : _triggerTest,
                            icon: Icon(
                              _testScheduled
                                  ? Icons.hourglass_top_rounded
                                  : Icons.play_circle_outline_rounded,
                            ),
                            label: Text(
                              _testScheduled
                                  ? 'سيبدأ الرنين خلال لحظات...'
                                  : 'تجربة المنبه بعد 3 ثوانٍ',
                            ),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton.icon(
                            onPressed: () {
                              Navigator.of(context).pop();
                              AlarmSoundSheet.show(context);
                            },
                            icon: const Icon(Icons.music_note_rounded),
                            label: const Text('تخصيص صوت المنبه والاهتزاز'),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _PermissionCard extends StatelessWidget {
  const _PermissionCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.granted,
    required this.buttonLabel,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String description;
  final bool granted;
  final String buttonLabel;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final okBg = isDark ? AppPalette.takenBgDark : AppPalette.takenBg;
    final okFg = isDark ? AppPalette.takenFgDark : AppPalette.takenFg;
    final warnBg = isDark ? AppPalette.waitingBgDark : AppPalette.waitingBg;
    final warnFg = isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: granted
              ? AppPalette.takenAccent.withValues(alpha: 0.45)
              : AppPalette.waitingAccent.withValues(alpha: 0.55),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: granted ? okBg : warnBg,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: granted ? okFg : warnFg),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  title,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: textPrimary,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: granted ? okBg : warnBg,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      granted
                          ? Icons.check_circle_rounded
                          : Icons.priority_high_rounded,
                      size: 14,
                      color: granted ? okFg : warnFg,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      granted ? 'مفعّل' : 'مطلوب',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: granted ? okFg : warnFg,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            description,
            style: TextStyle(fontSize: 13, color: textMuted, height: 1.45),
          ),
          if (!granted) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onTap,
                style: FilledButton.styleFrom(
                  padding: const EdgeInsets.symmetric(vertical: 11),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(buttonLabel, style: const TextStyle(fontSize: 14)),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
