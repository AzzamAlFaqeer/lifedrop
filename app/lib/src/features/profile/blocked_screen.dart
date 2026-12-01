import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

final blockedProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).blockedUsers());

/// People the user has blocked, with a way to undo it. Only first names are shown.
class BlockedScreen extends ConsumerWidget {
  const BlockedScreen({super.key});

  Future<void> _unblock(BuildContext context, WidgetRef ref, BlockedUser user) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('فك الحظر عن ${user.firstName}؟'),
        content: const Text('سيستطيع إرسال طلب تواصل جديد لك. المحادثات التي أُغلقت بالحظر لا تُفتح من جديد.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('فك الحظر')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await ref.read(apiClientProvider).unblock(user.userId);
      ref.invalidate(blockedProvider);
    } on ApiException {
      if (context.mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر فك الحظر')));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final blocked = ref.watch(blockedProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('المحظورون')),
      body: blocked.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('تعذر التحميل'),
            TextButton(onPressed: () => ref.invalidate(blockedProvider), child: const Text('إعادة المحاولة')),
          ]),
        ),
        data: (list) => list.isEmpty
            ? const Center(child: Text('لم تحظر أحدًا'))
            : ListView(children: [
                for (final u in list)
                  ListTile(
                    leading: const Icon(Icons.person_off_outlined),
                    title: Text(u.firstName),
                    trailing: TextButton(onPressed: () => _unblock(context, ref, u), child: const Text('فك الحظر')),
                  ),
              ]),
      ),
    );
  }
}
