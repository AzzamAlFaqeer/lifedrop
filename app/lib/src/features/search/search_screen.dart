import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/blood_groups.dart';
import '../../core/models.dart';

/// Donor search. Results never expose phone numbers; contact starts with an
/// in-app request (docs/PRIVACY.md).
class SearchScreen extends ConsumerStatefulWidget {
  const SearchScreen({super.key});

  @override
  ConsumerState<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends ConsumerState<SearchScreen> {
  final _city = TextEditingController();
  String? _bloodGroup;
  bool _compatible = true;
  AsyncValue<List<DonorSummary>> _results = const AsyncData([]);

  Future<void> _search() async {
    setState(() => _results = const AsyncLoading());
    try {
      final donors = await ref
          .read(apiClientProvider)
          .searchDonors(bloodGroup: _bloodGroup, city: _city.text.trim().isEmpty ? null : _city.text.trim(), compatible: _compatible);
      setState(() => _results = AsyncData(donors));
    } catch (e, st) {
      setState(() => _results = AsyncError(e, st));
    }
  }

  Future<void> _request(DonorSummary donor) async {
    final message = await showDialog<String>(
      context: context,
      builder: (context) => const _RequestDialog(),
    );
    if (message == null || message.isEmpty) return;
    try {
      await ref.read(apiClientProvider).sendRequest(donorId: donor.id, message: message);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('أُرسل الطلب، سيصله إشعار عام')));
      }
    } on ApiException catch (e) {
      if (mounted) {
        final text = e.error == 'daily_request_cap'
            ? 'بلغت الحد اليومي للطلبات'
            : e.error == 'request_exists'
                ? 'لديك طلب معلّق لهذا المتبرع'
                : 'تعذر إرسال الطلب';
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('البحث عن متبرعين')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: DropdownButtonFormField<String>(
                        initialValue: _bloodGroup,
                        decoration: const InputDecoration(labelText: 'فصيلة المطلوب'),
                        items: [for (final g in kBloodGroups) DropdownMenuItem(value: g, child: Text(g))],
                        onChanged: (v) => setState(() => _bloodGroup = v),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextField(
                        controller: _city,
                        decoration: const InputDecoration(labelText: 'المدينة'),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  title: const Text('المتوافقون مع الفصيلة'),
                  subtitle: const Text('ترشيح مساعد فقط — قرار الأهلية للمستشفى'),
                  value: _compatible,
                  onChanged: (v) => setState(() => _compatible = v),
                ),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(onPressed: _search, child: const Text('بحث')),
                ),
              ],
            ),
          ),
          Expanded(
            child: switch (_results) {
              AsyncLoading() => const Center(child: CircularProgressIndicator()),
              AsyncError(:final error) => Center(child: Text('تعذر البحث: $error')),
              AsyncData(:final value) => value.isEmpty
                  ? const Center(child: Text('لا نتائج'))
                  : ListView.builder(
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      itemCount: value.length,
                      itemBuilder: (context, i) {
                        final donor = value[i];
                        return Card(
                          child: ListTile(
                            leading: CircleAvatar(child: Text(donor.bloodGroup)),
                            title: Text('${donor.firstName} — ${donor.city}'),
                            subtitle: Text([
                              if (donor.availabilityNote != null && donor.availabilityNote!.isNotEmpty) donor.availabilityNote!,
                              if (donor.lastDonationOn != null) 'آخر تبرع: ${donor.lastDonationOn}',
                            ].join('\n')),
                            trailing: FilledButton.tonal(
                              onPressed: () => _request(donor),
                              child: const Text('طلب تواصل'),
                            ),
                          ),
                        );
                      },
                    ),
            },
          ),
        ],
      ),
    );
  }
}

class _RequestDialog extends StatefulWidget {
  const _RequestDialog();

  @override
  State<_RequestDialog> createState() => _RequestDialogState();
}

class _RequestDialogState extends State<_RequestDialog> {
  final _message = TextEditingController();

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('طلب تواصل'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('اكتب رسالتك الأولى. تبقى داخل التطبيق ولا تظهر في الإشعارات.'),
          const SizedBox(height: 12),
          TextField(
            controller: _message,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(hintText: 'مثال: أحتاج تبرعاً هذا الأسبوع في مستشفى...'),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('إلغاء')),
        FilledButton(onPressed: () => Navigator.pop(context, _message.text.trim()), child: const Text('إرسال')),
      ],
    );
  }
}
