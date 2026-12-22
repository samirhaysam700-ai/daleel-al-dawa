import 'package:flutter/material.dart';

import '../services/app_update_service.dart';
import '../services/app_version.dart';
import '../services/ocr_service.dart';

class SettingsScreen extends StatefulWidget {
  final AppUpdateService updater;

  const SettingsScreen({super.key, required this.updater});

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
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: const Color(0xFF141C27),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Row(
          children: [
            Icon(Icons.verified_user_rounded, color: Color(0xFF14B8A6)),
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
                style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
              ),
              SizedBox(height: 4),
              Text(
                'تطبيق دليل الدواء آمن بالكامل ولا يقوم بأي عملية اختراق أو استغلال لأي ثغرة أمنية في أي موقع أو نظام.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '2. مصدر الأسعار والأصناف',
                style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
              ),
              SizedBox(height: 4),
              Text(
                'جميع الأسعار والأصناف الدوائية المعروضة مأخوذة من مكتبة أدوية مصرية عامة ومحدثة بأحدث الأسعار المتاحة للمساعدة في الاستعلام السريع.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '3. خصوصية بياناتك',
                style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
              ),
              SizedBox(height: 4),
              Text(
                'لا يجمع التطبيق أو يرسل أي بيانات شخصية أو صور خاصة بك إلى أي خادم خارجي. سجل البحث والمفضلة تُحفظ محليًا على جهازك فقط، كما يعمل محرك استخراج النص من الصور محليًا على جهازك.',
                style: TextStyle(height: 1.55),
              ),
              SizedBox(height: 12),
              Text(
                '4. تنبيه طبي',
                style: TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
              ),
              SizedBox(height: 4),
              Text(
                'المعلومات والأسعار لغرض الاستدلال فقط ولا تُغني عن استشارة الطبيب أو الصيدلي المختص.',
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
    return SafeArea(
      child: AnimatedBuilder(
        animation: widget.updater,
        builder: (context, _) {
          final up = widget.updater;
          final available = up.availableUpdate;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              const Text(
                'الإعدادات',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900),
              ),
              const SizedBox(height: 16),

              // Version & In-App Updates Card (ZERO mention of update source!)
              _sectionCard(
                icon: Icons.system_update_rounded,
                title: 'إصدار التطبيق والتحديثات',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text('الإصدار الحالي', style: TextStyle(color: Color(0xFF93A3B8))),
                        Text(
                          AppVersion.displayLabel,
                          style: const TextStyle(fontWeight: FontWeight.w800, color: Color(0xFF5EEAD4)),
                        ),
                      ],
                    ),
                    if (up.latestVersionChecked != null) ...[
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('آخر إصدار متاح', style: TextStyle(color: Color(0xFF93A3B8))),
                          Text(
                            'v${up.latestVersionChecked}',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ],
                      ),
                    ],
                    if (up.statusMessage != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        up.statusMessage!,
                        style: TextStyle(
                          fontSize: 13,
                          color: up.hasUpdate ? const Color(0xFF38BDF8) : const Color(0xFFCBD5E1),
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
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Icon(Icons.refresh_rounded, size: 18),
                            label: const Text('التحقق من التحديث'),
                          ),
                        ),
                        if (available != null) ...[
                          const SizedBox(width: 10),
                          Expanded(
                            child: FilledButton.icon(
                              onPressed: up.downloading ? null : up.downloadAndInstallUpdate,
                              icon: const Icon(Icons.download_rounded, size: 18),
                              label: Text(
                                available.formattedSize.isNotEmpty
                                    ? 'تحديث (${available.formattedSize})'
                                    : 'تحديث الآن',
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Offline OCR Model Status Card
              _sectionCard(
                icon: Icons.document_scanner_rounded,
                title: 'نموذج قراءة النصوص من الصور',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _ocrReady
                          ? 'النموذج مثبّت ويعمل محليًا بدون إنترنت (عربي + إنجليزي).'
                          : 'النموذج غير محمّل بعد (~12.8 MB لمرة واحدة فقط).',
                      style: const TextStyle(fontSize: 13, color: Color(0xFFCBD5E1)),
                    ),
                    if (_downloadingOcr) ...[
                      const SizedBox(height: 10),
                      LinearProgressIndicator(
                        value: _ocrProgress > 0 ? _ocrProgress : null,
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ],
                    const SizedBox(height: 10),
                    if (!_ocrReady)
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: _downloadingOcr ? null : _downloadOcrModels,
                          icon: const Icon(Icons.download_for_offline_rounded, size: 18),
                          label: const Text('تحميل النموذج الآن'),
                        ),
                      )
                    else
                      SizedBox(
                        width: double.infinity,
                        child: OutlinedButton.icon(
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
              const SizedBox(height: 12),

              // Privacy Policy Card
              _sectionCard(
                icon: Icons.verified_user_rounded,
                title: 'سياسة الخصوصية والأمان',
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'التطبيق لا يخترق أو يستغل أي ثغرة أمنية، وجميع الأسعار والأصناف مأخوذة من مكتبة أدوية مصرية عامة بأحدث الأسعار المتاحة.',
                      style: TextStyle(fontSize: 13.5, color: Color(0xFFCBD5E1), height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      child: OutlinedButton.icon(
                        onPressed: _showPrivacyPolicy,
                        icon: const Icon(Icons.policy_rounded, size: 18),
                        label: const Text('قراءة سياسة الخصوصية كاملة'),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              // Developer Credit Card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFF141C27),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFF14B8A6).withValues(alpha: 0.35)),
                ),
                child: const Row(
                  children: [
                    CircleAvatar(
                      radius: 22,
                      backgroundColor: Color(0xFF1C2635),
                      child: Icon(Icons.code_rounded, color: Color(0xFF14B8A6)),
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'مطور المشروع',
                            style: TextStyle(fontSize: 12, color: Color(0xFF93A3B8)),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'سمير هيثم',
                            style: TextStyle(
                              fontSize: 17,
                              fontWeight: FontWeight.w900,
                              color: Colors.white,
                            ),
                          ),
                        ],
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

  Widget _sectionCard({
    required IconData icon,
    required String title,
    required Widget child,
  }) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: const Color(0xFF141C27),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withValues(alpha: 0.07)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: const Color(0xFF14B8A6), size: 20),
              const SizedBox(width: 8),
              Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800)),
            ],
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }
}
