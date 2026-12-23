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
  static const String _whatsappPhoneIntl = '20106944711';
  static const Color _whatsappGreen = Color(0xFF25D366);
  static const Color _whatsappDark = Color(0xFF128C7E);

  bool _ocrReady = false;
  bool _downloadingOcr = false;
  double _ocrProgress = 0;
  bool _sharingApk = false;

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

  Future<void> _openWhatsApp() async {
    const message =
        'السلام عليكم، أتواصل معك من تطبيق دليل الدواء (استفسار / طلب تصميم وبرمجة تطبيق)';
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

  /// Shares the actual installed APK file (with app description & link).
  Future<void> _shareAppApk() async {
    if (_sharingApk) return;
    setState(() => _sharingApk = true);
    try {
      final fileName = 'daleel-al-dawa-${AppVersion.displayLabel}.apk';
      final apkPath = await _platformChannel.invokeMethod<String>(
        'prepareShareApk',
        {'fileName': fileName},
      );
      final caption =
          'تطبيق دليل الدواء (${AppVersion.displayLabel}) — البحث في الأدوية المصرية والبدائل ومنبّه الجرعات الذكي.\nرابط التحميل المباشر:\n${AppVersion.directDownloadLink}';
      if (apkPath != null && apkPath.isNotEmpty) {
        await Share.shareXFiles(
          [
            XFile(
              apkPath,
              mimeType: 'application/vnd.android.package-archive',
              name: fileName,
            ),
          ],
          text: caption,
          subject: 'تطبيق دليل الدواء',
        );
      } else {
        await Share.share(caption, subject: 'تطبيق دليل الدواء');
      }
    } catch (_) {
      await Share.share(
        'حمّل تطبيق دليل الدواء (${AppVersion.displayLabel}):\n${AppVersion.directDownloadLink}',
        subject: 'تطبيق دليل الدواء',
      );
    } finally {
      if (mounted) setState(() => _sharingApk = false);
    }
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
    final border = isDark ? AppPalette.darkBorder : AppPalette.lightBorder;
    final textPrimary = isDark ? AppPalette.darkText : AppPalette.lightText;
    final textMuted = isDark ? AppPalette.darkMuted : AppPalette.lightMuted;

    return SafeArea(
      child: AnimatedBuilder(
        animation: Listenable.merge([widget.updater, widget.themeService]),
        builder: (context, _) {
          final up = widget.updater;
          final available = up.availableUpdate;

          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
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

              // 1. Compact App Identity Card with THE SINGLE Top Share APK Button
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: AppPalette.heroGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(
                      color: AppPalette.primaryDark.withValues(alpha: 0.25),
                      blurRadius: 14,
                      offset: const Offset(0, 5),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      width: 52,
                      height: 52,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.35),
                          width: 1.4,
                        ),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Image.asset(
                        'assets/images/app_logo.png',
                        fit: BoxFit.cover,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              const Text(
                                'دليل الدواء',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w800,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.2),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  AppVersion.displayLabel,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            'الأدوية المصرية والبدائل ومنبّه الجرعات',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              color: Colors.white.withValues(alpha: 0.85),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    // Single Top Share Button -> shares the actual APK file!
                    Material(
                      color: Colors.white.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(13),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(13),
                        onTap: _sharingApk ? null : _shareAppApk,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 11,
                            vertical: 9,
                          ),
                          child: _sharingApk
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      Icons.share_rounded,
                                      size: 18,
                                      color: Colors.white,
                                    ),
                                    SizedBox(width: 5),
                                    Text(
                                      'مشاركة',
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w800,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ],
                                ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 2. General & Preferences (Unified Clean iOS-style Grouped Card)
              _groupLabel('عام والتفضيلات', textMuted),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    // Simple, compact Dark Mode toggle switch!
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          _iconBadge(
                            isDark
                                ? Icons.dark_mode_rounded
                                : Icons.wb_sunny_rounded,
                            isDark
                                ? const Color(0xFF6366F1)
                                : const Color(0xFFF59E0B),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'الوضع الداكن',
                              style: TextStyle(
                                fontSize: 14.5,
                                fontWeight: FontWeight.w700,
                                color: textPrimary,
                              ),
                            ),
                          ),
                          Switch.adaptive(
                            value: isDark,
                            activeColor: AppPalette.primaryBlue,
                            onChanged: (dark) => widget.themeService.setMode(
                              dark ? ThemeMode.dark : ThemeMode.light,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Divider(height: 1, color: border, indent: 62, endIndent: 14),
                    _settingsRow(
                      icon: Icons.shield_rounded,
                      iconBg: const Color(0xFF2196F3),
                      title: 'أذونات المنبه وتجربة الرنين',
                      subtitle: 'ضمان الرنين فوق شاشة القفل والعودة كل 5 دقائق',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: () => PermissionsSheet.show(context),
                    ),
                    Divider(height: 1, color: border, indent: 62, endIndent: 14),
                    _settingsRow(
                      icon: Icons.music_note_rounded,
                      iconBg: const Color(0xFF8B5CF6),
                      title: 'صوت المنبه والاهتزاز',
                      subtitle: 'نغمات مدمجة، نغمات الموبايل، أو ملف MP3',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: () => AlarmSoundSheet.show(context),
                    ),
                    Divider(height: 1, color: border, indent: 62, endIndent: 14),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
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
                                      'قراءة علب الدواء (أوفلاين)',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      _ocrReady
                                          ? 'مثبّت وجاهز بدون إنترنت'
                                          : 'غير محمّل بعد (~12.8 MB)',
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
                                  onPressed: _downloadingOcr
                                      ? null
                                      : _downloadOcrModels,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 7,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                  ),
                                  child: const Text(
                                    'تحميل',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                ),
                            ],
                          ),
                          if (_downloadingOcr) ...[
                            const SizedBox(height: 8),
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
              const SizedBox(height: 18),

              // 3. Updates & Privacy (Unified Clean Grouped Card)
              _groupLabel('التطبيق والخصوصية', textMuted),
              const SizedBox(height: 8),
              Container(
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: border),
                ),
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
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
                                      'التحديثات (${AppVersion.displayLabel})',
                                      style: TextStyle(
                                        fontSize: 14.5,
                                        fontWeight: FontWeight.w700,
                                        color: textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      up.isLatestAlreadyDownloaded &&
                                              up.readyUpdate != null
                                          ? 'الإصدار v${up.readyUpdate!.versionName} جاهز للتثبيت'
                                          : (up.statusMessage ??
                                              (up.latestVersionChecked != null
                                                  ? 'آخر إصدار: v${up.latestVersionChecked}'
                                                  : 'اضغط للتحقق من وجود تحديث')),
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: up.hasUpdate
                                            ? AppPalette.primaryBlue
                                            : textMuted,
                                        fontWeight: up.hasUpdate
                                            ? FontWeight.w600
                                            : FontWeight.w400,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (up.isLatestAlreadyDownloaded &&
                                  up.readyUpdate != null)
                                FilledButton(
                                  onPressed: up.installing
                                      ? null
                                      : up.installReadyUpdate,
                                  style: FilledButton.styleFrom(
                                    backgroundColor: const Color(0xFF1B8A5A),
                                    foregroundColor: Colors.white,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 13,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                  ),
                                  child: const Text(
                                    'تثبيت',
                                    style: TextStyle(fontSize: 12.5),
                                  ),
                                )
                              else if (available != null && !up.downloading)
                                FilledButton(
                                  onPressed: up.downloadOrInstallUpdate,
                                  style: FilledButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                  ),
                                  child: Text(
                                    available.formattedSize.isNotEmpty
                                        ? 'تنزيل (${available.formattedSize})'
                                        : 'تنزيل',
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                )
                              else
                                OutlinedButton(
                                  onPressed: (up.checking || up.downloading)
                                      ? null
                                      : () => up.checkForUpdates(manual: true),
                                  style: OutlinedButton.styleFrom(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(11),
                                    ),
                                  ),
                                  child: up.checking
                                      ? const SizedBox(
                                          width: 15,
                                          height: 15,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Text(
                                          'تحقق',
                                          style: TextStyle(fontSize: 12.5),
                                        ),
                                ),
                            ],
                          ),
                          if (up.downloading) ...[
                            const SizedBox(height: 10),
                            LinearProgressIndicator(
                              value: up.downloadProgress > 0
                                  ? up.downloadProgress
                                  : null,
                              borderRadius: BorderRadius.circular(6),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Divider(height: 1, color: border, indent: 62, endIndent: 14),
                    _settingsRow(
                      icon: Icons.policy_rounded,
                      iconBg: const Color(0xFF6366F1),
                      title: 'سياسة الخصوصية ومصادر البيانات',
                      subtitle: 'التطبيق آمن وبياناته من مكتبة أدوية مصرية عامة',
                      textPrimary: textPrimary,
                      textMuted: textMuted,
                      onTap: _showPrivacyPolicy,
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),

              // 4. Contact Us & Custom App Dev (Clean Compact Card, ONE WhatsApp Button!)
              _groupLabel('تواصل معنا', textMuted),
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: surface,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: _whatsappGreen.withValues(alpha: isDark ? 0.35 : 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_whatsappGreen, _whatsappDark],
                              begin: Alignment.topRight,
                              end: Alignment.bottomLeft,
                            ),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Icon(
                            Icons.chat_rounded,
                            color: Colors.white,
                            size: 21,
                          ),
                        ),
                        const SizedBox(width: 11),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'تطوير وبرمجة التطبيقات',
                                style: TextStyle(
                                  fontSize: 14.5,
                                  fontWeight: FontWeight.w800,
                                  color: textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Directionality(
                                textDirection: TextDirection.ltr,
                                child: Text(
                                  _whatsappPhoneDisplay,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w700,
                                    color: isDark
                                        ? const Color(0xFF6EE7B7)
                                        : _whatsappDark,
                                  ),
                                ),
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
                                content: Text('تم نسخ الرقم $_whatsappPhoneDisplay'),
                              ),
                            );
                          },
                          icon: Icon(Icons.copy_rounded, size: 18, color: textMuted),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'متاح طلب تصميم وبرمجة أي تطبيق بأي فكرة باحترافية عالية (أندرويد / آيفون / ويب).',
                      style: TextStyle(
                        fontSize: 12.5,
                        color: textMuted,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 11),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: _openWhatsApp,
                        style: FilledButton.styleFrom(
                          backgroundColor: _whatsappDark,
                          foregroundColor: Colors.white,
                          padding: const EdgeInsets.symmetric(vertical: 11),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(13),
                          ),
                        ),
                        icon: const Icon(Icons.chat_bubble_rounded, size: 18),
                        label: const Text(
                          'تواصل عبر واتساب',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 22),

              // 5. Centered Copyright Footer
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
          fontSize: 12.5,
          fontWeight: FontWeight.w800,
          color: muted,
        ),
      ),
    );
  }

  Widget _iconBadge(IconData icon, Color bg) {
    return Container(
      width: 36,
      height: 36,
      decoration: BoxDecoration(
        color: bg.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Icon(icon, color: bg, size: 19),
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
  }) {
    return InkWell(
      borderRadius: BorderRadius.circular(18),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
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
            Icon(Icons.chevron_left_rounded, color: textMuted, size: 20),
          ],
        ),
      ),
    );
  }
}
