import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'models.dart';

/// Base URL of the API. Set with --dart-define for other environments:
/// flutter run --dart-define=API_BASE=http://localhost:3000
const apiBaseUrl = String.fromEnvironment('API_BASE', defaultValue: 'http://localhost:3000');

class ApiException implements Exception {
  ApiException(this.statusCode, this.error);

  final int statusCode;
  final String error;

  @override
  String toString() => 'ApiException($statusCode, $error)';
}

/// Thin typed wrapper over the REST API. All endpoints map to the API
/// documented in docs/ARCHITECTURE.md.
class ApiClient {
  ApiClient({required this.dio, required this.storage});

  final Dio dio;
  final FlutterSecureStorage storage;

  Future<String?> get _token => storage.read(key: 'access_token');

  Future<Map<String, dynamic>> _request(
    String method,
    String path, {
    Map<String, dynamic>? body,
    Map<String, dynamic>? query,
  }) async {
    try {
      final token = await _token;
      final response = await dio.request<Map<String, dynamic>>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {if (token != null) 'authorization': 'Bearer $token'},
        ),
      );
      return response.data ?? <String, dynamic>{};
    } on DioException catch (e) {
      final data = e.response?.data;
      final error = data is Map<String, dynamic> ? (data['error'] as String? ?? 'request_failed') : 'network_error';
      throw ApiException(e.response?.statusCode ?? 0, error);
    }
  }

  Future<void> register({
    required String phone,
    required String password,
    required String displayName,
    required String bloodGroup,
    required String city,
  }) async {
    final data = await _request('POST', '/auth/register', body: {
      'phone': phone,
      'password': password,
      'display_name': displayName,
      'blood_group': bloodGroup,
      'city': city,
    });
    await storage.write(key: 'access_token', value: data['access_token'] as String);
    await storage.write(key: 'refresh_token', value: data['refresh_token'] as String);
  }

  Future<void> login({required String phone, required String password}) async {
    final data = await _request('POST', '/auth/login', body: {'phone': phone, 'password': password});
    await storage.write(key: 'access_token', value: data['access_token'] as String);
    await storage.write(key: 'refresh_token', value: data['refresh_token'] as String);
  }

  Future<void> logout() async {
    final refresh = await storage.read(key: 'refresh_token');
    if (refresh != null) {
      await _request('POST', '/auth/logout', body: {'refresh_token': refresh});
    }
    await storage.delete(key: 'access_token');
    await storage.delete(key: 'refresh_token');
  }

  /// Changes the password. The server revokes every other session and returns
  /// fresh tokens for this one, which replace the stored pair.
  Future<void> changePassword({required String current, required String next}) async {
    final data = await _request('POST', '/auth/change-password', body: {'current_password': current, 'new_password': next});
    await storage.write(key: 'access_token', value: data['access_token'] as String);
    await storage.write(key: 'refresh_token', value: data['refresh_token'] as String);
  }

  /// Permanently deletes the account and everything tied to it, then clears the local session.
  Future<void> deleteAccount({required String password}) async {
    await _request('DELETE', '/auth/account', body: {'password': password});
    await storage.delete(key: 'access_token');
    await storage.delete(key: 'refresh_token');
  }

  Future<bool> get hasSession async => (await _token) != null;

  Future<void> registerDevice({required String token, String platform = 'android'}) =>
      _request('POST', '/devices', body: {'token': token, 'platform': platform});

  Future<void> deleteDevice(String token) => _request('DELETE', '/devices/$token');

  Future<DonorProfile> myProfile() async {
    final data = await _request('GET', '/donors/me');
    return DonorProfile.fromJson(data);
  }

  Future<void> updateConsent(Map<String, dynamic> consent) => _request('PUT', '/donors/me/consent', body: consent);

  Future<List<DonorSummary>> searchDonors({String? bloodGroup, String? city, bool compatible = true}) async {
    final data = await _request('GET', '/donors/search', query: {
      if (bloodGroup != null) 'blood_group': bloodGroup,
      if (city != null) 'city': city,
      'compatible': '$compatible',
    });
    return (data['results'] as List).map((e) => DonorSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<CaseItem>> listCases({String? city}) async {
    final data = await _request('GET', '/cases', query: {if (city != null) 'city': city});
    return (data['results'] as List).map((e) => CaseItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<String> createCase({required String bloodGroup, required String city, required String urgency, String? note}) async {
    final data = await _request('POST', '/cases', body: {
      'blood_group': bloodGroup,
      'city': city,
      'urgency': urgency,
      if (note != null && note.isNotEmpty) 'note': note,
    });
    return data['id'] as String;
  }

  Future<void> closeCase(String id, String reason) => _request('POST', '/cases/$id/close', body: {'reason': reason});

  Future<List<ContactRequestItem>> incomingRequests() async {
    final data = await _request('GET', '/requests/incoming');
    return (data['results'] as List).map((e) => ContactRequestItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<ContactRequestItem>> outgoingRequests() async {
    final data = await _request('GET', '/requests/outgoing');
    return (data['results'] as List).map((e) => ContactRequestItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<String> sendRequest({required String donorId, String? caseId, required String message}) async {
    final data = await _request('POST', '/requests', body: {
      'donor_id': donorId,
      if (caseId != null) 'case_id': caseId,
      'message': message,
    });
    return data['id'] as String;
  }

  Future<String> acceptRequest(String id) async {
    final data = await _request('POST', '/requests/$id/accept');
    return data['conversation_id'] as String;
  }

  Future<void> declineRequest(String id) => _request('POST', '/requests/$id/decline');

  Future<void> blockRequester(String id) => _request('POST', '/requests/$id/block');

  Future<List<BlockedUser>> blockedUsers() async {
    final data = await _request('GET', '/blocks');
    return (data['results'] as List).map((e) => BlockedUser.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> unblock(String userId) => _request('DELETE', '/blocks/$userId');

  Future<List<ConversationSummary>> conversations() async {
    final data = await _request('GET', '/chat/conversations');
    return (data['results'] as List).map((e) => ConversationSummary.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<List<ChatMessage>> messages(String conversationId) async {
    final data = await _request('GET', '/chat/conversations/$conversationId/messages');
    return (data['results'] as List).map((e) => ChatMessage.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<String> sendMessage(String conversationId, String body) async {
    final data = await _request('POST', '/chat/conversations/$conversationId/messages', body: {'body': body});
    return data['id'] as String;
  }

  Future<void> sharePhone(String conversationId) => _request('POST', '/chat/conversations/$conversationId/share-phone');

  Future<String> addDonation({required String donatedOn, String kind = 'whole_blood', String? note}) async {
    final data = await _request('POST', '/donations', body: {
      'donated_on': donatedOn,
      'kind': kind,
      if (note != null && note.isNotEmpty) 'note': note,
    });
    return data['id'] as String;
  }

  Future<List<Donation>> listDonations() async {
    final data = await _request('GET', '/donations');
    return (data['results'] as List).map((e) => Donation.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> deleteDonation(String id) => _request('DELETE', '/donations/$id');

  Future<BadgesInfo> badges() async {
    final data = await _request('GET', '/donations/badges');
    return BadgesInfo.fromJson(data);
  }

  Future<ReminderInfo> reminder() async {
    final data = await _request('GET', '/donations/reminder');
    return ReminderInfo.fromJson(data);
  }

  Future<void> fileReport({String? reportedId, String? caseId, String? conversationId, required String reason}) async {
    await _request('POST', '/reports', body: {
      if (reportedId != null) 'reported_id': reportedId,
      if (caseId != null) 'case_id': caseId,
      if (conversationId != null) 'conversation_id': conversationId,
      'reason': reason,
    });
  }

  Future<List<ReportItem>> listReports({String status = 'open'}) async {
    final data = await _request('GET', '/reports', query: {'status': status});
    return (data['results'] as List).map((e) => ReportItem.fromJson(e as Map<String, dynamic>)).toList();
  }

  Future<void> resolveReport(String id, String status) => _request('PATCH', '/reports/$id', body: {'status': status});
}

final secureStorageProvider = Provider<FlutterSecureStorage>((ref) => const FlutterSecureStorage());

final apiClientProvider = Provider<ApiClient>((ref) {
  return ApiClient(
    dio: Dio(BaseOptions(baseUrl: apiBaseUrl, connectTimeout: const Duration(seconds: 10))),
    storage: ref.watch(secureStorageProvider),
  );
});
