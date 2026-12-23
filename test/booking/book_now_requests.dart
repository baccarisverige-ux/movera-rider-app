/// What Book now sent and showed before its payment steps were shared with
/// "Search again" (written by book_now_same_requests_test.dart on 24af828b).
const bookNowRequests = <String, List<String>>{
  'cash': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"cash","walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'apple': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'google': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"google_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'apple, sheet closed': [r'sheet 25900 SEK Movera ride (estimate)'],
  'apple, sheet failed': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'shows declined-sheet',
  ],
  'card, bank check': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pi_check1","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'apple, bank check': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pi_check1","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card, bank check twice': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pi_check1","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'shows declined-sheet',
  ],
  'card, bank check closed': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
  ],
  'card, bank check failed': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
    r'shows declined-sheet',
  ],
  'card refused': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'shows declined-sheet',
  ],
  'card, too many tries': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card, higher price asked': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'price question',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy","priceAccepted":true}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'apple, higher price asked': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'price question',
    // As Search again: a higher price asks the phone again.
    r'sheet 26900 SEK Movera ride (estimate)',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy","priceAccepted":true}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card, bank check then higher price': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'bank check pi_check1',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pi_check1","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card, higher price then bank check': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'price question',
    r'POST key 2 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy","priceAccepted":true}',
    r'bank check pi_check1',
    r'POST key 3 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pi_check1","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy","priceAccepted":true}',
    r'says We could not book this ride. Check the fare and try again.',
  ],
  'card, higher hold': [
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"card","paymentMethodId":"pm_visa","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says The amount reserved on your card has changed. Check it and confirm again.',
  ],
  'apple, no answer': [
    r'sheet 25900 SEK Movera ride (estimate)',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'POST key 1 {"quoteId":"quote-economy","categoryId":"economy","pickup":{"address":"Klockarvägen 37","lat":59.3293,"lng":18.0686},"dropoff":{"address":"Arlanda Airport","lat":59.6519,"lng":17.9186},"stops":[],"kind":"live","paymentMethod":"apple_pay","paymentMethodId":"pm_sheet","cardHoldShown":{"amountMinor":31080,"currency":"SEK"},"walletFirst":true,"agreedQuoteId":"quote-economy"}',
    r'says We couldn’t confirm your booking. Check your connection and try again.',
  ],
};
