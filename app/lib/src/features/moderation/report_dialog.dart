import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

/// Shared report dialog: files a report on a user or a case, optionally tied
/// to a conversation. Returns true from Navigator.pop when filed.
class ReportDialog extends ConsumerStatefulWidget {
  const ReportDialog({super.key, this.reportedId, this.caseId, this.conversationId});

  final String? reportedId;
  final String? caseId;
  final String? conversationId;

  static Future<bool?> show(
    BuildContext context, {
    String? reportedId,
    String? caseId,
    String? conversationId,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (_) => ReportDialog(reportedId: reportedId, caseId: caseId, conversationId: conversationId),
    );
  }

  @override
  ConsumerState<ReportDialog> createState() => _ReportDialogState();
}

class _ReportDialogState extends ConsumerState<ReportDialog> {
  final _reason = TextEditingController();
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (_reason.text.trim().length < 3) {
      setState(() => _error = 'اكتب سببًا أوضح');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).fileReport(
            reportedId: widget.reportedId,
            caseId: widget.caseId,
            conversationId: widget.conversationId,
            reason: _reason.text.trim(),
          );
      if (mounted) Navigator.pop(context, true);
    } on ApiException {
      setState(() => _error = 'تعذر إرسال البلاغ');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('إرسال بلاغ'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('يصل البلاغ لفريق الإشراف دون معلومات إضافية عنك للطرف الآخر.'),
          const SizedBox(height: 12),
          TextField(
            controller: _reason,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(labelText: 'سبب البلاغ'),
          ),
          if (_error != null) Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('إلغاء')),
        FilledButton(onPressed: _busy ? null : _submit, child: const Text('إرسال')),
      ],
    );
  }
}
