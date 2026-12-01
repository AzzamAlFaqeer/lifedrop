import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

final _reportsProvider = FutureProvider.autoDispose
    .family<List<ReportItem>, String>((ref, status) => ref.watch(apiClientProvider).listReports(status: status));

/// Moderator reports inbox. Only reachable for accounts flagged as
/// moderators by the API; the API enforces it either way.
class ModerationScreen extends ConsumerStatefulWidget {
  const ModerationScreen({super.key});

  @override
  ConsumerState<ModerationScreen> createState() => _ModerationScreenState();
}

class _ModerationScreenState extends ConsumerState<ModerationScreen> {
  String _status = 'open';

  static const _tabs = [('open', 'مفتوحة'), ('resolved', 'محلولة'), ('dismissed', 'مرفوضة')];

  Future<void> _act(ReportItem report, String status) async {
    await ref.read(apiClientProvider).resolveReport(report.id, status);
    ref.invalidate(_reportsProvider(_status));
  }

  @override
  Widget build(BuildContext context) {
    final reports = ref.watch(_reportsProvider(_status));
    return Scaffold(
      appBar: AppBar(title: const Text('بلاغات الإشراف')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(8),
            child: SegmentedButton<String>(
              segments: [for (final t in _tabs) ButtonSegment(value: t.$1, label: Text(t.$2))],
              selected: {_status},
              onSelectionChanged: (s) => setState(() => _status = s.first),
            ),
          ),
          Expanded(
            child: reports.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
              data: (items) => items.isEmpty
                  ? const Center(child: Text('لا توجد بلاغات هنا'))
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      itemBuilder: (context, i) => _ReportCard(
                        report: items[i],
                        onAct: _status == 'open' ? _act : null,
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  const _ReportCard({required this.report, this.onAct});

  final ReportItem report;
  final void Function(ReportItem, String)? onAct;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('بلاغ على ${report.reportedFirstName}${report.reportedCity != null ? ' — ${report.reportedCity}' : ''}',
                style: Theme.of(context).textTheme.titleSmall),
            const SizedBox(height: 4),
            Text(report.reason),
            const SizedBox(height: 4),
            Text(
              [
                'من: ${report.reporterFirstName}',
                if (report.hasCase) 'مرتبط بحالة',
                if (report.hasConversation) 'مرتبط بمحادثة',
              ].join(' · '),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (onAct != null) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  FilledButton.tonal(onPressed: () => onAct!(report, 'resolved'), child: const Text('حل البلاغ')),
                  const SizedBox(width: 8),
                  TextButton(onPressed: () => onAct!(report, 'dismissed'), child: const Text('رفض')),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}
