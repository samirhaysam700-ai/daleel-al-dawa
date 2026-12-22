import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../services/app_update_service.dart';
import '../services/app_version.dart';
import '../services/ocr_service.dart';
import '../services/theme_service.dart';
import '../theme/app_theme.dart';
import 'alarm_sound_sheet.dart';
import 'permissions_sheet.dart';

class SettingsScreen extends StatefulWidget {
  final AppUpdateService updater;
  final ThemeService themeService;

  const SettingsScreen({
    super.key,
    required this.updater,
    required this.themeService,
  });

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _ocrReady = false;
  bool _downloadingOcr = false;
  double _ocrProgress = 0;

  @override
  void initState() {
    super.initState();
    _checkOcrState();
  }

  Future<void> _checkOcrState() async {
    final ready = await OcrService.isModelsReady();
    if (mounted) setState(() => _ocrReady = ready);
  }

  Future<void> _downloadOcrModels() async {
    setState(() {
      _downloadingOcr = true;
      _ocrProgress = 0;
    });
    try {
      await OcrService.ensureModelsReady(
        onProgress: (p, _, __) {
          if (mounted) setState(() => _ocrProgress = p);
        },
      );
      if (mounted) {
        setState(() => _ocrReady = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تم تحميل نموذج قراءة النصوص بنجاح ويعمل الآن بدون إنترنت')),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذّر تحميل النموذج، تحقق من اتصال الإنترنت')),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingOcr = false);
    }
  }

  void _showPrivacyPolicy() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.verified_user_rounded, color: AppPalette.primaryBlue),
            SizedBox(width: 8),
            Text('سياسة الخصوصية', style: TextStyle(fontWeight: FontWeight.w800)),
          ],
        ),
        content: const SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '1. الأمان والنزاهة',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
              ),
              SizedBox(height: 4),
              Text(
                'تطبيق دليل الدواء آمن بالكامل ولا يقوم بأي عملية اختراق أو استغلال لأي ثغرة أمنية في أي موقع أو نظام.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '2. مصادر البيانات والأصناف',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
              ),
              SizedBox(height: 4),
              Text(
                '• قاعدة بيانات الأدوية والأسعار: مستمدة من مكتبة الأدوية المصرية العامة مفتوحة المصدر (eg-drugs) التي تضم أكثر من 27,600 صنف دوائي بالأسماء العربية والإنجليزية والمواد الفعالة والشركات وأحدث الأسعار المتاحة.\n'
                '• صور العبوات الدوائية: صور استرشادية مفهرسة من محركات البحث العامة لتسهيل التعرف البصري على الدواء.\n'
                '• النشرة الطبية: ملخصات دوائية مرجعية مصنفة حسب المادة الفعالة والفئة العلاجية.\n'
                '• قراءة النصوص من الصور: نموذج ذكاء اصطناعي مفتوح المصدر (PaddleOCR PP-OCRv5) يعمل محليًا على جهازك.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '3. الإعلانات (Google AdMob)',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
              ),
              SizedBox(height: 4),
              Text(
                'يعرض التطبيق إعلانات بانر عبر خدمة Google AdMob لدعم استمرارية تطويره مجانًا. قد تستخدم Google معرّف الإعلانات الخاص بالجهاز لعرض إعلانات ملائمة وفق سياسة خصوصية Google، ويمكنك التحكم في تخصيص الإعلانات أو إيقافه في أي وقت من إعدادات جهازك.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '4. خصوصية بياناتك',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
              ),
              SizedBox(height: 4),
              Text(
                'لا يجمع التطبيق أو يرفع أي بيانات شخصية أو صور خاصة بك إلى أي خادم خارجي. سجل البحث والمفضلة تُحفظ محليًا على جهازك فقط.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '5. تنبيه طبي',
                style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
              ),
              SizedBox(height: 4),
              Text(
                'جميع الأسعار والمعلومات الدوائية لغرض الاستدلال فقط ولا تُغني عن استشارة الطبيب أو الصيدلي المختص.',
                style: TextStyle(height: 1.55),
              ),
            ],
          ),
        ),
        actions: [
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('فهمت'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final surface = isDark ? AppPalette.darkSurface : AppPalette.lightSurface;
    final surfaceAlt = isDark ? AppPalette.darkSurfaceAlt : AppPalette.lightSurfaceAlt;
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    return SafeArea(
      child: AnimatedBuilder(
        animation: Listenable.merge([widget.updater, widget.themeService]),
        builder: (context, _) {
          final up = widget.updater;
          final available = up.availableUpdate;
          final currentMode = widget.themeService.mode;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 30),
            children: [
              Text(
                'الإعدادات',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w900,
                  color: textPrimary,
                ),
              ),
              const SizedBox(height: 18),

              // Section 1: Theme Picker (matching Daleel Al-Dawa Al-Shamel 3-card design!)
              _sectionHeader(Icons.palette_rounded, 'المظهر'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Row(
                  children: [
                    _themeOption(
                      label: 'فاتح',
                      icon: Icons.wb_sunny_outlined,
                      selected: currentMode == ThemeMode.light,
                      onTap: () => widget.themeService.setMode(ThemeMode.light),
                      surfaceAlt: surfaceAlt,
                      border: border,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                    ),
                    const SizedBox(width: 10),
                    _themeOption(
                      label: 'داكن',
                      icon: Icons.dark_mode_rounded,
                      selected: currentMode == ThemeMode.dark,
                      onTap: () => widget.themeService.setMode(ThemeMode.dark),
                      surfaceAlt: surfaceAlt,
                      border: border,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                    ),
                    const SizedBox(width: 10),
                    _themeOption(
                      label: 'تلقائي',
                      icon: Icons.brightness_auto_rounded,
                      selected: currentMode == ThemeMode.system,
                      onTap: () => widget.themeService.setMode(ThemeMode.system),
                      surfaceAlt: surfaceAlt,
                      border: border,
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Section 1.5: Joraa Medication Alarm Settings
              _sectionHeader(Icons.alarm_on_rounded, 'منبّه الجرعات (جرعة)'),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    ListTile(
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
                      ),
                      onTap: () => PermissionsSheet.show(context),
                      leading: CircleAvatar(
                        backgroundColor: isDark
                            ? AppPalette.darkNavIndicator
                            : AppPalette.primaryContainer,
                        child: Icon(
                          Icons.shield_rounded,
                          color: isDark ? AppPalette.secondary : AppPalette.primary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        'أذونات عمل المنبه وتجربة الرنين',
                        style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                      ),
                      subtitle: Text(
                        'لضمان الرنين فوق شاشة القفل والعودة كل 5 دقائق',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                      trailing: Icon(Icons.chevron_left_rounded, color: textMuted),
                    ),
                    Divider(height: 1, color: border, indent: 16, endIndent: 16),
                    ListTile(
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.vertical(bottom: Radius.circular(20)),
                      ),
                      onTap: () => AlarmSoundSheet.show(context),
                      leading: CircleAvatar(
                        backgroundColor: isDark
                            ? AppPalette.darkNavIndicator
                            : AppPalette.primaryContainer,
                        child: Icon(
                          Icons.music_note_rounded,
                          color: isDark ? AppPalette.secondary : AppPalette.primary,
                          size: 20,
                        ),
                      ),
                      title: Text(
                        'صوت المنبه والاهتزاز',
                        style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                      ),
                      subtitle: Text(
                        'اختر نغمة مدمجة أو نغمة من موبايلك أو ملف MP3',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                      trailing: Icon(Icons.chevron_left_rounded, color: textMuted),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Section 2: App Version & Updates (ZERO mention of update source!)
              _sectionHeader(Icons.system_update_rounded, 'إصدار التطبيق والتحديثات'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('الإصدار الحالي', style: TextStyle(color: textMuted)),
                        Text(
                          AppVersion.displayLabel,
                          style: const TextStyle(
                            fontWeight: FontWeight.w800,
                            color: AppPalette.primaryBlue,
                          ),
                        ),
                      ],
                    ),
                    if (up.latestVersionChecked != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('آخر إصدار متاح', style: TextStyle(color: textMuted)),
                          Text(
                            'v${up.latestVersionChecked}',
                            style: TextStyle(fontWeight: FontWeight.w800, color: textPrimary),
                          ),
                        ],
                      ),
                    ],
                    if (up.isLatestAlreadyDownloaded && up.readyUpdate != null) ...[
                      const SizedBox(height: 10),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                        decoration: BoxDecoration(
                          color: AppPalette.pricePillBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              color: AppPalette.pricePillText,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'التحديث v${up.readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت بدون إعادة تحميل',
                                style: const TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: AppPalette.pricePillText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else if (up.statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        up.statusMessage!,
                        style: TextStyle(
                          fontSize: 13,
                          color: up.hasUpdate ? AppPalette.primaryBlue : textMuted,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                    if (up.downloading) ...[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: up.downloadProgress > 0 ? up.downloadProgress : null,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        'التحميل مستمر في الخلفية حتى عند الخروج من التطبيق',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ],
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: (up.checking || up.downloading)
                                ? null
                                : () => up.checkForUpdates(manual: true),
                            icon: up.checking
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('التحقق من التحديث'),
                          ),
                        ),
                        if (up.isLatestAlreadyDownloaded && up.readyUpdate != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: up.installing ? null : up.installReadyUpdate,
                              style: FilledButton.styleFrom(
                                backgroundColor: const Color(0xFF1B8A5A),
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.install_mobile_rounded, size: 18),
                              label: const Text('تثبيت التحديث الآن'),
                            ),
                          ),
                        ] else if (available != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: up.downloading ? null : up.downloadOrInstallUpdate,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppPalette.primaryBlue,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                available.hasDeltaPatch
                                    ? 'تحميل بالخلفية (${available.formattedSize})'
                                    : (available.formattedSize.isNotEmpty
                                        ? 'تحميل (${available.formattedSize})'
                                        : 'تحميل بالخلفية'),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 10),
                    Divider(color: border, height: 1),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      value: up.autoBackgroundDownload,
                      activeColor: AppPalette.primaryBlue,
                      onChanged: up.setAutoBackgroundDownload,
                      title: Text(
                        'التحميل التلقائي في الخلفية',
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: textPrimary,
                        ),
                      ),
                      subtitle: Text(
                        'يحمّل التحديثات تلقائيًا ويحفظها لتثبيتها في أي وقت دون إعادة التحميل',
                        style: TextStyle(fontSize: 12, color: textMuted),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Section 3: Offline OCR Model
              _sectionHeader(Icons.document_scanner_rounded, 'نموذج قراءة النصوص من الصور'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ocrReady
                          ? 'النموذج مثبّت ويعمل محليًا بدون إنترنت (عربي + إنجليزي).'
                          : 'النموذج غير محمّل بعد (~12.8 MB لمرة واحدة فقط).',
                      style: TextStyle(fontSize: 13, color: textMuted),
                    ),
                    if (_downloadingOcr) ...[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: _ocrProgress > 0 ? _ocrProgress : null,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ],
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: !_ocrReady
                          ? FilledButton.icon(
                              onPressed: _downloadingOcr ? null : _downloadOcrModels,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppPalette.primaryBlue,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.download_for_offline_rounded, size: 18),
                              label: const Text('تحميل النموذج الآن'),
                            )
                          : OutlinedButton.icon(
                              onPressed: () async {
                                await OcrService.clearModels();
                                await _checkOcrState();
                              },
                              icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              label: const Text('حذف ملفات النموذج المؤقتة'),
                            ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // Section 4: About, Privacy Policy & Developer
              _sectionHeader(Icons.info_rounded, 'عن التطبيق والخصوصية'),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'التطبيق لا يخترق أو يستغل أي ثغرة أمنية، وجميع الأسعار والأصناف مأخوذة من مكتبة أدوية مصرية عامة بأحدث الأسعار المتاحة.',
                      style: TextStyle(fontSize: 13.5, color: textPrimary, height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _showPrivacyPolicy,
                        icon: const Icon(Icons.policy_rounded, size: 18),
                        label: const Text('سياسة الخصوصية كاملة'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Share App Download Link Card
              Container(
                margin: const EdgeInsets.only(bottom: 18),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
                  onTap: () {
                    Share.share(
                      'حمّل تطبيق دليل الدواء — دليلك السريع للبحث في أكثر من 27,600 دواء مصري بالاسم والمادة الفعالة والصورة والباركود مع أحدث الأسعار والبدائل والنشرة الطبية:\n\n${AppVersion.directDownloadLink}',
                      subject: 'تحميل تطبيق دليل الدواء',
                    );
                  },
                  leading: CircleAvatar(
                    backgroundColor: isDark ? AppPalette.darkNavIndicator : AppPalette.lightCompanyBg,
                    child: const Icon(Icons.share_rounded, color: AppPalette.primaryBlue),
                  ),
                  title: Text(
                    'مشاركة رابط تحميل التطبيق',
                    style: TextStyle(fontWeight: FontWeight.w700, color: textPrimary),
                  ),
                  subtitle: Text(
                    'أرسل رابط تحميل أحدث إصدار لأصدقائك مباشرة',
                    style: TextStyle(fontSize: 12.5, color: textMuted),
                  ),
                  trailing: IconButton(
                    tooltip: 'نسخ الرابط',
                    icon: const Icon(Icons.copy_rounded, size: 20, color: AppPalette.primaryBlue),
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: AppVersion.directDownloadLink));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('تم نسخ رابط تحميل التطبيق')),
                      );
                    },
                  ),
                ),
              ),

              // Subtle Centered Copyright Footer
              Padding(
                padding: const EdgeInsets.only(top: 6, bottom: 16),
                child: Column(
                  children: [
                    Divider(color: border, indent: 48, endIndent: 48),
                    const SizedBox(height: 10),
                    Text(
                      'كل الحقوق محفوظة لـ سمير هيثم ®',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: textMuted,
                        letterSpacing: 0.2,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _sectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, color: AppPalette.primaryBlue, size: 19),
        const SizedBox(width: 7),
        Text(
          title,
          style: const TextStyle(
            fontSize: 14.5,
            fontWeight: FontWeight.w800,
            color: AppPalette.primaryBlue,
          ),
        ),
      ],
    );
  }

  Widget _themeOption({
    required String label,
    required IconData icon,
    required bool selected,
    required VoidCallback onTap,
    required Color surfaceAlt,
    required Color border,
    required Color textPrimary,
    required Color textMuted,
  }) {
    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 6),
          decoration: BoxDecoration(
            color: selected ? AppPalette.primaryBlue.withValues(alpha: 0.16) : surfaceAlt,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: selected ? AppPalette.primaryBlue : border,
              width: selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                icon,
                size: 24,
                color: selected ? AppPalette.primaryBlue : textMuted,
              ),
              const SizedBox(height: 6),
              Text(
                label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: selected ? FontWeight.w800 : FontWeight.w600,
                  color: selected ? AppPalette.primaryBlue : textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
