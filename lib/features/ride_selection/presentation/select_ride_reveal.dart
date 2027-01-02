part of 'select_ride.dart';

/// 0 at the low stop → 1 at the middle stop ([mid] on the slide): the other
/// rides come in.
// Kept (Rule 21): the chosen row's LOW foot now follows [_SelectRideR5.foot].
// ignore: unused_element
class _ListReveal extends Animatable<double> {
  const _ListReveal(this.mid);

  final double mid;

  @override
  double transform(double t) => mid <= 0 ? 1.0 : (t / mid).clamp(0.0, 1.0);
}
