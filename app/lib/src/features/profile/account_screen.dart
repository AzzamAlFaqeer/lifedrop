import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/router.dart';

String accountErrorMessage(ApiException e) {
  switch (e.error) {
    case 'wrong_password':
      return 'كلمة المرور الحالية غير صحيحة';
    case 'same_password':
      return 'كلمة المرور الجديدة يجب أن تختلف عن الحالية';
    case 'rate_limited':
      return 'محاولات كثيرة، حاول لاحقًا';
    case 'network_error':
      return 'تعذر الاتصال بالخادم';
    default:
      return 'تعذر تنفيذ الطلب';
  }
}

/// Password change and permanent account deletion. Both ask for the current
/// password; deletion also needs an explicit confirmation dialog.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  final _formKey = GlobalKey<FormState>();
  final _current = TextEditingController();
  final _next = TextEditingController();
  final _confirm = TextEditingController();
  bool _busy = false;

  void _snack(String text) => ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));

  Future<void> _change() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).changePassword(current: _current.text, next: _next.text);
      _current.clear();
      _next.clear();
      _confirm.clear();
      _snack('تم تغيير كلمة المرور وسُجّل خروجك من الأجهزة الأخرى');
    } on ApiException catch (e) {
      _snack(accountErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete() async {
    final password = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('حذف الحساب نهائيًا؟'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('يُحذف ملفك وإعداداتك ومحادثاتك وطلباتك وحالاتك وسجل تبرعاتك ولا يمكن التراجع.'),
          const SizedBox(height: 12),
          TextField(
            controller: password,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'كلمة المرور للتأكيد'),
          ),
        ]),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('إلغاء')),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Theme.of(ctx).colorScheme.error),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('حذف نهائي'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (password.text.isEmpty) {
      _snack('أدخل كلمة المرور للتأكيد');
      return;
    }
    setState(() => _busy = true);
    try {
      await ref.read(apiClientProvider).deleteAccount(password: password.text);
      ref.invalidate(sessionProvider);
      if (mounted) context.go('/onboarding');
    } on ApiException catch (e) {
      _snack(accountErrorMessage(e));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('الحساب والأمان')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Form(
            key: _formKey,
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text('تغيير كلمة المرور', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 12),
              TextFormField(
                controller: _current,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور الحالية'),
                validator: (v) => (v == null || v.isEmpty) ? 'أدخل كلمة المرور الحالية' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _next,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور الجديدة', hintText: '8 أحرف على الأقل'),
                validator: (v) => (v == null || v.length < 8) ? '8 أحرف على الأقل' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _confirm,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'تأكيد كلمة المرور الجديدة'),
                validator: (v) => v != _next.text ? 'غير مطابقة' : null,
              ),
              const SizedBox(height: 16),
              FilledButton(onPressed: _busy ? null : _change, child: const Text('تغيير كلمة المرور')),
            ]),
          ),
          const Divider(height: 48),
          Text('حذف الحساب', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
          const Text('حذف دائم لكل بياناتك من الخادم.'),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
            onPressed: _busy ? null : _delete,
            icon: const Icon(Icons.delete_forever_outlined),
            label: const Text('حذف حسابي'),
          ),
        ],
      ),
    );
  }
}
