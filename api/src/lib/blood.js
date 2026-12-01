// ABO/Rh donor-to-recipient compatibility. Search aid only: matching a blood
// group never implies medical eligibility; the receiving facility decides.
export const BLOOD_GROUPS = ['O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'];

const DONATES_TO = {
  'O-': ['O-', 'O+', 'A-', 'A+', 'B-', 'B+', 'AB-', 'AB+'],
  'O+': ['O+', 'A+', 'B+', 'AB+'],
  'A-': ['A-', 'A+', 'AB-', 'AB+'],
  'A+': ['A+', 'AB+'],
  'B-': ['B-', 'B+', 'AB-', 'AB+'],
  'B+': ['B+', 'AB+'],
  'AB-': ['AB-', 'AB+'],
  'AB+': ['AB+'],
};

export function isValidGroup(group) {
  return BLOOD_GROUPS.includes(group);
}

export function canDonateTo(donorGroup, recipientGroup) {
  return (DONATES_TO[donorGroup] || []).includes(recipientGroup);
}

// Groups whose blood a recipient of `recipientGroup` can receive.
export function compatibleDonorGroups(recipientGroup) {
  return BLOOD_GROUPS.filter((donor) => canDonateTo(donor, recipientGroup));
}
