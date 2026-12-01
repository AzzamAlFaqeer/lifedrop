import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';
import '../../core/router.dart';

final _profileProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).myProfile());

/// Profile and consent settings: availability, written note, contact hours,
/// critical alerts. Saving is immediate and explicit.
class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final profile = ref.watch(_profileProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('حسابي'),
        actions: [
          IconButton(
            icon: const Icon(Icons.logout),
            onPressed: () async {
              await ref.read(apiClientProvider).logout();
              ref.invalidate(sessionProvider);
              if (context.mounted) context.go('/onboarding');
            },
          ),
        ],
      ),
      body: profile.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
        data: (p) => _ProfileForm(profile: p),
      ),
    );
  }
}

class _ProfileForm extends ConsumerStatefulWidget {
  const _ProfileForm({required this.profile});

  final DonorProfile profile;

  @override
  ConsumerState<_ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends ConsumerState<_ProfileForm> {
  late bool _available = widget.profile.isAvailable;
  late bool _urgentAnytime = widget.profile.urgentAnytime;
  late final _note = TextEditingController(text: widget.profile.availabilityNote);
  late final _lastDonation = TextEditingController(text: widget.profile.lastDonationOn);
  late final _reminderDays = TextEditingController(text: widget.profile.reminderIntervalDays?.toString() ?? '');
  bool _busy = false;

  Future<void> _save() async {
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).updateConsent({
        'is_available': _available,
        'urgent_anytime': _urgentAnytime,
        'availability_note': _note.text.trim(),
        if (_lastDonation.text.trim().isNotEmpty) 'last_donation_on': _lastDonation.text.trim(),
        'reminder_interval_days': int.tryParse(_reminderDays.text.trim()),
      });
      ref.invalidate(_profileProvider);
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('حُفظت الإعدادات')));
    } on ApiException {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر الحفظ')));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.profile;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        ListTile(title: Text(p.displayName), subtitle: Text('${p.bloodGroup} — ${p.city}')),
        ListTile(
          leading: const Icon(Icons.bloodtype_outlined),
          title: const Text('سجل التبرعات والشارات'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => context.push('/profile/donations'),
        ),
        ListTile(
          leading: const Icon(Icons.block),
          title: const Text('المحظورون'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => context.push('/profile/blocked'),
        ),
        ListTile(
          leading: const Icon(Icons.lock_outline),
          title: const Text('كلمة المرور وحذف الحساب'),
          trailing: const Icon(Icons.chevron_left),
          onTap: () => context.push('/profile/account'),
        ),
        if (p.isModerator)
          ListTile(
            leading: const Icon(Icons.shield_outlined),
            title: const Text('بلاغات الإشراف'),
            trailing: const Icon(Icons.chevron_left),
            onTap: () => context.push('/moderation'),
          ),
        const Divider(),
        SwitchListTile(
          title: const Text('متاح للتبرع'),
          subtitle: const Text('عند الإيقاف لا تظهر في البحث ولا تصلك إشعارات الحالات'),
          value: _available,
          onChanged: (v) => setState(() => _available = v),
        ),
        SwitchListTile(
          title: const Text('تنبيهات الحالات الحرجة في أي وقت'),
          subtitle: const Text('خارج ساعات التواصل التي تحددها'),
          value: _urgentAnytime,
          onChanged: (v) => setState(() => _urgentAnytime = v),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _note,
          maxLines: 2,
          maxLength: 200,
          decoration: const InputDecoration(
            labelText: 'ملاحظة التوفر (تظهر في نتائج البحث)',
            hintText: 'مثال: متاح عادة بعد المغرب',
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _lastDonation,
          decoration: const InputDecoration(labelText: 'تاريخ آخر تبرع (اختياري)', hintText: 'YYYY-MM-DD'),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _reminderDays,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'تذكير شخصي كل (أيام، اختياري)',
            hintText: 'مثال: 90',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'ملاحظة التوفر والتاريخ اللذان تكتبهما بنفسك بديل عن حساب أهلية آلي؛ قرار الأهلية للمستشفى وحده.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _busy ? null : _save,
          child: _busy ? const CircularProgressIndicator() : const Text('حفظ'),
        ),
      ],
    );
  }
}
