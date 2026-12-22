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
  static const MethodChannel _platformChannel =
      MethodChannel('com.samirhaysam.daleelaldawa/updater');
  static const String _whatsappPhoneDisplay = '01069444711';
  static const String _whatsappPhoneIntl = '201069444711';
  static const Color _whatsappGreen = Color(0xFF25D366);
  static const Color _whatsappDark = Color(0xFF128C7E);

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
          const SnackBar(
            content: Text('تم تحميل نموذج قراءة النصوص بنجاح ويعمل الآن بدون إنترنت'),
          ),
        );
      }
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّر تحميل النموذج، تحقق من اتصال الإنترنت'),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _downloadingOcr = false);
    }
  }

  Future<void> _openWhatsApp(String message) async {
    final encoded = Uri.encodeComponent(message);
    final url = 'https://wa.me/$_whatsappPhoneIntl?text=$encoded';
    try {
      final opened = await _platformChannel.invokeMethod<bool>(
        'openExternalUrl',
        {'url': url},
      );
      if (opened != true && mounted) {
        Clipboard.setData(const ClipboardData(text: _whatsappPhoneDisplay));
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّر فتح واتساب مباشرة — تم نسخ الرقم $_whatsappPhoneDisplay'),
          ),
        );
      }
    } catch (_) {
      if (!mounted) return;
      Clipboard.setData(const ClipboardData(text: _whatsappPhoneDisplay));
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('تم نسخ رقم الواتساب $_whatsappPhoneDisplay'),
        ),
      );
    }
  }

  void _shareApp() {
    Share.share(
      'حمّل تطبيق دليل الدواء — دليلك السريع للبحث في أكثر من 27,600 دواء مصري بالاسم والمادة الفعالة والصورة والباركود مع أحدث الأسعار والبدائل والنشرة الطبية ومنبّه الجرعات الذكي:\n\n${AppVersion.directDownloadLink}',
      subject: 'تحميل تطبيق دليل الدواء',
    );
  }

  void _showPrivacyPolicy() {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showDialog<void>(
      context: context,
      builder: (ctx) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          backgroundColor: isDark ? AppPalette.darkSurface : AppPalette.lightSurface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(22)),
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
                  'لا يجمع التطبيق أو يرفع أي بيانات شخصية أو صور أو جداول جرعات خاصة بك إلى أي خادم خارجي. سجل البحث والمفضلة وجدول الجرعات تُحفظ محليًا على جهازك فقط.',
                  style: TextStyle(height: 1.55),
                ),
                SizedBox(height: 12),
                Text(
                  '5. تنبيه طبي',
                  style: TextStyle(fontWeight: FontWeight.w800, color: AppPalette.primaryBlue),
                ),
                SizedBox(height: 4),
                Text(
                  'جميع الأسعار والمعلومات الدوائية وجداول الجرعات المقترحة لغرض الاستدلال فقط ولا تُغني عن استشارة الطبيب أو الصيدلي المختص.',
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
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 30),
            children: [
              // Clean Page Title
              Padding(
                padding: const EdgeInsets.only(bottom: 14),
                child: Text(
                  'الإعدادات',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: textPrimary,
                  ),
                ),
              ),

              // 1. Sleek App Identity Header Card
              Container(
                padding: const EdgeInsets.all(15),
                decoration: BoxDecoration(
                  gradient: AppPalette.heroGradient,
                  borderRadius: BorderRadius.circular(22),
                  boxShadow: [
                    BoxShadow(
                      color: AppPalette.primaryDark.withValues(alpha: 0.28),
                      blurRadius: 16,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.5,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 13),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'دليل الدواء',
                            style: TextStyle(
                              fontSize: 18.5,
                              fontWeight: FontWeight.w800,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 9,
                                  vertical: 2.5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  AppVersion.displayLabel,
                                  style: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  'الأدوية المصرية ومنبّه الجرعات',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.white.withValues(alpha: 0.85),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      tooltip: 'مشاركة التطبيق',
                      onPressed: _shareApp,
                      style: IconButton.styleFrom(
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        foregroundColor: Colors.white,
                      ),
                      icon: const Icon(Icons.share_rounded, size: 20),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 2. Contact Us & Custom App Development (WhatsApp 01069444711)
              _groupLabel('تواصل معنا وتطوير التطبيقات', textMuted),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: _whatsappGreen.withValues(alpha: isDark ? 0.45 : 0.55),
                    width: 1.3,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 46,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_whatsappGreen, _whatsappDark],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(
                            Icons.chat_rounded,
                            color: Colors.white,
                            size: 24,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تواصل معنا عبر واتساب',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Row(
                                children: [
                                  const Icon(
                                    Icons.phone_rounded,
                                    size: 13.5,
                                    color: _whatsappGreen,
                                  ),
                                  const SizedBox(width: 4),
                                  Directionality(
                                    textDirection: TextDirection.ltr,
                                    child: Text(
                                      _whatsappPhoneDisplay,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isDark
                                            ? const Color(0xFF6EE7B7)
                                            : _whatsappDark,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                        ),
                        IconButton(
                          tooltip: 'نسخ الرقم',
                          onPressed: () {
                            Clipboard.setData(
                              const ClipboardData(text: _whatsappPhoneDisplay),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('تم نسخ رقم الواتساب $_whatsappPhoneDisplay'),
                              ),
                            );
                          },
                          icon: Icon(Icons.copy_rounded, size: 19, color: textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: _whatsappGreen.withValues(alpha: isDark ? 0.12 : 0.09),
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Padding(
                            padding: EdgeInsets.only(top: 2),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 18,
                              color: _whatsappGreen,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'متاح طلب تصميم وبرمجة أي تطبيق بأي فكرة باحترافية عالية (أندرويد / آيفون / ويب) — تواصل معنا مباشرة لتحويل فكرتك إلى تطبيق حقيقي!',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: textPrimary,
                                height: 1.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: FilledButton.icon(
                            onPressed: () => _openWhatsApp(
                              'السلام عليكم، أرغب في طلب تصميم وبرمجة تطبيق خاص (من تطبيق دليل الدواء)',
                            ),
                            style: FilledButton.styleFrom(
                              backgroundColor: _whatsappDark,
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.design_services_rounded, size: 18),
                            label: const Text(
                              'اطلب تصميم تطبيقك',
                              style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w800),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          flex: 2,
                          child: OutlinedButton.icon(
                            onPressed: () => _openWhatsApp(
                              'السلام عليكم، أتواصل معك بخصوص تطبيق دليل الدواء',
                            ),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: isDark
                                  ? const Color(0xFF6EE7B7)
                                  : _whatsappDark,
                              side: BorderSide(
                                color: _whatsappGreen.withValues(alpha: 0.7),
                              ),
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            icon: const Icon(Icons.send_rounded, size: 16),
                            label: const Text(
                              'رسالة سريعة',
                              style: TextStyle(fontSize: 13),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 3. Appearance (Compact Clean Segmented Cards)
              _groupLabel('المظهر', textMuted),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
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
                    const SizedBox(width: 8),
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
                    const SizedBox(width: 8),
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
              const SizedBox(height: 20),

              // 4. Unified Grouped List: Alarms & Smart Photo Reader
              _groupLabel('منبّه الجرعات وقراءة الصور', textMuted),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    _settingsRow(
                      icon: Icons.shield_rounded,
                      iconBg: const Color(0xFF2196F3),
                      title: 'أذونات المنبه وتجربة الرنين',
                      subtitle: 'ضمان الرنين فوق شاشة القفل والعودة كل 5 دقائق',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: () => PermissionsSheet.show(context),
                    ),
                    Divider(height: 1, color: border, indent: 64, endIndent: 16),
                    _settingsRow(
                      icon: Icons.music_note_rounded,
                      iconBg: const Color(0xFF8B5CF6),
                      title: 'صوت المنبه والاهتزاز',
                      subtitle: 'نغمات مدمجة، نغمات الموبايل، أو ملف MP3',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: () => AlarmSoundSheet.show(context),
                    ),
                    Divider(height: 1, color: border, indent: 64, endIndent: 16),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
                      child: Column(
                        children: [
                          Row(
                            children: [
                              _iconBadge(
                                Icons.document_scanner_rounded,
                                const Color(0xFF0EA5E9),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'نموذج قراءة علب الدواء (أوفلاين)',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _ocrReady
                                          ? 'مثبّت وجاهز بدون إنترنت (عربي + إنجليزي)'
                                          : 'غير محمّل بعد (~12.8 MB لمرة واحدة)',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              if (_ocrReady)
                                TextButton(
                                  onPressed: () async {
                                    await OcrService.clearModels();
                                    await _checkOcrState();
                                  },
                                  child: const Text(
                                    'حذف',
                                    style: TextStyle(
                                      color: AppPalette.danger,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                )
                              else
                                FilledButton(
                                  onPressed: _downloadingOcr ? null : _downloadOcrModels,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(12),
                                    ),
                                  ),
                                  child: const Text('تحميل', style: TextStyle(fontSize: 13)),
                                ),
                            ],
                          ),
                          if (_downloadingOcr) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: _ocrProgress > 0 ? _ocrProgress : null,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 5. Updates (Manual Download Only — Never Auto-Downloads!)
              _groupLabel('تحديثات التطبيق', textMuted),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(15),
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
                        _iconBadge(
                          Icons.system_update_rounded,
                          const Color(0xFF10B981),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'الإصدار الحالي ${AppVersion.displayLabel}',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              Text(
                                up.latestVersionChecked != null
                                    ? 'آخر إصدار متاح: v${up.latestVersionChecked}'
                                    : 'التنزيل يدوي بالكامل عند رغبتك فقط',
                                style: TextStyle(fontSize: 12, color: textMuted),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (up.isLatestAlreadyDownloaded && up.readyUpdate != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 9,
                        ),
                        decoration: BoxDecoration(
                          color: AppPalette.pricePillBg,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.check_circle_rounded,
                              color: AppPalette.pricePillText,
                              size: 19,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                'التحديث v${up.readyUpdate!.versionName} محمّل وجاهز للتثبيت في أي وقت',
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
                          fontSize: 12.8,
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
                                    width: 15,
                                    height: 15,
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
                              label: const Text('تثبيت الآن'),
                            ),
                          ),
                        ] else if (available != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: up.downloading ? null : up.downloadOrInstallUpdate,
                              icon: const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                available.formattedSize.isNotEmpty
                                    ? 'تنزيل (${available.formattedSize})'
                                    : 'تنزيل التحديث',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),

              // 6. Sharing & Privacy (Clean Grouped List)
              _groupLabel('المشاركة والخصوصية', textMuted),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    _settingsRow(
                      icon: Icons.share_rounded,
                      iconBg: const Color(0xFF3B82F6),
                      title: 'مشاركة رابط تحميل التطبيق',
                      subtitle: 'أرسل رابط أحدث إصدار لأصدقائك',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: _shareApp,
                      trailing: IconButton(
                        tooltip: 'نسخ الرابط',
                        icon: const Icon(
                          Icons.copy_rounded,
                          size: 19,
                          color: AppPalette.primaryBlue,
                        ),
                        onPressed: () {
                          Clipboard.setData(
                            ClipboardData(text: AppVersion.directDownloadLink),
                          );
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('تم نسخ رابط تحميل التطبيق')),
                          );
                        },
                      ),
                    ),
                    Divider(height: 1, color: border, indent: 64, endIndent: 16),
                    _settingsRow(
                      icon: Icons.policy_rounded,
                      iconBg: const Color(0xFF6366F1),
                      title: 'سياسة الخصوصية ومصادر البيانات',
                      subtitle: 'التطبيق آمن تمامًا وبياناته من مكتبة أدوية مصرية عامة',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: _showPrivacyPolicy,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 7. Subtle Centered Copyright Footer
              Column(
                children: [
                  Divider(color: border, indent: 56, endIndent: 56),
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
            ],
          );
        },
      ),
    );
  }

  Widget _groupLabel(String title, Color muted) {
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: Text(
        title,
        style: TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w800,
          color: muted,
        ),
      ),
    );
  }

  Widget _iconBadge(IconData icon, Color bg) {
    return Container(
      width: 38,
      height: 38,
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(11),
      ),
      child: Icon(icon, color: bg, size: 20),
    );
  }

  Widget _settingsRow({
    required IconData icon,
    required Color iconBg,
    required String title,
    required String subtitle,
    required Color textPrimary,
    required Color textMuted,
    required VoidCallback onTap,
    Widget? trailing,
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        child: Row(
          children: [
            _iconBadge(icon, iconBg),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: FontWeight.w700,
                      color: textPrimary,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: TextStyle(fontSize: 12, color: textMuted),
                  ),
                ],
              ),
            ),
            trailing ?? Icon(Icons.chevron_left_rounded, color: textMuted, size: 21),
          ],
        ),
      ),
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
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
          decoration: BoxDecoration(
            color: selected
                ? AppPalette.primaryBlue.withValues(alpha: 0.16)
                : surfaceAlt,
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
                size: 22,
                color: selected ? AppPalette.primaryBlue : textMuted,
              ),
              const SizedBox(height: 5),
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
