import 'package:movera_rider/features/airport/domain/airport.dart';
import 'package:movera_rider/features/ride_booking/data/api_quote_repository.dart';

/// The server refused the price or the booking because the picked airport
/// terminal is not offered any more. Choose your ride asks here, so the page
/// stays off the data layer.
bool isAirportTerminalGone(Object error) => isAirportPointGoneError(error);

/// Forgets the terminals picked at [places] (latitude, longitude).
void forgetAirportTerminals(Iterable<(double, double)> places) =>
    AirportPlaceMemory.forgetIn([
      for (final (lat, lng) in places)
        ApiQuoteRepository.contractPlace(lat, lng),
    ]);
