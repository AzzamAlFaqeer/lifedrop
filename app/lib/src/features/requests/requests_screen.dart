import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/models.dart';

final _incomingProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).incomingRequests());
final _outgoingProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).outgoingRequests());

/// Incoming requests (donor side) and outgoing requests (seeker side).
class RequestsScreen extends ConsumerWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('طلبات التواصل'),
          bottom: const TabBar(tabs: [Tab(text: 'الواردة'), Tab(text: 'الصادرة')]),
        ),
        body: const TabBarView(children: [_IncomingTab(), _OutgoingTab()]),
      ),
    );
  }
}

class _IncomingTab extends ConsumerWidget {
  const _IncomingTab();

  Future<void> _act(BuildContext context, WidgetRef ref, ContactRequestItem item, String action) async {
    final api = ref.read(apiClientProvider);
    try {
      if (action == 'accept') {
        final conversationId = await api.acceptRequest(item.id);
        if (context.mounted) context.push('/chat/$conversationId');
      } else if (action == 'decline') {
        await api.declineRequest(item.id);
      } else {
        await api.blockRequester(item.id);
      }
      ref.invalidate(_incomingProvider);
    } on ApiException {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تعذر تنفيذ العملية')));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(_incomingProvider);
    return requests.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
      data: (items) => items.isEmpty
          ? const Center(child: Text('لا طلبات واردة'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final item = items[i];
                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('من ${item.requesterFirstName ?? "مستخدم"}${item.requesterCity != null ? " — ${item.requesterCity}" : ""}'),
                        if (item.caseBloodGroup != null)
                          Text('مرتبط بحالة ${item.caseBloodGroup} ${item.caseUrgency == "critical" ? "حرجة" : "عادية"}'),
                        const SizedBox(height: 8),
                        Text(item.message),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            FilledButton(onPressed: () => _act(context, ref, item, 'accept'), child: const Text('قبول')),
                            const SizedBox(width: 8),
                            TextButton(onPressed: () => _act(context, ref, item, 'decline'), child: const Text('اعتذار')),
                            const Spacer(),
                            IconButton(
                              icon: const Icon(Icons.block),
                              tooltip: 'حظر',
                              onPressed: () => _act(context, ref, item, 'block'),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}

class _OutgoingTab extends ConsumerWidget {
  const _OutgoingTab();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final requests = ref.watch(_outgoingProvider);
    return requests.when(
      loading: () => const Center(child: CircularProgressIndicator()),
      error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
      data: (items) => items.isEmpty
          ? const Center(child: Text('لا طلبات صادرة'))
          : ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: items.length,
              itemBuilder: (context, i) {
                final item = items[i];
                final status = switch (item.status) {
                  'accepted' => 'مقبول',
                  'declined' => 'معتذر',
                  _ => 'معلّق',
                };
                return Card(
                  child: ListTile(
                    title: Text('إلى ${item.donorFirstName ?? "متبرع"}'),
                    subtitle: Text('${item.message}\nالحالة: $status'),
                    isThreeLine: true,
                  ),
                );
              },
            ),
    );
  }
}
