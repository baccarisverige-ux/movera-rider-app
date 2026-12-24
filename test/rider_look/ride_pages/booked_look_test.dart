// The booked ride: see look_pictures.dart.
import 'package:flutter_test/flutter_test.dart';

import '../look_pictures.dart';
import 'booked_pages.dart';

void main() {
  setUp(bookRide);
  lookPictures({...bookedPages, ...otherBookedPages}, act: bookedActs);
}
