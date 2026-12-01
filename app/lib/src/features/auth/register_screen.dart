import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/api_client.dart';
import '../../core/blood_groups.dart';
import '../../core/push_service.dart';
import '../../core/router.dart';

class RegisterScreen extends ConsumerStatefulWidget {
  const RegisterScreen({super.key});

  @override
  ConsumerState<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends ConsumerState<RegisterScreen> {
  final _formKey = GlobalKey<FormState>();
  final _phone = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  final _city = TextEditingController();
  String? _bloodGroup;
  bool _busy = false;
  String? _error;

  Future<void> _submit() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(apiClientProvider).register(
            phone: _phone.text.trim(),
            password: _password.text,
            displayName: _name.text.trim(),
            bloodGroup: _bloodGroup!,
            city: _city.text.trim(),
          );
      unawaited(PushService.setup(ref.read(apiClientProvider)));
      ref.invalidate(sessionProvider);
      await ref.read(sessionProvider.future);
      if (mounted) context.go('/cases');
    } on ApiException catch (e) {
      setState(() => _error = e.error == 'phone_taken' ? 'هذا الرقم مسجل بالفعل' : 'تعذر إنشاء الحساب، حاول لاحقاً');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('إنشاء حساب')),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              TextFormField(
                controller: _name,
                decoration: const InputDecoration(labelText: 'الاسم', hintText: 'يظهر الاسم الأول فقط للآخرين'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'أدخل اسمك' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _phone,
                keyboardType: TextInputType.phone,
                decoration: const InputDecoration(labelText: 'رقم الجوال', hintText: '05xxxxxxxx'),
                validator: (v) => (v == null || v.trim().length < 8) ? 'أدخل رقم جوال صحيح' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                obscureText: true,
                decoration: const InputDecoration(labelText: 'كلمة المرور', hintText: '8 أحرف على الأقل'),
                validator: (v) => (v == null || v.length < 8) ? '8 أحرف على الأقل' : null,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: _bloodGroup,
                decoration: const InputDecoration(labelText: 'فصيلة الدم'),
                items: [for (final g in kBloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                onChanged: (v) => setState(() => _bloodGroup = v),
                validator: (v) => v == null ? 'اختر فصيلتك' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _city,
                decoration: const InputDecoration(labelText: 'المدينة'),
                validator: (v) => (v == null || v.trim().length < 2) ? 'أدخل مدينتك' : null,
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'بالتسجيل أنت توافق على: عدم عرض رقمك لأي مستخدم إلا بقرار صريح منك، وأن التواصل يكون داخل التطبيق أولاً، وأن قرار أهلية التبرع للمستشفى وحده.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ),
              if (_error != null) ...[
                const SizedBox(height: 12),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                onPressed: _busy ? null : _submit,
                child: _busy ? const CircularProgressIndicator() : const Text('إنشاء الحساب'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
