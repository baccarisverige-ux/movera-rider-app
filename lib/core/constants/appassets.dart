class AppAssets {
  // Icons
  static const String apple = 'assets/icons/apple.png';
  static const String google = 'assets/icons/google.png';
  static const String gps = 'assets/icons/gps.png';
  static const String location = 'assets/icons/location.png';
  static const String star = 'assets/icons/star.png';
  static const String home = 'assets/icons/home.png';
  static const String office = 'assets/icons/office.png';
  static const String wallet = 'assets/icons/wallet.png';
  static const String send = 'assets/icons/send.png';
  static const String phoneOutl = 'assets/icons/phone_outl.png';
  static const String payment = 'assets/icons/payment.png';
  // Pay in car on the Choose your ride payment row (owner 2026-11-19, S2).
  // Drawn from Rules audits/screens/pay-on-board/pay-on-board-S2.svg at
  // 50 pt (1x) with 2x, 3x and 4x copies beside it.
  static const String payInCarS2 = 'assets/images/pay_in_car_s2.png';

  /// RIDER-CHOOSE-RIDE-V38: the owner's Pay in car icon (36 pt).
  static const String payInCarV38 = 'assets/images/pay_in_car_v38.png';
  static const String scheduleCalendar =
      'assets/icons/schedule_calendar_v3.webp';
  // Solar Icons (Linear), CC BY 4.0 — see assets/icons/SOLAR_LICENSE.txt.
  static const String solarHome = 'assets/icons/solar_home.svg';
  static const String solarCase = 'assets/icons/solar_case.svg';
  static const String solarAdd = 'assets/icons/solar_add.svg';
  static const String solarWallet = 'assets/icons/solar_wallet.svg';
  static const String solarCalendar = 'assets/icons/solar_calendar.svg';

  /// Owner 2026-12-22 (plan job 12, job-12-approved-five-places.png): the
  /// "book later" calendar, our own drawing, in five places; [solarCalendar]
  /// is kept.
  static const String calendarOwner = 'assets/icons/calendar_owner.svg';
  // APPLEBAR icons v2 (owner 2026-12-08): the system bar's selected
  // pictures, one filled part each, one colour (a template).
  static const String solarHomeSelected =
      'assets/icons/solar_home_selected.svg';
  static const String solarWalletSelected =
      'assets/icons/solar_wallet_selected.svg';
  static const String solarCalendarSelected =
      'assets/icons/solar_calendar_selected.svg';

  /// ACTIVITY-TAB (owner 2026-12-08; icons replaced 2026-12-09):
  /// Owner 2026-12-09 (tab-icons-final-4): page, fold and 2 lines; the
  /// selected picture is page, fold and a check (a template the system bar
  /// tints blue).
  /// Owner 2026-12-09 (tab-icons-final-4): the tab bar's Payment icon,
  /// solarWallet drawn 1.07x bigger at the same line weight. The plain
  /// solarWallet stays for its other users (delete_account.dart).
  static const String solarWalletTab = 'assets/icons/solar_wallet_tab.svg';
  static const String solarWalletTabSelected =
      'assets/icons/solar_wallet_tab_selected.svg';
  static const String solarActivity = 'assets/icons/solar_activity.svg';
  static const String solarActivitySelected =
      'assets/icons/solar_activity_selected.svg';
  static const String solarUser = 'assets/icons/solar_user.svg';

  /// Owner 2026-12-06: the tab bar's Account icon, a filled blue person in a
  /// light blue circle like WhatsApp "You" (the one blue exception).
  static const String navAccountBlue = 'assets/icons/nav_account_blue.svg';

  /// TAB-BAR-ICONS (owner approved 2026-12-10, Rules
  /// plan/screens-job1/real/apple_tab_all_selected_v8.png): thin 1.5
  /// outlines (templates, black) and the same shapes filled #0A84FF for
  /// the selected tab. The solar/blue icons are kept (Rule 21).
  /// The tab bar (owner 2026-12-26): Home a thin line, filled blue when
  /// chosen; Payment [navCardOutline] and [navCardFilled]; the clock's blue
  /// and white change places when chosen; the person, without a face, is
  /// always the same.
  static const String tabHomeOutline =
      'assets/images/rider_look/tab_home_outline.svg';
  static const String tabHomeFilled =
      'assets/images/rider_look/tab_home_filled.svg';
  static const String tabClockSelected =
      'assets/images/rider_look/tab_clock_selected.svg';
  static const String tabPersonPlain =
      'assets/images/rider_look/tab_person_plain.svg';

  /// Owner 2026-12-27: not chosen, the clock and the person are a thin black
  /// line without a colour; the clock of Home's Recent and the Work bag too.
  static const String tabClockLine =
      'assets/images/rider_look/tab_clock_line.svg';

  /// Activity when not chosen: a clock with a small filled arrow, our own
  /// drawing (owner 2026-12-27). [tabClockLine] is kept (Rule 21).
  static const String tabClockArrowLine =
      'assets/images/rider_look/tab_clock_arrow_line.svg';

  /// Activity when chosen: the same clock and arrow filled in one blue, as
  /// the other three (owner 2026-12-27). [tabClockSelected] is kept (Rule 21).
  static const String tabClockArrowFilled =
      'assets/images/rider_look/tab_clock_arrow_filled.svg';

  /// The i on Rides: a blue round badge (owner 2026-12-27).
  static const String infoBadge = 'assets/images/rider_look/info_badge.svg';
  static const String tabPersonLine =
      'assets/images/rider_look/tab_person_line.svg';

  /// Account when chosen: one blue, as Home and Payment (owner 2026-12-27).
  static const String tabPersonFilled =
      'assets/images/rider_look/tab_person_filled.svg';
  static const String clockLine = 'assets/images/rider_look/clock_line.svg';

  /// "Choose on map" in Plan your ride (owner 2027-01-02, 05-search.png).
  static const String pinBlack = 'assets/images/rider_look/pin_black.svg';
  static const String workLine = 'assets/images/rider_look/work_line.svg';

  /// Plan your ride chips (owner 2026-12-27, APPROVED-plan-your-ride): the
  /// thin person of "For me" and the thin bag of Work.
  static const String lineUser = 'assets/images/rider_look/line_user.svg';
  static const String lineHelpBag =
      'assets/images/rider_look/line_help_bag.svg';

  /// The drawn colour icons (owner 2026-12-24): the clock is in use;
  /// [tabHome], [tabCard], [tabPerson] and the unused one-colour ones below
  /// are kept (Rule 21).
  static const String tabHome = 'assets/images/rider_look/tab_home.svg';
  static const String tabCard = 'assets/images/rider_look/tab_card.svg';
  static const String tabClock = 'assets/images/rider_look/tab_clock.svg';
  static const String tabPerson = 'assets/images/rider_look/tab_person.svg';

  static const String navHomeOutline = 'assets/icons/nav_home_outline.svg';
  static const String navHomeFilled = 'assets/icons/nav_home_filled.svg';
  static const String navCardOutline = 'assets/icons/nav_card_outline.svg';
  static const String navCardFilled = 'assets/icons/nav_card_filled.svg';
  static const String navActivityClock = 'assets/icons/nav_activity_clock.svg';
  static const String navActivityClockFilled =
      'assets/icons/nav_activity_clock_filled.svg';
  static const String navAccountOutline =
      'assets/icons/nav_account_outline.svg';
  static const String navAccountFilled = 'assets/icons/nav_account_filled.svg';
  static const String solarFamily = 'assets/icons/solar_family.svg';
  static const String solarGym = 'assets/icons/solar_gym.svg';
  static const String solarMall = 'assets/icons/solar_mall.svg';
  static const String solarSchool = 'assets/icons/solar_school.svg';
  static const String solarPlane = 'assets/icons/solar_plane.svg';
  static const String solarRestaurant = 'assets/icons/solar_restaurant.svg';
  static const String solarMapPoint = 'assets/icons/solar_map_point.svg';
  static const String solarClock = 'assets/icons/solar_clock.svg';
  static const String solarUserRounded = 'assets/icons/solar_user_rounded.svg';
  static const String solarShieldCheck = 'assets/icons/solar_shield_check.svg';
  static const String solarLock = 'assets/icons/solar_lock.svg';
  static const String solarCheckCircle = 'assets/icons/solar_check_circle.svg';
  static const String solarShieldStar = 'assets/icons/solar_shield_star.svg';
  static const String solarHeadphones = 'assets/icons/solar_headphones.svg';
  static const String solarDocument = 'assets/icons/solar_document.svg';
  static const String solarInfoCircle = 'assets/icons/solar_info_circle.svg';
  static const String solarUserId = 'assets/icons/solar_user_id.svg';
  static const String solarMen = 'assets/icons/solar_men.svg';
  static const String solarWomen = 'assets/icons/solar_women.svg';
  static const String solarPhone = 'assets/icons/solar_phone.svg';
  static const String solarLetter = 'assets/icons/solar_letter.svg';
  static const String solarGlobal = 'assets/icons/solar_global.svg';
  static const String solarArrowLeft = 'assets/icons/solar_arrow_left.svg';
  static const String solarSearch = 'assets/icons/solar_search.svg';
  static const String solarBuildings = 'assets/icons/solar_buildings.svg';
  // Ride check card (Solar only).
  static const String solarShieldWarning =
      'assets/icons/solar_shield_warning.svg';
  static const String solarPhoneCalling =
      'assets/icons/solar_phone_calling.svg';
  static const String solarDangerTriangle =
      'assets/icons/solar_danger_triangle.svg';
  static const String solarDanger = 'assets/icons/solar_danger.svg';
  static const String solarHeartPulse = 'assets/icons/solar_heart_pulse.svg';
  static const String solarShieldUser = 'assets/icons/solar_shield_user.svg';
  static const String solarMapPointRemove =
      'assets/icons/solar_map_point_remove.svg';
  static const String solarMapPointWave =
      'assets/icons/solar_map_point_wave.svg';
  static const String solarLogout3 = 'assets/icons/solar_logout_3.svg';
  static const String solarWheel = 'assets/icons/solar_wheel.svg';
  static const String solarRouting3 = 'assets/icons/solar_routing_3.svg';
  static const String solarChatRoundDots =
      'assets/icons/solar_chat_round_dots.svg';
  static const String solarAltArrowRight =
      'assets/icons/solar_alt_arrow_right.svg';
  static const String solarAltArrowLeft =
      'assets/icons/solar_alt_arrow_left.svg';
  static const String solarBell = 'assets/icons/solar_bell.svg';
  static const String solarHistory = 'assets/icons/solar_history.svg';
  static const String solarLogout2 = 'assets/icons/solar_logout_2.svg';
  static const String solarBellBing = 'assets/icons/solar_bell_bing.svg';
  static const String solarLockKeyhole = 'assets/icons/solar_lock_keyhole.svg';
  static const String solarMicrophone = 'assets/icons/solar_microphone.svg';
  static const String solarStopCircle = 'assets/icons/solar_stop_circle.svg';
  static const String removeStop = 'assets/icons/remove_stop.png';
  static const String note = 'assets/icons/note.png';

  // Images
  static const String eyeEmoji = 'assets/images/eye_emoji.png';
  static const String calender = 'assets/images/calender.png';
  static const String mastercard = 'assets/images/mastercard.png';
  static const String scheduleRideCar = 'assets/images/schedule_ride_car.webp';
  static const String sucess = 'assets/images/sucess.png';
  static const String noteBags = 'assets/images/notes/bags.webp';
  static const String promoCard = 'assets/images/promo_card_img.png';
  static const String notePet = 'assets/images/notes/pet.webp';
  static const String noteBaby = 'assets/images/notes/baby.webp';
  static const String noteChild = 'assets/images/notes/child.webp';

  // Canonical references used by existing Rider/shared screens.
  static const String standard = 'assets/icons/standard.png';
  static const String visa = 'assets/images/visa.png';
}
