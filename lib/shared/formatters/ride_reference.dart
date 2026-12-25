/// A ride's number as the rider sees it: "#" and the end of its id. The whole
/// id is for support, and one full id ran straight through its own label.
String rideReference(String rideId) {
  final trimmed = rideId.trim();
  if (trimmed.isEmpty) return '';
  final tail = trimmed.length <= 6
      ? trimmed
      : trimmed.substring(trimmed.length - 6);
  return '#${tail.toUpperCase()}';
}
