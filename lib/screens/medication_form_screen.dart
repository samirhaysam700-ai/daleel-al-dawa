import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/drug.dart';
import '../models/medication.dart';
import '../services/drug_api_service.dart';
import '../services/joraa_bridge.dart';
import '../services/local_storage_service.dart';
import '../services/smart_dosage_engine.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_format.dart';
import 'alarm_sound_sheet.dart';

class MedicationFormScreen extends StatefulWidget {
  const MedicationFormScreen({
    super.key,
    required this.storage,
    this.existing,
    this.initialDrug,
  });

  final LocalStorageService storage;
  final Medication? existing;
  final Drug? initialDrug;

  @override
  State<MedicationFormScreen> createState() => _MedicationFormScreenState();
}

class _MedicationFormScreenState extends State<MedicationFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _doseAmountCtrl;
  late final TextEditingController _guidanceCtrl;

  Drug? _selectedDrug;
  SmartDosageRecommendation? _recommendation;
  String _drugImageUrl = '';

  late MealTiming _mealTiming;
  late List<String> _times;
  late Map<String, Map<String, dynamic>> _timeSounds;
  final Set<String> _missingSoundTimes = {};
  late int _daysMask;
  DateTime? _startDate;
  DateTime? _endDate;
  bool _enabled = true;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final med = widget.existing;
    _nameCtrl = TextEditingController(text: med?.name ?? '');
    _doseAmountCtrl = TextEditingController(
      text: med != null ? _stripMealSuffix(med.dose, med.mealTiming) : 'قرص واحد',
    );
    _guidanceCtrl = TextEditingController(text: med?.guidance ?? '');
    _drugImageUrl = med?.drugImageUrl ?? '';
    _mealTiming = med?.mealTiming ?? MealTiming.afterFood;
    _times = med != null ? List<String>.from(med.times) : ['09:00', '21:00'];
    _timeSounds = {};
    if (med != null) {
      med.timeSounds.forEach((k, v) {
        _timeSounds[k] = Map<String, dynamic>.from(v);
      });
    }
    _daysMask = med?.daysMask ?? 127;
    _startDate = ArabicFormat.parseIsoDate(med?.startDate);
    _endDate = ArabicFormat.parseIsoDate(med?.endDate);
    _enabled = med?.enabled ?? true;

    if (widget.initialDrug != null && med == null) {
      _applySmartDrug(widget.initialDrug!, announce: false);
    }
    _checkMissingSoundFiles();
  }

  String _stripMealSuffix(String rawDose, MealTiming timing) {
    final suffix = ' • ${timing.label}';
    if (rawDose.endsWith(suffix)) {
      return rawDose.substring(0, rawDose.length - suffix.length).trim();
    }
    return rawDose;
  }

  void _applySmartDrug(Drug drug, {bool announce = true}) {
    final rec = SmartDosageEngine.analyze(drug);
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);

    setState(() {
      _selectedDrug = drug;
      _recommendation = rec;
      _drugImageUrl = drug.imageUrl;
      _nameCtrl.text = drug.displayName;
      _doseAmountCtrl.text = rec.doseAmount;
      _mealTiming = rec.mealTiming;
      _times = List<String>.from(rec.suggestedTimes);
      _timeSounds.clear();
      _guidanceCtrl.text = rec.mealDetail;
      _daysMask = 127;
      if (rec.suggestedCourseDays != null) {
        _startDate = today;
        _endDate = today.add(Duration(days: rec.suggestedCourseDays! - 1));
      } else {
        _startDate = null;
        _endDate = null;
      }
    });

    if (announce && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'تم ضبط الجرعة تلقائياً: ${rec.frequencyLabel} • ${rec.mealTiming.label}',
          ),
        ),
      );
    }
  }

  Future<void> _openDrugPicker() async {
    final picked = await showModalBottomSheet<Drug>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: _DrugPickerSheet(storage: widget.storage),
      ),
    );
    if (picked != null && mounted) {
      _applySmartDrug(picked);
    }
  }

  Future<void> _checkMissingSoundFiles() async {
    final missing = <String>{};
    for (final entry in _timeSounds.entries) {
      if (entry.value['type'] == 'file') {
        final id = (entry.value['id'] as String?) ?? '';
        final present = await JoraaBridge.instance.isSoundFilePresent(id);
        if (!present) missing.add(entry.key);
      }
    }
    if (!mounted) return;
    setState(() {
      _missingSoundTimes
        ..clear()
        ..addAll(missing);
    });
  }

  void _applyFrequencyPreset(int freq) {
    final suggested = SmartDosageEngine.defaultTimesForFrequency(freq, _mealTiming);
    setState(() {
      _times = suggested;
      _timeSounds.removeWhere((k, _) => !_times.contains(k));
    });
  }

  void _selectMealTiming(MealTiming timing) {
    setState(() {
      _mealTiming = timing;
      // If user hasn't customized times away from standard presets, smoothly align 1x timing
      if (_times.length == 1) {
        _times = SmartDosageEngine.defaultTimesForFrequency(1, timing);
      }
    });
  }

  void _applyCourseDays(int? days) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    setState(() {
      if (days == null) {
        _startDate = null;
        _endDate = null;
      } else {
        _startDate = today;
        _endDate = today.add(Duration(days: days - 1));
      }
    });
  }

  Future<void> _pickNewTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 9, minute: 0),
      helpText: 'اختر ميعاد الجرعة',
      cancelText: 'إلغاء',
      confirmText: 'إضافة',
    );
    if (picked == null) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    if (!_times.contains(formatted)) {
      setState(() {
        _times.add(formatted);
        _times.sort();
      });
    } else if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('هذا الميعاد مضاف بالفعل')),
      );
    }
  }

  Future<void> _editExistingTime(int index) async {
    final parts = _times[index].split(':');
    final initial = TimeOfDay(
      hour: int.tryParse(parts[0]) ?? 9,
      minute: int.tryParse(parts[1]) ?? 0,
    );
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'تعديل ميعاد الجرعة',
      cancelText: 'إلغاء',
      confirmText: 'حفظ',
    );
    if (picked == null) return;
    final formatted =
        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
    final oldTime = _times[index];
    if (formatted == oldTime) return;
    if (_times.contains(formatted)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('هذا الميعاد موجود بالفعل')),
        );
      }
      return;
    }
    setState(() {
      final oldSound = _timeSounds.remove(oldTime);
      _times[index] = formatted;
      _times.sort();
      if (oldSound != null) {
        _timeSounds[formatted] = oldSound;
      }
    });
  }

  Future<void> _pickSoundForTime(String time) async {
    final picked = await AlarmSoundSheet.pickForTime(
      context,
      timeLabel: ArabicFormat.time12h(time),
      currentChoice: _timeSounds[time],
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (picked['type'] == 'global') {
        _timeSounds.remove(time);
        _missingSoundTimes.remove(time);
      } else {
        _timeSounds[time] = picked;
        _missingSoundTimes.remove(time);
      }
    });
  }

  Future<void> _pickDate({required bool isStart}) async {
    final now = DateTime.now();
    final initial = isStart
        ? (_startDate ?? now)
        : (_endDate ?? _startDate ?? now.add(const Duration(days: 7)));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 5),
      helpText: isStart ? 'تاريخ البداية (اختياري)' : 'تاريخ النهاية (اختياري)',
      cancelText: 'إلغاء',
      confirmText: 'اختيار',
    );
    if (picked == null) return;
    setState(() {
      if (isStart) {
        _startDate = picked;
        if (_endDate != null && _endDate!.isBefore(picked)) {
          _endDate = null;
        }
      } else {
        _endDate = picked;
      }
    });
  }

  void _toggleDay(int bit) {
    setState(() => _daysMask ^= (1 << bit));
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_times.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('أضف ميعاداً واحداً على الأقل')),
      );
      return;
    }
    if (_daysMask == 0) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('اختر يوماً واحداً على الأقل')),
      );
      return;
    }
    if (_startDate != null &&
        _endDate != null &&
        _endDate!.isBefore(_startDate!)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تاريخ النهاية يجب أن يكون بعد البداية')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final fullDose = SmartDosageEngine.composeDoseLine(
        _doseAmountCtrl.text.trim(),
        _mealTiming,
      );
      await JoraaBridge.instance.saveMedication(
        id: widget.existing?.id,
        name: _nameCtrl.text.trim(),
        dose: fullDose,
        times: _times,
        timeSounds: _timeSounds,
        mealTiming: _mealTiming,
        guidance: _guidanceCtrl.text.trim(),
        drugImageUrl: _drugImageUrl,
        daysMask: _daysMask,
        startDate: _startDate != null ? ArabicFormat.isoDate(_startDate!) : null,
        endDate: _endDate != null ? ArabicFormat.isoDate(_endDate!) : null,
        enabled: _enabled,
      );
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() => _saving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('حدث خطأ أثناء الحفظ: $e')),
      );
    }
  }

  Future<void> _confirmDelete() async {
    final med = widget.existing;
    if (med == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('حذف العلاج؟'),
          content: Text(
            'سيتم حذف "${med.name}" وإيقاف كل منبهاته القادمة. سجل الجرعات السابقة سيبقى محفوظاً.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(context).pop(true),
              style: FilledButton.styleFrom(
                backgroundColor: AppPalette.missedAccent,
              ),
              child: const Text('حذف'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    await JoraaBridge.instance.deleteMedication(med.id);
    if (!mounted) return;
    Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _doseAmountCtrl.dispose();
    _guidanceCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final surfaceAlt = isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurfaceAlt;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;
    final allDays = _daysMask == 127;

    final previewDoseLine = SmartDosageEngine.composeDoseLine(
      _doseAmountCtrl.text.trim(),
      _mealTiming,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        appBar: AppBar(
          title: Text(_isEditing ? 'تعديل الجرعة' : 'إضافة علاج للجرعات'),
          actions: [
            if (_isEditing)
              IconButton(
                tooltip: 'حذف العلاج',
                onPressed: _confirmDelete,
                icon: const Icon(
                  Icons.delete_outline_rounded,
                  color: AppPalette.missedAccent,
                ),
              ),
          ],
        ),
        body: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 6, 16, 36),
            children: [
              // 1. Smart Drug Picker CTA Card (Choose from Egyptian Drugs DB -> Auto-Fill!)
              Material(
                color: chipBg,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  onTap: _openDrugPicker,
                  borderRadius: BorderRadius.circular(20),
                  child: Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(
                        color: accent.withValues(alpha: 0.45),
                        width: 1.3,
                      ),
                    ),
                    child: Row(
                      children: [
                        if (_drugImageUrl.isNotEmpty)
                          Container(
                            width: 54,
                            height: 54,
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: CachedNetworkImage(
                              imageUrl: _drugImageUrl,
                              fit: BoxFit.contain,
                              errorWidget: (_, __, ___) => Icon(
                                Icons.medication_rounded,
                                color: accent,
                                size: 28,
                              ),
                            ),
                          )
                        else
                          Container(
                            width: 52,
                            height: 52,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.18),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              color: accent,
                              size: 27,
                            ),
                          ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _selectedDrug != null
                                    ? 'تغيير العلاج المختار من الدليل'
                                    : 'اختر علاجك من دليل الدواء (تحديد ذكي)',
                                style: TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 3),
                              Text(
                                _selectedDrug != null
                                    ? '${_selectedDrug!.displayName} • اضغط لتغييره'
                                    : 'يحدد تلقائياً كم مرة يومياً وهل قبل أم بعد الأكل ومواعيد المنبه',
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: textMuted,
                                  height: 1.35,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.search_rounded, color: accent, size: 24),
                      ],
                    ),
                  ),
                ),
              ),

              // Smart Clinical Dosage Suggestion Banner (appears automatically when a drug is selected!)
              if (_recommendation != null) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: AppPalette.takenAccent.withValues(alpha: 0.55),
                      width: 1.3,
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.verified_rounded,
                            color: isDark
                                ? AppPalette.takenFgDark
                                : AppPalette.takenFg,
                            size: 19,
                          ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              _recommendation!.matchedPharmacologically
                                  ? 'التخصيص الذكي لهذا العلاج (بناءً على المادة الفعالة)'
                                  : 'التخصيص الذكي المقترح لهذا العلاج',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: isDark
                                    ? AppPalette.takenFgDark
                                    : AppPalette.takenFg,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          _infoPill(
                            Icons.repeat_rounded,
                            _recommendation!.frequencyLabel,
                            chipBg,
                            textPrimary,
                          ),
                          _infoPill(
                            _recommendation!.mealTiming.icon,
                            _recommendation!.mealTiming.label,
                            isDark ? AppPalette.waitingBgDark : AppPalette.waitingBg,
                            isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg,
                          ),
                          if (_recommendation!.suggestedCourseDays != null)
                            _infoPill(
                              Icons.calendar_today_rounded,
                              'كورس ${_recommendation!.suggestedCourseDays} أيام',
                              isDark ? AppPalette.upcomingBgDark : AppPalette.upcomingBg,
                              isDark ? AppPalette.upcomingFgDark : AppPalette.upcomingFg,
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Text(
                        _recommendation!.explanation,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: textMuted,
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'يمكنك تعديل أي تفصيلة أدناه يدوياً حسب وصفة طبيبك.',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 16),

              // 2. Medication Name & Dose Amount (100% Editable)
              _sectionTitle('بيانات العلاج والجرعة', Icons.medication_rounded, accent),
              const SizedBox(height: 10),
              TextFormField(
                controller: _nameCtrl,
                textInputAction: TextInputAction.next,
                decoration: const InputDecoration(
                  labelText: 'اسم العلاج',
                  hintText: 'مثال: أوجمنتين 1 جم أو كونكور 5 مجم',
                  prefixIcon: Icon(Icons.medication_outlined),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'أدخل اسم العلاج' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _doseAmountCtrl,
                textInputAction: TextInputAction.next,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'مقدار الجرعة في المرة الواحدة',
                  hintText: 'مثال: قرص واحد، كبسولة، 5 مل',
                  prefixIcon: Icon(Icons.vaccines_outlined),
                ),
                validator: (v) =>
                    (v == null || v.trim().isEmpty) ? 'أدخل مقدار الجرعة' : null,
              ),
              const SizedBox(height: 16),

              // 3. Relation to Meals (Before / After / With / Empty Stomach / Bedtime)
              _sectionTitle('توقيت الجرعة بالنسبة للأكل', Icons.restaurant_rounded, accent),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: MealTiming.values.map((t) {
                  final selected = _mealTiming == t;
                  return ChoiceChip(
                    selected: selected,
                    showCheckmark: false,
                    avatar: Icon(
                      t.icon,
                      size: 16,
                      color: selected ? Colors.white : textMuted,
                    ),
                    label: Text(t.label),
                    labelStyle: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: selected ? Colors.white : textPrimary,
                    ),
                    selectedColor: AppPalette.primary,
                    backgroundColor: surface,
                    side: BorderSide(color: selected ? AppPalette.primary : border),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    onSelected: (_) => _selectMealTiming(t),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              TextFormField(
                controller: _guidanceCtrl,
                maxLines: 2,
                minLines: 1,
                decoration: const InputDecoration(
                  labelText: 'ملاحظة إرشادية (اختياري)',
                  hintText: 'مثال: قبل الإفطار بنصف ساعة مع كوب ماء كبير',
                  prefixIcon: Icon(Icons.notes_rounded),
                ),
              ),
              const SizedBox(height: 16),

              // 4. Daily Frequency Quick Presets + Exact Alarm Times
              _sectionTitle('كم مرة في اليوم ومواعيد المنبه', Icons.alarm_rounded, accent),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final entry in const [
                      (1, 'مرة يومياً'),
                      (2, 'مرتين (12 س)'),
                      (3, '3 مرات (8 س)'),
                      (4, '4 مرات (6 س)'),
                    ]) ...[
                      ChoiceChip(
                        selected: _times.length == entry.$1,
                        label: Text(entry.$2),
                        labelStyle: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: _times.length == entry.$1
                              ? Colors.white
                              : textPrimary,
                        ),
                        selectedColor: AppPalette.primary,
                        backgroundColor: surface,
                        side: BorderSide(
                          color: _times.length == entry.$1
                              ? AppPalette.primary
                              : border,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        onSelected: (_) => _applyFrequencyPreset(entry.$1),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Scheduled Time Cards (tap time to edit, tap music icon for custom tone, tap X to remove)
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Text(
                          'المواعيد المضبوطة (${_times.length})',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                            color: textPrimary,
                          ),
                        ),
                        const Spacer(),
                        TextButton.icon(
                          onPressed: _pickNewTime,
                          icon: const Icon(Icons.add_alarm_rounded, size: 19),
                          label: const Text('إضافة ميعاد'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    for (var i = 0; i < _times.length; i++) ...[
                      Builder(
                        builder: (_) {
                          final time = _times[i];
                          final customSound = _timeSounds[time];
                          final soundMissing = _missingSoundTimes.contains(time);
                          return Container(
                            margin: const EdgeInsets.only(bottom: 8),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: surfaceAlt,
                              borderRadius: BorderRadius.circular(14),
                              border: Border.all(color: border),
                            ),
                            child: Row(
                              children: [
                                InkWell(
                                  onTap: () => _editExistingTime(i),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(Icons.access_time_filled_rounded,
                                          color: accent, size: 20),
                                      const SizedBox(width: 8),
                                      Text(
                                        ArabicFormat.time12h(time),
                                        style: TextStyle(
                                          fontSize: 16,
                                          fontWeight: FontWeight.w800,
                                          color: textPrimary,
                                        ),
                                      ),
                                      const SizedBox(width: 4),
                                      Icon(Icons.edit_outlined,
                                          size: 15, color: textMuted),
                                    ],
                                  ),
                                ),
                                const Spacer(),
                                InkWell(
                                  onTap: () => _pickSoundForTime(time),
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 5,
                                    ),
                                    decoration: BoxDecoration(
                                      color: customSound != null ? chipBg : surface,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: soundMissing
                                            ? AppPalette.waitingAccent
                                            : (customSound != null ? accent : border),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.music_note_rounded,
                                          size: 15,
                                          color: customSound != null
                                              ? accent
                                              : textMuted,
                                        ),
                                        const SizedBox(width: 4),
                                        ConstrainedBox(
                                          constraints:
                                              const BoxConstraints(maxWidth: 85),
                                          child: Text(
                                            customSound != null
                                                ? ((customSound['label'] as String?) ??
                                                    'صوت خاص')
                                                : 'صوت عام',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontWeight: FontWeight.w700,
                                              color: customSound != null
                                                  ? accent
                                                  : textMuted,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                                if (_times.length > 1) ...[
                                  const SizedBox(width: 4),
                                  IconButton(
                                    visualDensity: VisualDensity.compact,
                                    icon: const Icon(Icons.close_rounded,
                                        size: 19, color: AppPalette.missedAccent),
                                    onPressed: () {
                                      setState(() {
                                        final removed = _times.removeAt(i);
                                        _timeSounds.remove(removed);
                                      });
                                    },
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ],
                    // Live preview of what appears on the lock-screen alarm
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 9,
                      ),
                      decoration: BoxDecoration(
                        color: chipBg.withValues(alpha: isDark ? 0.5 : 0.7),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.notifications_active_rounded,
                              size: 17, color: accent),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'سيظهر في المنبه: $previewDoseLine — ويعود كل 5 دقائق حتى تأكيد أخذه ✓',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 5. Days of Week
              _sectionTitle('أيام التكرار', Icons.date_range_rounded, accent),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          ArabicFormat.daysSummary(_daysMask),
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: textPrimary,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: () =>
                              setState(() => _daysMask = allDays ? 0 : 127),
                          child: Text(allDays ? 'إلغاء الكل' : 'تحديد كل الأيام'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: ArabicFormat.weekdays.map((w) {
                        final selected = (_daysMask & (1 << w.bit)) != 0;
                        return FilterChip(
                          selected: selected,
                          showCheckmark: false,
                          label: Text(w.shortName),
                          labelStyle: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: selected ? Colors.white : textPrimary,
                          ),
                          selectedColor: AppPalette.primary,
                          backgroundColor: surfaceAlt,
                          side: BorderSide(
                              color: selected ? AppPalette.primary : border),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                          onSelected: (_) => _toggleDay(w.bit),
                        );
                      }).toList(),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // 6. Optional Course Duration
              _sectionTitle('مدة العلاج (اختياري)', Icons.event_available_rounded, accent),
              const SizedBox(height: 8),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final opt in const [
                      (null, 'مستمر يومياً'),
                      (3, '3 أيام'),
                      (5, '5 أيام'),
                      (7, '7 أيام'),
                      (14, '14 يوماً'),
                    ]) ...[
                      ActionChip(
                        label: Text(opt.$2),
                        backgroundColor: surface,
                        side: BorderSide(color: border),
                        onPressed: () => _applyCourseDays(opt.$1),
                      ),
                      const SizedBox(width: 8),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: true),
                      icon: const Icon(Icons.play_arrow_rounded, size: 18),
                      label: Text(
                        _startDate == null
                            ? 'من: الآن'
                            : ArabicFormat.shortDate(ArabicFormat.isoDate(_startDate!)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: () => _pickDate(isStart: false),
                      icon: const Icon(Icons.stop_rounded, size: 18),
                      label: Text(
                        _endDate == null
                            ? 'إلى: مفتوح'
                            : ArabicFormat.shortDate(ArabicFormat.isoDate(_endDate!)),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),

              // Enable / Disable toggle
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: SwitchListTile(
                  value: _enabled,
                  activeColor: accent,
                  onChanged: (v) => setState(() => _enabled = v),
                  title: Text(
                    'تفعيل المنبه لهذا العلاج',
                    style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                  ),
                  subtitle: Text(
                    'يرن فوق شاشة القفل ويعود كل 5 دقائق حتى تؤكد أخذ الجرعة',
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                ),
              ),
              const SizedBox(height: 22),

              SizedBox(
                height: 54,
                child: FilledButton.icon(
                  onPressed: _saving ? null : _save,
                  icon: _saving
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(
                            strokeWidth: 2.2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.alarm_on_rounded),
                  label: Text(
                    _isEditing ? 'حفظ تعديلات الجرعة' : 'حفظ وضبط المنبه الآن',
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sectionTitle(String title, IconData icon, Color accent) {
    return Row(
      children: [
        Icon(icon, size: 19, color: accent),
        const SizedBox(width: 7),
        Text(
          title,
          style: TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: accent,
          ),
        ),
      ],
    );
  }

  Widget _infoPill(IconData icon, String label, Color bg, Color fg) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: fg),
          const SizedBox(width: 5),
          Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w800, color: fg),
          ),
        ],
      ),
    );
  }
}

/// Interactive Bottom Sheet for picking any Egyptian drug from Daleel Al-Dawa DB,
/// Favorites, or Recent Searches so SmartDosageEngine can auto-schedule it!
class _DrugPickerSheet extends StatefulWidget {
  const _DrugPickerSheet({required this.storage});

  final LocalStorageService storage;

  @override
  State<_DrugPickerSheet> createState() => _DrugPickerSheetState();
}

class _DrugPickerSheetState extends State<_DrugPickerSheet> {
  final DrugApiService _api = DrugApiService();
  final TextEditingController _ctrl = TextEditingController();
  Timer? _debounce;

  List<Drug> _results = [];
  bool _loading = false;
  String? _error;
  int _reqId = 0;

  @override
  void dispose() {
    _debounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final q = value.replaceAll('%', '').trim();
    if (q.length < 2) {
      _reqId++;
      setState(() {
        _results = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () => _search(q));
  }

  Future<void> _search(String q) async {
    final id = ++_reqId;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final resp = await _api.searchDrugs(q, page: 1, limit: 25);
      if (!mounted || id != _reqId) return;
      setState(() {
        _results = resp.results;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || id != _reqId) return;
      setState(() {
        _error = 'تعذّر الاتصال بقاعدة الأدوية، تأكد من الإنترنت';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.darkBg : AppPalette.lightBg;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;

    final queryEmpty = _ctrl.text.trim().length < 2;
    final quickDrugs = <Drug>[];
    final seenIds = <int>{};
    for (final d in widget.storage.favorites) {
      if (seenIds.add(d.id)) quickDrugs.add(d);
    }
    for (final h in widget.storage.history) {
      if (h.drug != null && seenIds.add(h.drug!.id)) {
        quickDrugs.add(h.drug!);
      }
    }

    final displayList = queryEmpty ? quickDrugs : _results;

    return Container(
      height: MediaQuery.of(context).size.height * 0.86,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
      ),
      child: Column(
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
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'اختر العلاج لتخصيص جرعته تلقائياً',
                  style: TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _ctrl,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  onSubmitted: (v) {
                    if (v.trim().isNotEmpty) _search(v.trim());
                  },
                  decoration: InputDecoration(
                    hintText: 'ابحث باسم الدواء أو المادة الفعالة (عربي / إنجليزي)...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _ctrl.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.close_rounded),
                            onPressed: () {
                              _ctrl.clear();
                              _onChanged('');
                            },
                          )
                        : null,
                  ),
                ),
              ],
            ),
          ),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 16),
              child: LinearProgressIndicator(minHeight: 2.5),
            ),
          Expanded(
            child: _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(_error!, style: TextStyle(color: textMuted)),
                    ),
                  )
                : displayList.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(28),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.medication_liquid_rounded,
                                  size: 48, color: accent.withValues(alpha: 0.6)),
                              const SizedBox(height: 10),
                              Text(
                                queryEmpty
                                    ? 'اكتب اسم الدواء في الأعلى (مثل: أوجمنتين، بنادول، كونكور، أوميز)'
                                    : 'لا توجد نتائج مطابقة، جرّب اسماً أقصر أو الإنجليزي',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  color: textMuted,
                                  fontSize: 14,
                                  height: 1.5,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                        itemCount: displayList.length + (queryEmpty ? 1 : 0),
                        separatorBuilder: (_, __) => const SizedBox(height: 9),
                        itemBuilder: (_, idx) {
                          if (queryEmpty && idx == 0) {
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 4),
                              child: Text(
                                'من المفضلة وآخر عمليات البحث',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w800,
                                  color: accent,
                                ),
                              ),
                            );
                          }
                          final drug = displayList[queryEmpty ? idx - 1 : idx];
                          final preview = SmartDosageEngine.analyze(drug);
                          return Material(
                            color: surface,
                            borderRadius: BorderRadius.circular(18),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(18),
                              onTap: () => Navigator.of(context).pop(drug),
                              child: Container(
                                padding: const EdgeInsets.all(11),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(18),
                                  border: Border.all(color: border),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 54,
                                      height: 54,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(12),
                                        border: Border.all(color: border),
                                      ),
                                      child: CachedNetworkImage(
                                        imageUrl: drug.imageUrl,
                                        fit: BoxFit.contain,
                                        errorWidget: (_, __, ___) => const Icon(
                                          Icons.medication_rounded,
                                          color: Color(0xFF94A3B8),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 11),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            drug.displayName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14.5,
                                              fontWeight: FontWeight.w800,
                                              color: textPrimary,
                                            ),
                                          ),
                                          if (drug.active.isNotEmpty)
                                            Text(
                                              drug.active,
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                color: textMuted,
                                              ),
                                            ),
                                          const SizedBox(height: 5),
                                          Wrap(
                                            spacing: 6,
                                            runSpacing: 4,
                                            children: [
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: chipBg,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  preview.frequencyLabel,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: accent,
                                                  ),
                                                ),
                                              ),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                  horizontal: 8,
                                                  vertical: 2,
                                                ),
                                                decoration: BoxDecoration(
                                                  color: isDark
                                                      ? AppPalette.waitingBgDark
                                                      : AppPalette.waitingBg,
                                                  borderRadius:
                                                      BorderRadius.circular(8),
                                                ),
                                                child: Text(
                                                  preview.mealTiming.label,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w700,
                                                    color: isDark
                                                        ? AppPalette.waitingFgDark
                                                        : AppPalette.waitingFg,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(Icons.add_circle_rounded,
                                        color: accent, size: 24),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      ),
          ),
        ],
      ),
    );
  }
}
