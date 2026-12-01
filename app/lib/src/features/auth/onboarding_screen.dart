import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

/// First-run explanation of the consent model. Skippable; reachable again
/// from the profile screen.
class OnboardingScreen extends StatelessWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Icon(Icons.bloodtype, size: 72, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('قطرة حياة', style: theme.textTheme.headlineMedium, textAlign: TextAlign.center),
              const SizedBox(height: 24),
              const _Point(icon: Icons.lock_outline, text: 'رقمك لا يظهر لأحد في البحث، أبداً.'),
              const _Point(icon: Icons.chat_bubble_outline, text: 'التواصل يبدأ داخل التطبيق نصياً فقط.'),
              const _Point(icon: Icons.phone_outlined, text: 'مشاركة رقمك قرارك أنت، صراحةً، في كل محادثة.'),
              const _Point(icon: Icons.medical_services_outlined, text: 'قرار الأهلية للتبرع للمستشفى وحده، التطبيق يسهّل التواصل فقط.'),
              const Spacer(),
              FilledButton(onPressed: () => context.go('/register'), child: const Text('إنشاء حساب')),
              const SizedBox(height: 8),
              TextButton(onPressed: () => context.go('/login'), child: const Text('لدي حساب بالفعل')),
            ],
          ),
        ),
      ),
    );
  }
}

class _Point extends StatelessWidget {
  const _Point({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 20),
          const SizedBox(width: 12),
          Expanded(child: Text(text, style: Theme.of(context).textTheme.bodyLarge)),
        ],
      ),
    );
  }
}
