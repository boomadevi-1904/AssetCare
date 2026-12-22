List<String> validateInspection(
  Map<String, dynamic> data,
  int photoCount, {
  bool allowUnavailableLocation = false,
}) {
  final errors = <String>[];
  if (data['assetId'] is! String || (data['assetId'] as String).isEmpty) {
    errors.add('Select an asset.');
  }
  if (!['GOOD', 'FAIR', 'DAMAGED'].contains(data['condition'])) {
    errors.add('Choose an asset condition.');
  }
  final remarks = (data['remarks'] as String? ?? '').trim();
  if (remarks.length > 5000 ||
      RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(remarks)) {
    errors.add('Remarks must contain at most 5000 valid characters.');
  }
  if (data['maintenanceRequired'] is! bool) {
    errors.add('Choose the maintenance requirement.');
  }
  if (data['maintenanceRequired'] == true && remarks.length < 10) {
    errors.add('Describe the maintenance need in at least 10 characters.');
  }
  if (photoCount < 1 || photoCount > 3) {
    errors.add('Capture one to three evidence photos.');
  }
  bool validNumber(Object? value, double min, double max) =>
      value is num && value.isFinite && value >= min && value <= max;
  final missingLocation = [
    'latitude',
    'longitude',
    'locationAccuracy',
    'locationCapturedAt',
  ].every((k) => data[k] == null);
  if (!(allowUnavailableLocation && missingLocation) &&
      (!validNumber(data['latitude'], -90, 90) ||
          !validNumber(data['longitude'], -180, 180) ||
          !validNumber(data['locationAccuracy'], 0, 100000))) {
    errors.add('Capture a real GPS fix with valid accuracy.');
  }
  for (final field in ['locationCapturedAt', 'inspectedAt']) {
    if (field == 'locationCapturedAt' &&
        allowUnavailableLocation &&
        missingLocation) {
      continue;
    }
    final time = DateTime.tryParse(data[field] as String? ?? '');
    if (time == null ||
        time.isAfter(DateTime.now().add(const Duration(minutes: 5)))) {
      errors.add('A valid $field timestamp is required.');
    }
  }
  return errors;
}
