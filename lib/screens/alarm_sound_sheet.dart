import 'package:flutter/material.dart';

import '../services/joraa_bridge.dart';
import '../theme/app_theme.dart';

class AlarmSoundSheet extends StatefulWidget {
  const AlarmSoundSheet({
    super.key,
    this.isPerDose = false,
    this.doseTimeLabel,
    this.initialChoice,
  });

  final bool isPerDose;
  final String? doseTimeLabel;
  final Map<String, dynamic>? initialChoice;

  static Future<void> show(BuildContext context) {
    return showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const Directionality(
        textDirection: TextDirection.rtl,
        child: AlarmSoundSheet(isPerDose: false),
      ),
    );
  }

  static Future<Map<String, dynamic>?> pickForTime(
    BuildContext context, {
    required String timeLabel,
    Map<String, dynamic>? currentChoice,
  }) {
    return showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlarmSoundSheet(
          isPerDose: true,
          doseTimeLabel: timeLabel,
          initialChoice: currentChoice,
        ),
      ),
    );
  }

  @override
  State<AlarmSoundSheet> createState() => _AlarmSoundSheetState();
}

class _AlarmSoundSheetState extends State<AlarmSoundSheet> {
  static const _defaultGlobalChoice = <String, dynamic>{
    'type': 'default',
    'id': 'default',
    'label': 'النغمة الافتراضية للمنبه',
  };

  static const _useGlobalChoice = <String, dynamic>{
    'type': 'global',
    'id': 'global',
    'label': 'استخدم الصوت العام',
  };

  bool _loading = true;
  String? _previewKey;
  bool _testScheduled = false;
  bool _vibrationEnabled = true;
  bool _fileMissing = false;

  Map<String, dynamic> _selected = _defaultGlobalChoice;
  List<Map<String, dynamic>> _builtinTones = const [
    {'type': 'builtin', 'id': 'bell', 'label': 'جرس صباحي'},
    {'type': 'builtin', 'id': 'gentle', 'label': 'تنبيه هادئ'},
    {'type': 'builtin', 'id': 'classic', 'label': 'منبه واضح'},
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    JoraaBridge.instance.stopPreviewSound();
    super.dispose();
  }

  Future<void> _load() async {
    final map = await JoraaBridge.instance.getSoundSettings();
    final builtinsRaw = (map['builtinTones'] as List<dynamic>?) ?? const [];
    final builtins = builtinsRaw
        .map((e) => Map<String, dynamic>.from(e as Map<dynamic, dynamic>))
        .toList();

    Map<String, dynamic> chosen;
    if (widget.isPerDose) {
      chosen = widget.initialChoice != null
          ? Map<String, dynamic>.from(widget.initialChoice!)
          : Map<String, dynamic>.from(_useGlobalChoice);
    } else {
      chosen = map['globalSound'] is Map
          ? Map<String, dynamic>.from(map['globalSound'] as Map)
          : Map<String, dynamic>.from(_defaultGlobalChoice);
    }

    var missing = false;
    if (chosen['type'] == 'file') {
      final id = (chosen['id'] as String?) ?? '';
      missing = !(await JoraaBridge.instance.isSoundFilePresent(id));
    }

    if (!mounted) return;
    setState(() {
      if (builtins.isNotEmpty) _builtinTones = builtins;
      _selected = chosen;
      _vibrationEnabled = (map['vibrationEnabled'] as bool?) ?? true;
      _fileMissing = missing;
      _loading = false;
    });
  }

  String _choiceKey(Map<String, dynamic> c) => '${c['type']}_${c['id']}';

  Future<void> _selectChoice(Map<String, dynamic> choice) async {
    await JoraaBridge.instance.stopPreviewSound();
    if (widget.isPerDose) {
      if (!mounted) return;
      Navigator.of(context).pop(choice);
      return;
    }

    await JoraaBridge.instance.setGlobalSound(choice);
    if (!mounted) return;
    setState(() {
      _previewKey = null;
      _selected = Map<String, dynamic>.from(choice);
      _fileMissing = false;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('تم تعيين الصوت العام: ${choice['label']}')),
    );
  }

  Future<void> _togglePreview(Map<String, dynamic> choice) async {
    final key = _choiceKey(choice);
    if (_previewKey == key) {
      await JoraaBridge.instance.stopPreviewSound();
      if (!mounted) return;
      setState(() => _previewKey = null);
    } else {
      await JoraaBridge.instance.previewAlarmSound(sound: choice);
      if (!mounted) return;
      setState(() => _previewKey = key);
    }
  }

  Future<void> _pickRingtone() async {
    await JoraaBridge.instance.stopPreviewSound();
    if (mounted) setState(() => _previewKey = null);
    final picked = await JoraaBridge.instance.pickSystemRingtone();
    if (picked != null && mounted) {
      await _selectChoice(picked);
    }
  }

  Future<void> _pickFile() async {
    await JoraaBridge.instance.stopPreviewSound();
    if (mounted) setState(() => _previewKey = null);
    try {
      final picked = await JoraaBridge.instance.pickAudioFile();
      if (picked != null && mounted) {
        await _selectChoice(picked);
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تعذر نسخ الملف الصوتي: $e')),
      );
    }
  }

  Future<void> _toggleVibration(bool enabled) async {
    await JoraaBridge.instance.setVibrationEnabled(enabled);
    if (!mounted) return;
    setState(() => _vibrationEnabled = enabled);
  }

  Future<void> _testAlarm() async {
    await JoraaBridge.instance.stopPreviewSound();
    setState(() {
      _previewKey = null;
      _testScheduled = true;
    });
    await JoraaBridge.instance.triggerTestAlarm(delaySeconds: 3);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('سيرن منبه التجربة بعد 3 ثوانٍ بالصوت العام المختار'),
      ),
    );
    Future.delayed(const Duration(seconds: 4), () {
      if (mounted) setState(() => _testScheduled = false);
    });
  }

  bool _isSame(Map<String, dynamic> a, Map<String, dynamic> b) =>
      a['type'] == b['type'] && a['id'] == b['id'];

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.darkBg : AppPalette.lightBg;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;

    return Container(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.90,
      ),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: Container(
                width: 44,
                height: 5,
                decoration: BoxDecoration(
                  color: border,
                  borderRadius: BorderRadius.circular(10),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: chipBg,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(Icons.music_note_rounded, color: accent, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        widget.isPerDose
                            ? 'صوت جرعة ${widget.doseTimeLabel ?? ""}'
                            : 'صوت المنبه العام',
                        style: TextStyle(
                          fontSize: 18.5,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                      Text(
                        widget.isPerDose
                            ? 'صوت خاص بهذا الميعاد (يتقدم على الصوت العام)'
                            : 'يطبق على كل الجرعات إلا التي لها صوت خاص',
                        style: TextStyle(fontSize: 12.5, color: textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(28),
                child: Center(child: CircularProgressIndicator()),
              )
            else ...[
              if (_fileMissing) ...[
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: isDark ? AppPalette.waitingBgDark : AppPalette.waitingBg,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppPalette.waitingAccent.withValues(alpha: 0.6),
                    ),
                  ),
                  child: Text(
                    'الملف الصوتي «${_selected['label']}» غير موجود. يعمل المنبه مؤقتاً بالصوت العام.',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 12),
              ],
              if (widget.isPerDose) ...[
                _SoundOptionRow(
                  icon: Icons.public_rounded,
                  title: 'استخدم الصوت العام',
                  subtitle: 'الاختيار الافتراضي لهذا الميعاد',
                  selected: _selected['type'] == 'global',
                  previewing: _previewKey == _choiceKey(_useGlobalChoice),
                  onSelect: () => _selectChoice(_useGlobalChoice),
                  onPreview: () => _togglePreview(_useGlobalChoice),
                ),
                const SizedBox(height: 8),
              ],
              _SoundOptionRow(
                icon: Icons.alarm_rounded,
                title: 'النغمة الافتراضية للمنبه',
                subtitle: 'صوت المنبه الأساسي في الهاتف',
                selected: _isSame(_selected, _defaultGlobalChoice),
                previewing: _previewKey == _choiceKey(_defaultGlobalChoice),
                onSelect: () => _selectChoice(_defaultGlobalChoice),
                onPreview: () => _togglePreview(_defaultGlobalChoice),
              ),
              const SizedBox(height: 12),
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: 4),
                child: Text(
                  'نغمات مدمجة داخل التطبيق',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                    color: textMuted,
                  ),
                ),
              ),
              for (final tone in _builtinTones) ...[
                _SoundOptionRow(
                  icon: Icons.graphic_eq_rounded,
                  title: (tone['label'] as String?) ?? '',
                  subtitle: 'نغمة مدمجة أوفلاين',
                  selected: _isSame(_selected, tone),
                  previewing: _previewKey == _choiceKey(tone),
                  onSelect: () => _selectChoice(tone),
                  onPreview: () => _togglePreview(tone),
                ),
                const SizedBox(height: 8),
              ],
              if (_selected['type'] == 'ringtone' || _selected['type'] == 'file') ...[
                const SizedBox(height: 4),
                _SoundOptionRow(
                  icon: _selected['type'] == 'file'
                      ? Icons.audio_file_rounded
                      : Icons.phone_android_rounded,
                  title: (_selected['label'] as String?) ?? 'صوت مخصص',
                  subtitle: _selected['type'] == 'file'
                      ? 'ملف محفوظ محلياً داخل التطبيق'
                      : 'نغمة من الموبايل',
                  selected: true,
                  previewing: _previewKey == _choiceKey(_selected),
                  onSelect: () {},
                  onPreview: () => _togglePreview(_selected),
                ),
                const SizedBox(height: 10),
              ],
              const SizedBox(height: 6),
              FilledButton.icon(
                onPressed: _pickRingtone,
                icon: const Icon(Icons.phone_android_rounded),
                label: const Text('اختيار من نغمات الموبايل'),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: _pickFile,
                icon: const Icon(Icons.audio_file_outlined),
                label: const Text('اختيار ملف صوتي من الجهاز (MP3 / WAV)'),
              ),
              if (!widget.isPerDose) ...[
                const SizedBox(height: 14),
                Container(
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: SwitchListTile(
                    title: Text(
                      'الاهتزاز مع المنبه',
                      style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                    ),
                    subtitle: Text(
                      'يعمل بجانب الصوت على قناة المنبه',
                      style: TextStyle(color: textMuted),
                    ),
                    value: _vibrationEnabled,
                    activeColor: accent,
                    onChanged: _toggleVibration,
                  ),
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: _testScheduled ? null : _testAlarm,
                  icon: Icon(
                    _testScheduled
                        ? Icons.hourglass_top_rounded
                        : Icons.volume_up_rounded,
                  ),
                  label: Text(
                    _testScheduled
                        ? 'سيبدأ الرنين خلال لحظات...'
                        : 'تجربة المنبه بعد 3 ثوانٍ',
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _SoundOptionRow extends StatelessWidget {
  const _SoundOptionRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.previewing,
    required this.onSelect,
    required this.onPreview,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final bool previewing;
  final VoidCallback onSelect;
  final VoidCallback onPreview;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;

    return Material(
      color: selected ? chipBg.withValues(alpha: isDark ? 0.65 : 0.72) : surface,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: selected ? accent : border,
              width: selected ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              Icon(
                selected ? Icons.check_circle_rounded : icon,
                color: selected ? accent : textMuted,
                size: 22,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        color: textPrimary,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: TextStyle(fontSize: 11.5, color: textMuted),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: previewing ? 'إيقاف' : 'تجربة',
                onPressed: onPreview,
                style: IconButton.styleFrom(
                  backgroundColor: previewing
                      ? (isDark ? AppPalette.missedBgDark : AppPalette.missedBg)
                      : (isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurfaceAlt),
                  foregroundColor: previewing
                      ? (isDark ? AppPalette.missedFgDark : AppPalette.missedFg)
                      : accent,
                ),
                icon: Icon(
                  previewing ? Icons.stop_rounded : Icons.play_arrow_rounded,
                  size: 20,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
