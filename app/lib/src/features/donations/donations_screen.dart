import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

final _donationsProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).listDonations());
final _badgesProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).badges());
final _reminderProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).reminder());

/// Self-reported donation log, personal reminder and badges. The log is a
/// personal record only; it never feeds a medical eligibility judgement.
class DonationsScreen extends ConsumerWidget {
  const DonationsScreen({super.key});

  void _refresh(WidgetRef ref) {
    ref.invalidate(_donationsProvider);
    ref.invalidate(_badgesProvider);
    ref.invalidate(_reminderProvider);
  }

  Future<void> _addDonation(BuildContext context, WidgetRef ref) async {
    final saved = await showDialog<bool>(context: context, builder: (_) => const _DonationDialog());
    if (saved == true) _refresh(ref);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reminder = ref.watch(_reminderProvider);
    final badges = ref.watch(_badgesProvider);
    final donations = ref.watch(_donationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('سجل التبرعات')),
      floatingActionButton: FloatingActionButton(
        onPressed: () => _addDonation(context, ref),
        child: const Icon(Icons.add),
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          reminder.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (info) => info.enabled ? _ReminderCard(info: info) : const SizedBox.shrink(),
          ),
          badges.when(
            loading: () => const SizedBox.shrink(),
            error: (_, __) => const SizedBox.shrink(),
            data: (info) => _BadgesSection(info: info),
          ),
          const SizedBox(height: 8),
          donations.when(
            loading: () => const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator())),
            error: (e, _) => Text('تعذر التحميل: $e'),
            data: (items) => items.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: Text('لم تسجل أي تبرع بعد')),
                  )
                : Column(children: [for (final d in items) _DonationTile(donation: d, onChanged: () => _refresh(ref))]),
          ),
          const SizedBox(height: 12),
          Text(
            'هذا سجل شخصي تكتبه بنفسك. لا يُستخدم لحساب أهلية طبية؛ قرار الأهلية للمستشفى وحده.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ReminderCard extends StatelessWidget {
  const _ReminderCard({required this.info});

  final ReminderInfo info;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final message = info.due
        ? 'حان موعد تذكيرك الشخصي بالتبرع (كل ${info.intervalDays} يومًا). تذكير شخصي، وليس تقييمًا طبيًا.'
        : 'تذكيرك الشخصي القادم: ${info.nextOn} (بعد ${info.daysLeft} يومًا).';
    return Card(
      color: info.due ? scheme.errorContainer : scheme.surfaceContainerHighest,
      child: ListTile(
        leading: Icon(Icons.notifications_outlined, color: info.due ? scheme.onErrorContainer : null),
        title: Text(info.due ? 'تذكير مستحق' : 'التذكير القادم'),
        subtitle: Text(message),
      ),
    );
  }
}

class _BadgesSection extends StatelessWidget {
  const _BadgesSection({required this.info});

  final BadgesInfo info;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('شاراتك (${info.donationCount} تبرعات مسجلة)', style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final badge in info.catalog)
              Tooltip(
                message: badge.description,
                child: Chip(
                  avatar: Icon(
                    info.earnedKeys.contains(badge.key) ? Icons.emoji_events : Icons.emoji_events_outlined,
                    size: 18,
                  ),
                  label: Text(badge.name),
                  backgroundColor:
                      info.earnedKeys.contains(badge.key) ? Theme.of(context).colorScheme.primaryContainer : null,
                ),
              ),
          ],
        ),
        if (info.nextMilestoneKey != null)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text('التالي: ${info.nextRemaining} تبرعات إضافية للشارة القادمة', style: Theme.of(context).textTheme.bodySmall),
          ),
      ],
    );
  }
}

class _DonationTile extends ConsumerWidget {
  const _DonationTile({required this.donation, required this.onChanged});

  final Donation donation;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.bloodtype),
        title: Text(donation.kindLabel),
        subtitle: Text([donation.donatedOn, if (donation.note != null) donation.note!].join(' — ')),
        trailing: IconButton(
          icon: const Icon(Icons.delete_outline),
          tooltip: 'حذف السجل',
          onPressed: () async {
            await ref.read(apiClientProvider).deleteDonation(donation.id);
            onChanged();
          },
        ),
      ),
    );
  }
}

class _DonationDialog extends ConsumerStatefulWidget {
  const _DonationDialog();

  @override
  ConsumerState<_DonationDialog> createState() => _DonationDialogState();
}

class _DonationDialogState extends ConsumerState<_DonationDialog> {
  final _date = TextEditingController();
  final _note = TextEditingController();
  String _kind = 'whole_blood';
  bool _busy = false;
  String? _error;

  Future<void> _save() async {
    final date = _date.text.trim();
    if (!RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(date)) {
      setState(() => _error = 'اكتب التاريخ بصيغة YYYY-MM-DD');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).addDonation(donatedOn: date, kind: _kind, note: _note.text.trim());
      if (mounted) Navigator.pop(context, true);
    } on ApiException catch (e) {
      setState(() => _error = e.error == 'future_date' ? 'لا يمكن أن يكون التاريخ في المستقبل' : 'تعذر الحفظ');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('تسجيل تبرع'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: _date,
            decoration: const InputDecoration(labelText: 'تاريخ التبرع', hintText: 'YYYY-MM-DD'),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _kind,
            decoration: const InputDecoration(labelText: 'نوع التبرع'),
            items: const [
              DropdownMenuItem(value: 'whole_blood', child: Text('دم كامل')),
              DropdownMenuItem(value: 'plasma', child: Text('بلازما')),
              DropdownMenuItem(value: 'platelets', child: Text('صفائح دموية')),
            ],
            onChanged: (v) => setState(() => _kind = v ?? 'whole_blood'),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _note,
            maxLength: 140,
            decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)', hintText: 'مثال: مستشفى الملك فهد'),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: _busy ? null : _save, child: const Text('حفظ')),
      ],
    );
  }
}
