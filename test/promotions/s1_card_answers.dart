// The real answers of movera-server f8ec6442 (S1), run on a test database on
// 2026-12-22: a ride of 217,00 with a 10 % Movera promotion (19,70), moved
// to card (test/promotions/moved_to_card.test.ts there). Only the test ids
// are shortened. `taken` is what the card was charged, in minor units.
import 'dart:convert';

Map<String, dynamic> _read(String text) =>
    jsonDecode(text) as Map<String, dynamic>;

/// No wallet part.
final Map<String, dynamic> cardAnswer = _read(r'''
{
 "taken": 19730,
 "onBoard": {
  "tripId": "trp_s1_card",
  "status": "in_trip",
  "version": 10,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "paymentStatus": "authorized",
  "ratingStatus": "not_requested",
  "createdAt": "2026-10-27T10:00:00.000Z",
  "updatedAt": "2026-10-27T10:00:00.000Z"
 },
 "trip": {
  "tripId": "trp_s1_card",
  "status": "completed",
  "version": 12,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "paymentStatus": "captured",
  "ratingStatus": "pending",
  "finish": {
   "endedEarly": false,
   "total": {
    "amountMinor": 21700,
    "currency": "SEK"
   },
   "cashToCollect": {
    "amountMinor": 0,
    "currency": "SEK"
   },
   "ratingAllowed": true,
   "receiptNumber": "SE-2026-000001"
  },
  "createdAt": "2026-10-27T10:00:00.000Z",
  "updatedAt": "2026-10-27T10:18:00.000Z"
 },
 "receipt": {
  "tripId": "trp_s1_card",
  "issuedAt": "2026-10-27T10:18:00.000Z",
  "zoneId": "Z001",
  "country": "SE",
  "currency": "SEK",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "paymentMethod": "card",
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "total": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "walletPaid": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "cashPaid": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "refunds": [],
  "refunded": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "endedEarly": false,
  "distanceMeters": 8000,
  "receiptNumber": "SE-2026-000001",
  "startedAt": "2026-10-27T10:00:00.000Z",
  "endedAt": "2026-10-27T10:18:00.000Z",
  "durationSeconds": 1080,
  "categoryLabel": "Movera",
  "vehicle": {
   "plate": "TST 002",
   "make": "Toyota",
   "model": "Corolla"
  },
  "driver": {
   "firstName": "Test"
  },
  "payment": {
   "brand": "visa",
   "last4": "4242"
  },
  "pickedUp": true,
  "invoiceAvailable": true
 }
}
''');

/// 30,00 from the wallet, and a tip of 10,00 in cash.
final Map<String, dynamic> cardWalletTipAnswer = _read(r'''
{
 "taken": 16730,
 "onBoard": {
  "tripId": "trp_s1_card_wallet",
  "status": "in_trip",
  "version": 10,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "paymentStatus": "authorized",
  "ratingStatus": "not_requested",
  "walletApplied": {
   "amountMinor": 3000,
   "currency": "SEK"
  },
  "cashToCollect": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "createdAt": "2026-10-27T10:18:00.000Z",
  "updatedAt": "2026-10-27T10:18:00.000Z"
 },
 "trip": {
  "tripId": "trp_s1_card_wallet",
  "status": "completed",
  "version": 12,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "paymentStatus": "captured",
  "ratingStatus": "pending",
  "walletApplied": {
   "amountMinor": 3000,
   "currency": "SEK"
  },
  "cashToCollect": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "finish": {
   "endedEarly": false,
   "total": {
    "amountMinor": 21700,
    "currency": "SEK"
   },
   "cashToCollect": {
    "amountMinor": 0,
    "currency": "SEK"
   },
   "ratingAllowed": true,
   "receiptNumber": "SE-2026-000002"
  },
  "createdAt": "2026-10-27T10:18:00.000Z",
  "updatedAt": "2026-10-27T10:36:00.000Z"
 },
 "receipt": {
  "tripId": "trp_s1_card_wallet",
  "issuedAt": "2026-10-27T10:36:00.000Z",
  "zoneId": "Z001",
  "country": "SE",
  "currency": "SEK",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "paymentMethod": "card",
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "total": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "walletPaid": {
   "amountMinor": 3000,
   "currency": "SEK"
  },
  "cashPaid": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "tip": {
   "amount": {
    "currency": "SEK",
    "amountMinor": 1000
   },
   "method": "cash"
  },
  "refunds": [],
  "refunded": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "endedEarly": false,
  "distanceMeters": 8000,
  "receiptNumber": "SE-2026-000002",
  "startedAt": "2026-10-27T10:18:00.000Z",
  "endedAt": "2026-10-27T10:36:00.000Z",
  "durationSeconds": 1080,
  "categoryLabel": "Movera",
  "vehicle": {
   "plate": "TST 002",
   "make": "Toyota",
   "model": "Corolla"
  },
  "driver": {
   "firstName": "Test"
  },
  "payment": {
   "brand": "visa",
   "last4": "4242"
  },
  "pickedUp": true,
  "invoiceAvailable": true
 }
}
''');

/// The wallet leaves 7,00: the promotion is lowered to that.
final Map<String, dynamic> cardMostlyWalletAnswer = _read(r'''
{
 "taken": 0,
 "onBoard": {
  "tripId": "trp_s1_card_wallet_most",
  "status": "in_trip",
  "version": 10,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -1970
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "ratingStatus": "not_requested",
  "walletApplied": {
   "amountMinor": 21000,
   "currency": "SEK"
  },
  "cashToCollect": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "createdAt": "2026-10-27T10:36:00.000Z",
  "updatedAt": "2026-10-27T10:36:00.000Z"
 },
 "trip": {
  "tripId": "trp_s1_card_wallet_most",
  "status": "completed",
  "version": 12,
  "zoneId": "Z001",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "fare": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -700
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "paymentMethod": "card",
  "paymentStatus": "captured",
  "ratingStatus": "pending",
  "walletApplied": {
   "amountMinor": 21000,
   "currency": "SEK"
  },
  "cashToCollect": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "finish": {
   "endedEarly": false,
   "total": {
    "amountMinor": 21700,
    "currency": "SEK"
   },
   "cashToCollect": {
    "amountMinor": 0,
    "currency": "SEK"
   },
   "ratingAllowed": true,
   "receiptNumber": "SE-2026-000003"
  },
  "createdAt": "2026-10-27T10:36:00.000Z",
  "updatedAt": "2026-10-27T10:54:00.000Z"
 },
 "receipt": {
  "tripId": "trp_s1_card_wallet_most",
  "issuedAt": "2026-10-27T10:54:00.000Z",
  "zoneId": "Z001",
  "country": "SE",
  "currency": "SEK",
  "categoryId": "economy",
  "pickup": {
   "lat": 59.3326,
   "lng": 18.0649,
   "address": "Sergels torg"
  },
  "dropoff": {
   "lat": 59.3143,
   "lng": 18.0735,
   "address": "Medborgarplatsen"
  },
  "stops": [],
  "paymentMethod": "card",
  "fareLines": [
   {
    "code": "base",
    "amount": {
     "currency": "SEK",
     "amountMinor": 2900
    }
   },
   {
    "code": "distance",
    "amount": {
     "currency": "SEK",
     "amountMinor": 9600
    }
   },
   {
    "code": "time",
    "amount": {
     "currency": "SEK",
     "amountMinor": 7200
    }
   },
   {
    "code": "app_fee",
    "amount": {
     "currency": "SEK",
     "amountMinor": 1970
    }
   },
   {
    "code": "rounding",
    "amount": {
     "currency": "SEK",
     "amountMinor": 30
    }
   },
   {
    "code": "discount",
    "amount": {
     "currency": "SEK",
     "amountMinor": -700
    },
    "paidBy": "movera",
    "source": {
     "id": "prm_s1",
     "type": "promotion"
    }
   }
  ],
  "total": {
   "amountMinor": 21700,
   "currency": "SEK"
  },
  "walletPaid": {
   "amountMinor": 21000,
   "currency": "SEK"
  },
  "cashPaid": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "refunds": [],
  "refunded": {
   "amountMinor": 0,
   "currency": "SEK"
  },
  "endedEarly": false,
  "distanceMeters": 8000,
  "receiptNumber": "SE-2026-000003",
  "startedAt": "2026-10-27T10:36:00.000Z",
  "endedAt": "2026-10-27T10:54:00.000Z",
  "durationSeconds": 1080,
  "categoryLabel": "Movera",
  "vehicle": {
   "plate": "TST 002",
   "make": "Toyota",
   "model": "Corolla"
  },
  "driver": {
   "firstName": "Test"
  },
  "pickedUp": true,
  "invoiceAvailable": true
 }
}
''');
