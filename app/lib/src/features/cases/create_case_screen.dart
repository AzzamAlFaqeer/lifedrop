import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/blood_groups.dart';

class CreateCaseScreen extends ConsumerStatefulWidget {
  const CreateCaseScreen({super.key});

  @override
  ConsumerState<CreateCaseScreen> createState() => _CreateCaseScreenState();
}

class _CreateCaseScreenState extends ConsumerState<CreateCaseScreen> {
  final _formKey = GlobalKey<FormState>();
  final _city = TextEditingController();
  final _note = TextEditingController();
  String? _bloodGroup;
  String _urgency = 'critical';
  bool _busy = false;

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).createCase(
            bloodGroup: _bloodGroup!,
            city: _city.text.trim(),
            urgency: _urgency,
            note: _note.text.trim(),
          );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('نُشرت الحالة')));
        context.pop();
      }
    } on ApiException catch (e) {
      if (mounted) {
        setState(() => _busy = false);
        final text = e.error == 'daily_case_cap' ? 'بلغت الحد اليومي للحالات المنشورة' : 'تعذر نشر الحالة، حاول لاحقاً';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('حالة جديدة')),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.all(24),
          children: [
            DropdownButtonFormField<String>(
              initialValue: _bloodGroup,
              decoration: const InputDecoration(labelText: 'الفصيلة المطلوبة'),
              items: [for (final g in kBloodGroups) DropdownMenuItem(value: g, child: Text(g))],
              onChanged: (v) => setState(() => _bloodGroup = v),
              validator: (v) => v == null ? 'اختر الفصيلة' : null,
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _city,
              decoration: const InputDecoration(labelText: 'المدينة'),
              validator: (v) => (v == null || v.trim().length < 2) ? 'أدخل المدينة' : null,
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'critical', label: Text('حرجة')),
                ButtonSegment(value: 'normal', label: Text('عادية')),
              ],
              selected: {_urgency},
              onSelectionChanged: (s) => setState(() => _urgency = s.first),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _note,
              maxLines: 3,
              maxLength: 500,
              decoration: const InputDecoration(
                labelText: 'ملاحظة (اختياري)',
                hintText: 'تظهر داخل التطبيق فقط، ولا تُرسل في الإشعارات',
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'سيصل إشعار عام للمتبرعين المتوافقين في المدينة دون ذكر أي تفاصيل طبية، وتُغلق الحالة تلقائياً بعد 48 ساعة.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 24),
            FilledButton(
              onPressed: _busy ? null : _submit,
              child: _busy ? const CircularProgressIndicator() : const Text('نشر الحالة'),
            ),
          ],
        ),
      ),
    );
  }
}
