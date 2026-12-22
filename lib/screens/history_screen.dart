import 'package:flutter/material.dart';

import '../services/local_storage_service.dart';

class HistoryScreen extends StatelessWidget {
  final LocalStorageService storage;
  final void Function(String query) onSelectQuery;

  const HistoryScreen({
    super.key,
    required this.storage,
    required this.onSelectQuery,
  });

  String _formatDate(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} دقيقة';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} ساعة';
    return '${dt.year}/${dt.month.toString().padLeft(2, '0')}/${dt.day.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: AnimatedBuilder(
        animation: storage,
        builder: (context, _) {
          final items = storage.history;

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'سجل البحث',
                        style: TextStyle(fontSize: 20, fontWeight: FontWeight.w900),
                      ),
                    ),
                    if (items.isNotEmpty)
                      TextButton.icon(
                        onPressed: () async {
                          final ok = await showDialog<bool>(
                            context: context,
                            builder: (ctx) => AlertDialog(
                              title: const Text('مسح سجل البحث'),
                              content: const Text('هل تريد حذف جميع عمليات البحث السابقة؟'),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(ctx, false),
                                  child: const Text('إلغاء'),
                                ),
                                FilledButton(
                                  onPressed: () => Navigator.pop(ctx, true),
                                  child: const Text('مسح'),
                                ),
                              ],
                            ),
                          );
                          if (ok == true) {
                            await storage.clearHistory();
                          }
                        },
                        icon: const Icon(Icons.delete_sweep_rounded, size: 19),
                        label: const Text('مسح الكل'),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, color: Colors.white10),
              Expanded(
                child: items.isEmpty
                    ? const Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.history_rounded, size: 54, color: Color(0xFF475569)),
                            SizedBox(height: 10),
                            Text(
                              'لا توجد عمليات بحث مسجلة بعد',
                              style: TextStyle(color: Color(0xFF93A3B8), fontSize: 15),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.all(12),
                        itemCount: items.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final item = items[i];
                          return Card(
                            color: const Color(0xFF141C27),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(14),
                              side: BorderSide(color: Colors.white.withValues(alpha: 0.06)),
                            ),
                            child: ListTile(
                              onTap: () => onSelectQuery(item.query),
                              leading: CircleAvatar(
                                backgroundColor: const Color(0xFF1C2635),
                                child: Icon(
                                  item.fromPhoto ? Icons.camera_alt_rounded : Icons.history_rounded,
                                  color: item.fromPhoto
                                      ? const Color(0xFF38BDF8)
                                      : const Color(0xFF14B8A6),
                                  size: 20,
                                ),
                              ),
                              title: Text(
                                item.query,
                                style: const TextStyle(fontWeight: FontWeight.w700),
                              ),
                              subtitle: Text(
                                '${item.fromPhoto ? 'بحث بالصورة • ' : ''}${_formatDate(item.timestamp)}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF93A3B8)),
                              ),
                              trailing: IconButton(
                                icon: const Icon(Icons.close_rounded, size: 19, color: Colors.white54),
                                onPressed: () => storage.removeHistoryItem(item.query),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          );
        },
      ),
    );
  }
}
