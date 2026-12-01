import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';

final conversationsProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).conversations());

class ConversationsScreen extends ConsumerWidget {
  const ConversationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final conversations = ref.watch(conversationsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('المحادثات')),
      body: conversations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
        data: (items) => items.isEmpty
            ? const Center(child: Text('لا محادثات بعد'))
            : RefreshIndicator(
                onRefresh: () async => ref.invalidate(conversationsProvider),
                child: ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: items.length,
                  itemBuilder: (context, i) {
                    final c = items[i];
                    return Card(
                      child: ListTile(
                        leading: CircleAvatar(child: Text(c.otherFirstName.characters.first)),
                        title: Text(c.otherFirstName),
                        subtitle: Text(c.lastMessage ?? (c.status == 'closed' ? 'محادثة مغلقة' : 'ابدأ المحادثة')),
                        trailing: c.otherPhone != null ? const Icon(Icons.phone_enabled, size: 18) : null,
                        onTap: () => context.push('/chat/${c.id}'),
                      ),
                    );
                  },
                ),
              ),
      ),
    );
  }
}
