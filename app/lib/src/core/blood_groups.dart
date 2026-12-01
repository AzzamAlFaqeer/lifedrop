const kBloodGroups = ['O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'];

/// Standard red-cell compatibility (source: American Red Cross). Used only as
/// a search aid; eligibility decisions belong to the hospital.
const kCompatibleDonors = {
  'O-': ['O-'],
  'O+': ['O-', 'O+'],
  'A-': ['O-', 'A-'],
  'A+': ['O-', 'O+', 'A-', 'A+'],
  'B-': ['O-', 'B-'],
  'B+': ['O-', 'O+', 'B-', 'B+'],
  'AB-': ['O-', 'A-', 'B-', 'AB-'],
  'AB+': ['O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'],
};

bool canDonateTo(String donorGroup, String recipientGroup) =>
    kCompatibleDonors[recipientGroup]?.contains(donorGroup) ?? false;
