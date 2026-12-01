import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/blood_groups.dart';
import '../../core/models.dart';
import '../moderation/report_dialog.dart';

final casesProvider = FutureProvider.autoDispose.family<List<CaseItem>, String?>(
  (ref, city) => ref.watch(apiClientProvider).listCases(city: city),
);

/// Urgent cases feed. Lists open cases (optionally filtered by city) and
/// links compatible donors to the request flow.
class CasesScreen extends ConsumerStatefulWidget {
  const CasesScreen({super.key});

  @override
  ConsumerState<CasesScreen> createState() => _CasesScreenState();
}

class _CasesScreenState extends ConsumerState<CasesScreen> {
  final _city = TextEditingController();
  String? _filterCity;

  @override
  Widget build(BuildContext context) {
    final cases = ref.watch(casesProvider(_filterCity));
    return Scaffold(
      appBar: AppBar(
        title: const Text('الحالات المستعجلة'),
        actions: [IconButton(icon: const Icon(Icons.add), onPressed: () => context.push('/cases/new'))],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: TextField(
              controller: _city,
              decoration: InputDecoration(
                labelText: 'تصفية بالمدينة',
                suffixIcon: IconButton(
                  icon: const Icon(Icons.search),
                  onPressed: () => setState(() => _filterCity = _city.text.trim().isEmpty ? null : _city.text.trim()),
                ),
              ),
              onSubmitted: (v) => setState(() => _filterCity = v.trim().isEmpty ? null : v.trim()),
            ),
          ),
          Expanded(
            child: cases.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر تحميل الحالات: $e')),
              data: (items) => items.isEmpty
                  ? const Center(child: Text('لا توجد حالات مفتوحة حالياً'))
                  : RefreshIndicator(
                      onRefresh: () async => ref.invalidate(casesProvider(_filterCity)),
                      child: ListView.builder(
                        padding: const EdgeInsets.all(16),
                        itemCount: items.length,
                        itemBuilder: (context, i) => _CaseCard(item: items[i]),
                      ),
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CaseCard extends ConsumerWidget {
  const _CaseCard({required this.item});

  final CaseItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final me = ref.watch(_myProfileProvider).value;
    final iAmCompatible = me != null && canDonateTo(me.bloodGroup, item.bloodGroup) && me.city == item.city;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(child: Text(item.bloodGroup)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('تحتاج فصيلة ${item.bloodGroup} — ${item.city}', style: theme.textTheme.titleMedium),
                      Text(item.urgency == 'critical' ? 'حرجة' : 'عادية', style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.flag_outlined),
                  tooltip: 'إبلاغ عن الحالة',
                  onPressed: () => ReportDialog.show(context, caseId: item.id),
                ),
              ],
            ),
            if (item.note != null && item.note!.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(item.note!),
            ],
            if (iAmCompatible) ...[
              const SizedBox(height: 8),
              Text('فصيلتك متوافقة مع هذه الحالة', style: TextStyle(color: theme.colorScheme.primary)),
            ],
            const SizedBox(height: 8),
            Text(
              'قرار الأهلية النهائي للمستشفى وحده.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.outline),
            ),
          ],
        ),
      ),
    );
  }
}

final _myProfileProvider = FutureProvider((ref) => ref.watch(apiClientProvider).myProfile());
