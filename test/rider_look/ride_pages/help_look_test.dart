// New place, Delete account, the help pages and Chat: see look_pictures.dart.
import 'package:flutter_test/flutter_test.dart';
import 'package:movera_rider/features/messages/data/messages_repository.dart';
import 'package:movera_rider/features/support/application/support_ticket_repository.dart';

import '../look_pictures.dart';
import 'help_pages.dart';
import '../../support/picture_clock.dart';

void main() {
  pictureClock();
  tearDown(() {
    MessagesRepository.clearAllSessions();
    SupportTicketRepository.debugApi = null;
  });
  lookPictures({...helpPages, ...filledHelpPages}, act: helpActs);
}
