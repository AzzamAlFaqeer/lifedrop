class DonorSummary {
  const DonorSummary({
    required this.id,
    required this.firstName,
    required this.bloodGroup,
    required this.city,
    this.availabilityNote,
    this.lastDonationOn,
    this.hasApproxLocation = false,
  });

  final String id;
  final String firstName;
  final String bloodGroup;
  final String city;
  final String? availabilityNote;
  final String? lastDonationOn;
  final bool hasApproxLocation;

  factory DonorSummary.fromJson(Map<String, dynamic> json) => DonorSummary(
        id: json['donor_id'] as String,
        firstName: json['first_name'] as String,
        bloodGroup: json['blood_group'] as String,
        city: json['city'] as String,
        availabilityNote: json['availability_note'] as String?,
        lastDonationOn: json['last_donation_on'] as String?,
        hasApproxLocation: json['has_approx_location'] as bool? ?? false,
      );
}

class CaseItem {
  const CaseItem({
    required this.id,
    required this.bloodGroup,
    required this.city,
    required this.urgency,
    this.note,
    required this.createdAt,
    required this.expiresAt,
    this.responseCount = 0,
  });

  final String id;
  final String bloodGroup;
  final String city;
  final String urgency;
  final String? note;
  final DateTime createdAt;
  final DateTime expiresAt;
  final int responseCount;

  factory CaseItem.fromJson(Map<String, dynamic> json) => CaseItem(
        id: json['id'] as String,
        bloodGroup: json['blood_group'] as String,
        city: json['city'] as String,
        urgency: json['urgency'] as String,
        note: json['note'] as String?,
        createdAt: DateTime.parse(json['created_at'] as String),
        expiresAt: DateTime.parse(json['expires_at'] as String),
        responseCount: json['response_count'] as int? ?? 0,
      );
}

class ContactRequestItem {
  const ContactRequestItem({
    required this.id,
    required this.message,
    required this.createdAt,
    this.caseId,
    this.requesterFirstName,
    this.requesterCity,
    this.caseBloodGroup,
    this.caseUrgency,
    this.donorFirstName,
    this.status,
  });

  final String id;
  final String message;
  final DateTime createdAt;
  final String? caseId;
  final String? requesterFirstName;
  final String? requesterCity;
  final String? caseBloodGroup;
  final String? caseUrgency;
  final String? donorFirstName;
  final String? status;

  factory ContactRequestItem.fromJson(Map<String, dynamic> json) => ContactRequestItem(
        id: json['id'] as String,
        message: json['message'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
        caseId: json['case_id'] as String?,
        requesterFirstName: json['requester_first_name'] as String?,
        requesterCity: json['requester_city'] as String?,
        caseBloodGroup: json['case_blood_group'] as String?,
        caseUrgency: json['case_urgency'] as String?,
        donorFirstName: json['donor_first_name'] as String?,
        status: json['status'] as String?,
      );
}

class ConversationSummary {
  const ConversationSummary({
    required this.id,
    required this.status,
    required this.otherFirstName,
    this.otherPhone,
    this.iSharedPhone = false,
    this.lastMessage,
    this.lastMessageAt,
  });

  final String id;
  final String status;
  final String otherFirstName;
  final String? otherPhone;
  final bool iSharedPhone;
  final String? lastMessage;
  final DateTime? lastMessageAt;

  factory ConversationSummary.fromJson(Map<String, dynamic> json) => ConversationSummary(
        id: json['id'] as String,
        status: json['status'] as String,
        otherFirstName: json['other_first_name'] as String,
        otherPhone: json['other_phone'] as String?,
        iSharedPhone: json['i_shared_phone'] as bool? ?? false,
        lastMessage: json['last_message'] as String?,
        lastMessageAt: json['last_message_at'] == null ? null : DateTime.parse(json['last_message_at'] as String),
      );
}

class ChatMessage {
  const ChatMessage({required this.id, required this.senderId, required this.body, required this.createdAt});

  final String id;
  final String senderId;
  final String body;
  final DateTime createdAt;

  factory ChatMessage.fromJson(Map<String, dynamic> json) => ChatMessage(
        id: json['id'] as String,
        senderId: json['sender_id'] as String,
        body: json['body'] as String,
        createdAt: DateTime.parse(json['created_at'] as String),
      );
}

class DonorProfile {
  const DonorProfile({
    required this.id,
    required this.displayName,
    required this.bloodGroup,
    required this.city,
    this.phone,
    this.isAvailable = true,
    this.availabilityNote,
    this.contactFrom,
    this.contactTo,
    this.urgentAnytime = false,
    this.lastDonationOn,
  });

  final String id;
  final String displayName;
  final String bloodGroup;
  final String city;
  final String? phone;
  final bool isAvailable;
  final String? availabilityNote;
  final String? contactFrom;
  final String? contactTo;
  final bool urgentAnytime;
  final String? lastDonationOn;

  factory DonorProfile.fromJson(Map<String, dynamic> json) => DonorProfile(
        id: json['id'] as String,
        displayName: json['display_name'] as String,
        bloodGroup: json['blood_group'] as String,
        city: json['city'] as String,
        phone: json['phone'] as String?,
        isAvailable: json['is_available'] as bool? ?? true,
        availabilityNote: json['availability_note'] as String?,
        contactFrom: json['contact_from'] as String?,
        contactTo: json['contact_to'] as String?,
        urgentAnytime: json['urgent_anytime'] as bool? ?? false,
        lastDonationOn: json['last_donation_on'] as String?,
      );
}
