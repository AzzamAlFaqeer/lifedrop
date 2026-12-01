import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../moderation/report_dialog.dart';

final _messagesProvider = FutureProvider.autoDispose
    .family((ref, String conversationId) => ref.watch(apiClientProvider).messages(conversationId));
final _meProvider = FutureProvider.autoDispose((ref) => ref.watch(apiClientProvider).myProfile());

/// Text-only conversation. Phone sharing is an explicit, one-way, irreversible
/// action per side (docs/PRIVACY.md).
class ChatScreen extends ConsumerStatefulWidget {
  const ChatScreen({super.key, required this.conversationId});

  final String conversationId;

  @override
  ConsumerState<ChatScreen> createState() => _ChatScreenState();
}

class _ChatScreenState extends ConsumerState<ChatScreen> {
  final _input = TextEditingController();
  bool _sending = false;

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await ref.read(apiClientProvider).sendMessage(widget.conversationId, text);
      _input.clear();
      ref.invalidate(_messagesProvider(widget.conversationId));
    } on ApiException catch (e) {
      if (mounted) {
        final msg = e.error == 'conversation_closed' ? 'هذه المحادثة مغلقة' : 'تعذر الإرسال';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _sharePhone() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('مشاركة رقمك؟'),
        content: const Text('سيظهر رقم جوالك للطرف الآخر في هذه المحادثة فقط، ولا يمكن التراجع عن المشاركة.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('مشاركة رقمي')),
        ],
      ),
    );
    if (confirmed != true) return;
    await ref.read(apiClientProvider).sharePhone(widget.conversationId);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('تمت مشاركة رقمك')));
  }

  @override
  Widget build(BuildContext context) {
    final messages = ref.watch(_messagesProvider(widget.conversationId));
    final myId = ref.watch(_meProvider).value?.id;
    return Scaffold(
      appBar: AppBar(
        title: const Text('محادثة'),
        actions: [
          IconButton(icon: const Icon(Icons.phone_outlined), tooltip: 'مشاركة رقمي', onPressed: _sharePhone),
          IconButton(
            icon: const Icon(Icons.flag_outlined),
            tooltip: 'إبلاغ',
            onPressed: () => ReportDialog.show(context, conversationId: widget.conversationId),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: messages.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('تعذر التحميل: $e')),
              data: (items) => ListView.builder(
                reverse: true,
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final m = items[items.length - 1 - i];
                  final isMine = myId != null && m.senderId == myId;
                  final scheme = Theme.of(context).colorScheme;
                  return Align(
                    alignment: isMine ? AlignmentDirectional.centerEnd : AlignmentDirectional.centerStart,
                    child: Card(
                      color: isMine ? scheme.primaryContainer : null,
                      child: Padding(padding: const EdgeInsets.all(12), child: Text(m.body)),
                    ),
                  );
                },
              ),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _input,
                      decoration: const InputDecoration(hintText: 'رسالة نصية...'),
                      onSubmitted: (_) => _send(),
                    ),
                  ),
                  IconButton(icon: const Icon(Icons.send), onPressed: _sending ? null : _send),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
