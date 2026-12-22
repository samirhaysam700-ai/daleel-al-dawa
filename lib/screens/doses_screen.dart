import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../models/medication.dart';
import '../services/joraa_bridge.dart';
import '../services/local_storage_service.dart';
import '../theme/app_theme.dart';
import '../utils/arabic_format.dart';
import 'alarm_sound_sheet.dart';
import 'medication_form_screen.dart';
import 'permissions_sheet.dart';

class DosesScreen extends StatefulWidget {
  const DosesScreen({
    super.key,
    required this.storage,
    this.onActiveCountChanged,
  });

  final LocalStorageService storage;
  final ValueChanged<int>? onActiveCountChanged;

  @override
  State<DosesScreen> createState() => _DosesScreenState();
}

class _DosesScreenState extends State<DosesScreen> with WidgetsBindingObserver {
  StreamSubscription<dynamic>? _refreshSub;

  int _subTab = 0; // 0 = اليوم, 1 = أدويتي, 2 = السجل
  String? _historyFilter; // null | 'taken' | 'missed'

  List<DoseRecord> _todayDoses = const [];
  List<Medication> _medications = const [];
  List<DoseRecord> _historyDoses = const [];
  DashboardStats _stats = DashboardStats.empty();
  PermissionStatus _permissions = PermissionStatus.unknown();
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshSub = JoraaBridge.instance.refreshStream.listen((_) {
      _loadAll(silent: true);
    });
    _loadAll();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshSub?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _loadAll(silent: true);
    }
  }

  Future<void> _loadAll({bool silent = false}) async {
    if (!silent && mounted) setState(() => _loading = true);
    try {
      final results = await Future.wait([
        JoraaBridge.instance.getTodayDoses(),
        JoraaBridge.instance.getMedications(),
        JoraaBridge.instance.getHistoryDoses(filter: _historyFilter),
        JoraaBridge.instance.getDashboardStats(),
        JoraaBridge.instance.getPermissionStatus(),
      ]);
      if (!mounted) return;
      final today = results[0] as List<DoseRecord>;
      final meds = results[1] as List<Medication>;
      final hist = results[2] as List<DoseRecord>;
      final stats = results[3] as DashboardStats;
      final perms = results[4] as PermissionStatus;
      setState(() {
        _todayDoses = today;
        _medications = meds;
        _historyDoses = hist;
        _stats = stats;
        _permissions = perms;
        _loading = false;
      });
      widget.onActiveCountChanged?.call(stats.waitingToday);
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  Future<void> _openAddOrEdit({Medication? existing}) async {
    final saved = await Navigator.of(context).push<bool>(
      MaterialPageRoute(
        builder: (_) => MedicationFormScreen(
          storage: widget.storage,
          existing: existing,
        ),
      ),
    );
    if (saved == true) {
      await _loadAll(silent: true);
      if (!_permissions.allGranted && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: const Text('تم حفظ الجرعة! فعّل أذونات المنبه ليصلك الرنين دائماً'),
            action: SnackBarAction(
              label: 'تفعيل',
              textColor: const Color(0xFF93C5FD),
              onPressed: () => PermissionsSheet.show(
                context,
                onChanged: () => _loadAll(silent: true),
              ),
            ),
          ),
        );
      }
    }
  }

  Future<void> _markTaken(DoseRecord dose) async {
    await JoraaBridge.instance.markDoseTaken(dose.doseKey);
    await _loadAll(silent: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('ألف سلامة! تم تسجيل أخذ «${dose.medName}» ✓')),
    );
  }

  Future<void> _snooze(DoseRecord dose) async {
    await JoraaBridge.instance.snoozeDose(dose.doseKey);
    await _loadAll(silent: true);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('سيعود المنبه بعد 5 دقائق لتذكيرك بـ «${dose.medName}»')),
    );
  }

  Future<void> _toggleMed(Medication med, bool enabled) async {
    await JoraaBridge.instance.toggleMedication(med.id, enabled);
    await _loadAll(silent: true);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;

    final progress = _stats.totalToday > 0
        ? (_stats.takenToday / _stats.totalToday).clamp(0.0, 1.0)
        : 0.0;
    final activeDoses = _todayDoses.where((d) => d.isActive).toList();
    final showingEmptyCta = !_loading &&
        ((_subTab == 0 && _todayDoses.isEmpty) ||
            (_subTab == 1 && _medications.isEmpty));

    return Scaffold(
      floatingActionButton: showingEmptyCta
          ? null
          : FloatingActionButton.extended(
              onPressed: () => _openAddOrEdit(),
              backgroundColor: AppPalette.primary,
              foregroundColor: Colors.white,
              elevation: 4,
              icon: const Icon(Icons.add_alarm_rounded),
              label: const Text(
                'إضافة علاج للجرعات',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
      body: RefreshIndicator(
        color: AppPalette.primary,
        onRefresh: () => _loadAll(silent: true),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Signature Joraa Emerald Gradient Header
            SliverToBoxAdapter(
              child: _JoraaHeader(
                stats: _stats,
                progress: progress,
                missingPermissions: _permissions.missingCount,
                onOpenPermissions: () => PermissionsSheet.show(
                  context,
                  onChanged: () => _loadAll(silent: true),
                ),
                onOpenSound: () => AlarmSoundSheet.show(context),
              ),
            ),

            // Segmented Pills: جرعات اليوم | أدويتي | السجل
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
                child: Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: surface,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: border),
                  ),
                  child: Row(
                    children: [
                      _segItem(0, 'جرعات اليوم', Icons.today_rounded, textMuted),
                      _segItem(1, 'أدويتي (${_medications.length})',
                          Icons.medication_rounded, textMuted),
                      _segItem(2, 'السجل', Icons.insights_rounded, textMuted),
                    ],
                  ),
                ),
              ),
            ),

            if (_loading)
              const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_subTab == 0) ...[
              if (!_permissions.allGranted)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _PermissionWarningBanner(
                      missingCount: _permissions.missingCount,
                      onTap: () => PermissionsSheet.show(
                        context,
                        onChanged: () => _loadAll(silent: true),
                      ),
                    ),
                  ),
                ),
              if (activeDoses.isNotEmpty)
                SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                    child: _ActiveAlertBanner(
                      dose: activeDoses.first,
                      onMarkTaken: () => _markTaken(activeDoses.first),
                      onSnooze: () => _snooze(activeDoses.first),
                    ),
                  ),
                ),
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 10),
                  child: Row(
                    children: [
                      Text(
                        'جرعات النهارده',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w800,
                          color: textPrimary,
                        ),
                      ),
                      const SizedBox(width: 8),
                      if (_todayDoses.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: chipBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_todayDoses.length}',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w800,
                              color: accent,
                            ),
                          ),
                        ),
                      const Spacer(),
                      if (_stats.waitingToday > 0)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: isDark
                                ? AppPalette.waitingBgDark
                                : AppPalette.waitingBg,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: Text(
                            '${_stats.waitingToday} مستنية تأكيد',
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: isDark
                                  ? AppPalette.waitingFgDark
                                  : AppPalette.waitingFg,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              if (_todayDoses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyDosesState(onAdd: () => _openAddOrEdit()),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
                  sliver: SliverList.separated(
                    itemCount: _todayDoses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (_, idx) {
                      final dose = _todayDoses[idx];
                      return _DoseTile(
                        dose: dose,
                        onMarkTaken: () => _markTaken(dose),
                        onSnooze: () => _snooze(dose),
                      );
                    },
                  ),
                ),
            ] else if (_subTab == 1) ...[
              if (_medications.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: _EmptyDosesState(onAdd: () => _openAddOrEdit()),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                  sliver: SliverList.separated(
                    itemCount: _medications.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 11),
                    itemBuilder: (_, idx) {
                      final med = _medications[idx];
                      return _MedicationCard(
                        med: med,
                        onTap: () => _openAddOrEdit(existing: med),
                        onToggle: (v) => _toggleMed(med, v),
                      );
                    },
                  ),
                ),
            ] else ...[
              // Adherence Summary + Filter + History List
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                  child: Column(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(15),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          children: [
                            _statCol('${_stats.adherencePercent}%', 'الالتزام', accent),
                            _statDivider(border),
                            _statCol(
                              '${_stats.totalTakenAll}',
                              'تم أخذها',
                              isDark ? AppPalette.takenFgDark : AppPalette.takenFg,
                            ),
                            _statDivider(border),
                            _statCol(
                              '${_stats.totalMissedAll}',
                              'فائتة',
                              isDark ? AppPalette.missedFgDark : AppPalette.missedFg,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          for (final f in const [
                            (null, 'الكل'),
                            ('taken', 'اتاخدت'),
                            ('missed', 'فائتة'),
                          ]) ...[
                            ChoiceChip(
                              selected: _historyFilter == f.$1,
                              label: Text(f.$2),
                              selectedColor: AppPalette.primary,
                              labelStyle: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: _historyFilter == f.$1
                                    ? Colors.white
                                    : textPrimary,
                              ),
                              onSelected: (_) async {
                                setState(() => _historyFilter = f.$1);
                                await _loadAll(silent: true);
                              },
                            ),
                            const SizedBox(width: 8),
                          ],
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (_historyDoses.isEmpty)
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'لا يوجد سجل جرعات بعد — ستظهر هنا كل الجرعات المؤكدة أو الفائتة.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: textMuted, fontSize: 14),
                      ),
                    ),
                  ),
                )
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                  sliver: SliverList.separated(
                    itemCount: _historyDoses.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 9),
                    itemBuilder: (_, idx) {
                      final d = _historyDoses[idx];
                      final taken = d.isTaken;
                      final fg = taken
                          ? (isDark ? AppPalette.takenFgDark : AppPalette.takenFg)
                          : (isDark ? AppPalette.missedFgDark : AppPalette.missedFg);
                      final bg = taken
                          ? (isDark ? AppPalette.takenBgDark : AppPalette.takenBg)
                          : (isDark ? AppPalette.missedBgDark : AppPalette.missedBg);
                      return Container(
                        padding: const EdgeInsets.all(13),
                        decoration: BoxDecoration(
                          color: surface,
                          borderRadius: BorderRadius.circular(18),
                          border: Border.all(color: border),
                        ),
                        child: Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.all(9),
                              decoration: BoxDecoration(
                                color: bg,
                                borderRadius: BorderRadius.circular(13),
                              ),
                              child: Icon(
                                taken
                                    ? Icons.check_circle_rounded
                                    : Icons.cancel_rounded,
                                color: fg,
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 11),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    d.medName,
                                    style: TextStyle(
                                      fontSize: 15,
                                      fontWeight: FontWeight.w800,
                                      color: textPrimary,
                                    ),
                                  ),
                                  Text(
                                    '${d.medDose} • ${ArabicFormat.relativeDayLabel(d.scheduledDate)} (${ArabicFormat.time12h(d.scheduledTime)})',
                                    style: TextStyle(fontSize: 12, color: textMuted),
                                  ),
                                ],
                              ),
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 9,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: bg,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    d.arabicStatusLabel,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w800,
                                      color: fg,
                                    ),
                                  ),
                                ),
                                if (taken && d.confirmedAt != null) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    ArabicFormat.delayLabel(
                                      d.scheduledAt,
                                      d.confirmedAt!,
                                    ),
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: textMuted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _segItem(int index, String label, IconData icon, Color muted) {
    final active = _subTab == index;
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: () => setState(() => _subTab = index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: active ? AppPalette.primary : Colors.transparent,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 16, color: active ? Colors.white : muted),
              const SizedBox(width: 5),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: active ? FontWeight.w800 : FontWeight.w600,
                    color: active ? Colors.white : muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statCol(String val, String label, Color color) {
    return Expanded(
      child: Column(
        children: [
          Text(
            val,
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w900,
              color: color,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  Widget _statDivider(Color border) => Container(
        width: 1,
        height: 36,
        color: border,
      );
}

class _JoraaHeader extends StatelessWidget {
  const _JoraaHeader({
    required this.stats,
    required this.progress,
    required this.missingPermissions,
    required this.onOpenPermissions,
    required this.onOpenSound,
  });

  final DashboardStats stats;
  final double progress;
  final int missingPermissions;
  final VoidCallback onOpenPermissions;
  final VoidCallback onOpenSound;

  @override
  Widget build(BuildContext context) {
    final topPad = MediaQuery.of(context).padding.top;
    return Container(
      padding: EdgeInsets.fromLTRB(20, topPad + 14, 20, 20),
      decoration: const BoxDecoration(
        gradient: AppPalette.heroGradient,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(30)),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.28),
                  ),
                ),
                child: const Icon(
                  Icons.medication_liquid_rounded,
                  color: Colors.white,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'منبّه الجرعات • جرعة',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                        color: Colors.white,
                        height: 1.15,
                      ),
                    ),
                    Text(
                      ArabicFormat.headerDate(DateTime.now()),
                      style: TextStyle(
                        fontSize: 12.5,
                        color: Colors.white.withValues(alpha: 0.86),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'صوت المنبه والاهتزاز',
                onPressed: onOpenSound,
                style: IconButton.styleFrom(
                  backgroundColor: Colors.white.withValues(alpha: 0.16),
                  foregroundColor: Colors.white,
                ),
                icon: const Icon(Icons.music_note_rounded, size: 21),
              ),
              const SizedBox(width: 6),
              Stack(
                clipBehavior: Clip.none,
                children: [
                  IconButton(
                    tooltip: 'الأذونات وتجربة المنبه',
                    onPressed: onOpenPermissions,
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.16),
                      foregroundColor: Colors.white,
                    ),
                    icon: const Icon(Icons.notifications_active_outlined, size: 21),
                  ),
                  if (missingPermissions > 0)
                    Positioned(
                      top: 2,
                      left: 2,
                      child: Container(
                        width: 18,
                        height: 18,
                        alignment: Alignment.center,
                        decoration: const BoxDecoration(
                          color: AppPalette.waitingAccent,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          '$missingPermissions',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.18),
              ),
            ),
            child: Row(
              children: [
                SizedBox(
                  width: 68,
                  height: 68,
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        width: 64,
                        height: 64,
                        child: TweenAnimationBuilder<double>(
                          tween: Tween<double>(begin: 0, end: progress),
                          duration: const Duration(milliseconds: 600),
                          curve: Curves.easeOutCubic,
                          builder: (_, value, __) => CircularProgressIndicator(
                            value: value,
                            strokeWidth: 5.5,
                            backgroundColor: Colors.white.withValues(alpha: 0.24),
                            valueColor: const AlwaysStoppedAnimation<Color>(
                              Color(0xFFBAE6FD),
                            ),
                            strokeCap: StrokeCap.round,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.all(11),
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          child: Directionality(
                            textDirection: TextDirection.ltr,
                            child: Text(
                              stats.totalToday > 0
                                  ? '${(progress * 100).round()}%'
                                  : '0%',
                              maxLines: 1,
                              softWrap: false,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w800,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        stats.totalToday == 0
                            ? 'لا توجد جرعات مجدولة اليوم'
                            : stats.takenToday == stats.totalToday
                                ? 'ممتاز! أخذت كل جرعات اليوم'
                                : 'أخذت ${stats.takenToday} من ${stats.totalToday} جرعة اليوم',
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'متبقي: ${stats.upcomingToday} جاية • ${stats.waitingToday} مستنية • ${stats.missedToday} فائتة',
                        style: TextStyle(
                          fontSize: 12,
                          color: Colors.white.withValues(alpha: 0.86),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _PermissionWarningBanner extends StatelessWidget {
  const _PermissionWarningBanner({
    required this.missingCount,
    required this.onTap,
  });

  final int missingCount;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final bg = isDark ? AppPalette.waitingBgDark : AppPalette.waitingBg;
    final fg = isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(18),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(
              color: AppPalette.waitingAccent.withValues(alpha: 0.55),
            ),
          ),
          child: Row(
            children: [
              Icon(Icons.warning_amber_rounded, color: fg, size: 24),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'ينقصك $missingCount من أذونات المنبه',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: fg,
                      ),
                    ),
                    Text(
                      'اضغط لتفعيلها وضمان الرنين فوق شاشة القفل كل 5 دقائق',
                      style: TextStyle(
                        fontSize: 12,
                        color: fg.withValues(alpha: 0.88),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(Icons.chevron_left_rounded, color: fg),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActiveAlertBanner extends StatelessWidget {
  const _ActiveAlertBanner({
    required this.dose,
    required this.onMarkTaken,
    required this.onSnooze,
  });

  final DoseRecord dose;
  final VoidCallback onMarkTaken;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final nextStr = dose.nextAlarmAt != null
        ? ArabicFormat.time12hFromMillis(dose.nextAlarmAt!)
        : null;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        gradient: isDark
            ? const LinearGradient(
                colors: [Color(0xFF3E290A), Color(0xFF2C1D07)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              )
            : const LinearGradient(
                colors: [Color(0xFFFFFBEB), Color(0xFFFEF3C7)],
                begin: Alignment.topRight,
                end: Alignment.bottomLeft,
              ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: AppPalette.waitingAccent.withValues(alpha: 0.72),
          width: 1.4,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_active_rounded,
                color: isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg,
                size: 22,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  dose.isRinging
                      ? 'المنبه يرن الآن: ${dose.medName}'
                      : 'هل أخذت ${dose.medName}؟',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: isDark
                        ? const Color(0xFFFEF3C7)
                        : const Color(0xFF78350F),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 5),
          Text(
            nextStr != null
                ? '${dose.medDose} • ميعادها ${ArabicFormat.time12h(dose.scheduledTime)} • سيعود المنبه $nextStr'
                : '${dose.medDose} • ميعادها ${ArabicFormat.time12h(dose.scheduledTime)}',
            style: TextStyle(
              fontSize: 12.5,
              color: isDark ? AppPalette.waitingFgDark : const Color(0xFF92400E),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: FilledButton.icon(
                  onPressed: onMarkTaken,
                  style: FilledButton.styleFrom(
                    backgroundColor: AppPalette.takenAccent,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.check_rounded, size: 19),
                  label: const Text('أخدته ✓', style: TextStyle(fontSize: 14.5)),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: onSnooze,
                  style: OutlinedButton.styleFrom(
                    foregroundColor:
                        isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg,
                    side: const BorderSide(color: AppPalette.waitingAccent),
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(13),
                    ),
                  ),
                  icon: const Icon(Icons.snooze_rounded, size: 18),
                  label: const Text('لسه (5 د)', style: TextStyle(fontSize: 14)),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _DoseTile extends StatelessWidget {
  const _DoseTile({
    required this.dose,
    required this.onMarkTaken,
    required this.onSnooze,
  });

  final DoseRecord dose;
  final VoidCallback onMarkTaken;
  final VoidCallback onSnooze;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    final (fg, bg, icon) = switch (dose.status) {
      'taken' => (
          isDark ? AppPalette.takenFgDark : AppPalette.takenFg,
          isDark ? AppPalette.takenBgDark : AppPalette.takenBg,
          Icons.check_circle_rounded,
        ),
      'missed' => (
          isDark ? AppPalette.missedFgDark : AppPalette.missedFg,
          isDark ? AppPalette.missedBgDark : AppPalette.missedBg,
          Icons.cancel_rounded,
        ),
      'ringing' || 'waiting_confirm' => (
          isDark ? AppPalette.waitingFgDark : AppPalette.waitingFg,
          isDark ? AppPalette.waitingBgDark : AppPalette.waitingBg,
          Icons.notifications_active_rounded,
        ),
      _ => (
          isDark ? AppPalette.upcomingFgDark : AppPalette.upcomingFg,
          isDark ? AppPalette.upcomingBgDark : AppPalette.upcomingBg,
          Icons.schedule_rounded,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: surface,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: dose.isActive
              ? AppPalette.waitingAccent.withValues(alpha: 0.7)
              : border,
          width: dose.isActive ? 1.5 : 1,
        ),
      ),
      child: Row(
        children: [
          Container(
            width: 72,
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
            decoration: BoxDecoration(
              color: bg.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: fg, size: 18),
                const SizedBox(height: 4),
                Text(
                  ArabicFormat.time12h(dose.scheduledTime),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                    color: fg,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.medName,
                  style: TextStyle(
                    fontSize: 15.5,
                    fontWeight: FontWeight.w800,
                    color: dose.isTaken ? textMuted : textPrimary,
                    decoration: dose.isTaken ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  dose.medDose,
                  style: TextStyle(fontSize: 12.8, color: textMuted),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: bg,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        dose.arabicStatusLabel,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: fg,
                        ),
                      ),
                    ),
                    if (dose.isTaken && dose.confirmedAt != null)
                      Text(
                        'الساعة ${ArabicFormat.time12hFromMillis(dose.confirmedAt!)}',
                        style: TextStyle(
                          fontSize: 11.5,
                          color: fg,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
          if (dose.isActive || dose.isUpcoming) ...[
            const SizedBox(width: 6),
            IconButton(
              tooltip: 'تأكيد أخذ الجرعة',
              onPressed: onMarkTaken,
              style: IconButton.styleFrom(
                backgroundColor: dose.isActive
                    ? AppPalette.takenAccent
                    : (isDark
                        ? AppPalette.darkNavIndicator
                        : AppPalette.primaryContainer),
                foregroundColor: dose.isActive
                    ? Colors.white
                    : (isDark ? AppPalette.secondary : AppPalette.primaryDark),
              ),
              icon: const Icon(Icons.check_rounded),
            ),
          ],
        ],
      ),
    );
  }
}

class _MedicationCard extends StatelessWidget {
  const _MedicationCard({
    required this.med,
    required this.onTap,
    required this.onToggle,
  });

  final Medication med;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggle;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;

    return Material(
      color: surface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: border),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  if (med.drugImageUrl.isNotEmpty)
                    Container(
                      width: 50,
                      height: 50,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(13),
                        border: Border.all(color: border),
                      ),
                      child: CachedNetworkImage(
                        imageUrl: med.drugImageUrl,
                        fit: BoxFit.contain,
                        errorWidget: (_, __, ___) =>
                            Icon(Icons.medication_rounded, color: accent),
                      ),
                    )
                  else
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(Icons.medication_rounded, color: accent, size: 25),
                    ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          med.name,
                          style: TextStyle(
                            fontSize: 15.5,
                            fontWeight: FontWeight.w800,
                            color: med.enabled ? textPrimary : textMuted,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${med.dose} • ${med.frequencySummary}',
                          style: TextStyle(fontSize: 12.5, color: textMuted),
                        ),
                      ],
                    ),
                  ),
                  Switch(
                    value: med.enabled,
                    activeColor: accent,
                    onChanged: onToggle,
                  ),
                ],
              ),
              if (med.guidance.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(
                  med.guidance,
                  style: TextStyle(fontSize: 12, color: textMuted, height: 1.4),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  ...med.times.map(
                    (t) => Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: chipBg,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        ArabicFormat.time12h(t),
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w800,
                          color: accent,
                        ),
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.waitingBgDark
                          : AppPalette.waitingBg,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      med.mealTiming.label,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isDark
                            ? AppPalette.waitingFgDark
                            : AppPalette.waitingFg,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: isDark
                          ? AppPalette.darkSurfaceAlt
                          : AppPalette.lightSurfaceAlt,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      ArabicFormat.daysSummary(med.daysMask),
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyDosesState extends StatelessWidget {
  const _EmptyDosesState({required this.onAdd});

  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final chipBg = isDark ? AppPalette.darkNavIndicator : AppPalette.primaryContainer;
    final accent = isDark ? AppPalette.secondary : AppPalette.primary;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    return Padding(
      padding: const EdgeInsets.fromLTRB(28, 16, 28, 96),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 82,
            height: 82,
            decoration: BoxDecoration(
              color: chipBg,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.medication_liquid_rounded,
              size: 42,
              color: accent,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'ابدأ بجدولة أول علاج لك',
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'اختر أي دواء من دليل الدواء وسنخصص لك تلقائياً كم مرة يومياً وهل قبل أم بعد الأكل، مع منبه ذكي يرجع كل 5 دقائق حتى تؤكد أخذ الجرعة.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 13.5, color: textMuted, height: 1.55),
          ),
          const SizedBox(height: 18),
          FilledButton.icon(
            onPressed: onAdd,
            icon: const Icon(Icons.auto_awesome_rounded),
            label: const Text('اختر علاجاً واضبط جرعته الآن'),
          ),
        ],
      ),
    );
  }
}
