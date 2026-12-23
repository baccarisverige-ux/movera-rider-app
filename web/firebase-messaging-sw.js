// Firebase Cloud Messaging service worker for Movera web push.
//
// Inert by default: nothing registers this file unless push is configured.
// FirebasePushService only calls getToken (which registers this worker) with
// Firebase settings: the build's MOVERA_FIREBASE_* defines or, since contract
// v0.18.3 (owner decision R7), the public settings the server gives at run
// time (GET /push/config?app=rider). The demo build has neither.
//
// movera-server sends web pushes as data messages: { notificationId, kind,
// deepLink, title, body }, already in the rider's language.
//
// It deliberately loads no Firebase SDK and holds no project config: the page
// owns the FCM subscription, and this worker hands a push to a visible rider
// tab (FirebaseMessaging.onMessage), always shows a notification (owner
// decision Q1), and opens the app when one is tapped. Ride state stays authoritative from the
// backend and is reconciled when the app opens.

self.addEventListener('install', function() {
  self.skipWaiting();
});

self.addEventListener('activate', function(event) {
  event.waitUntil(self.clients.claim());
});

function moveraReadPush(event) {
  if (!event.data) return null;
  try {
    return event.data.json();
  } catch (_) {
    return null;
  }
}

// Owner decision Q1 (2026-11-07, "Toujours afficher"): EVERY push shows a
// notification, also while the app is on screen. iOS WebKit counts a push
// that shows none as silent and removes the push subscription after three
// (WebPushDaemonConstants.h maxSilentPushCount = 3, finding D1), after which
// a locked phone gets no more pushes.
function moveraNotice(payload) {
  if (!payload || typeof payload !== 'object') return {title: 'Movera', body: ''};
  var notification = payload.notification;
  var data = payload.data && typeof payload.data === 'object' ? payload.data : {};
  // A notification block, or the server's data message (v0.18.3, R7).
  if (notification && typeof notification === 'object') return notification;
  if (data.title) return {title: data.title, body: data.body};
  return {title: 'Movera', body: ''};
}

// Only windows of the rider app count (finding D7): the driver app is served
// from the same github.io origin, and matchAll with includeUncontrolled
// returns every same-origin window.
function moveraRiderWindows(clients) {
  var root = new URL('./', self.registration.scope).href;
  return clients.filter(function(client) {
    return String(client.url || '').indexOf(root) === 0;
  });
}

// L-WEB-NOTICE-OLD-MOMENT: the server's ride pushes carry only
// notificationId, kind and deepLink (no tripId), so the ride is read from
// the link, movera://trips/{tripId}[/...][?...]. Without it each moment was
// its own notice and an old "Driver found" stayed beside a cancellation.
function moveraTripOfLink(link) {
  var match = /^movera:\/\/trips\/([^\/?#]+)/.exec(String(link || ''));
  return match ? match[1] : undefined;
}

self.addEventListener('push', function(event) {
  var payload = moveraReadPush(event);
  var data = payload && typeof payload === 'object' && payload.data && typeof payload.data === 'object'
    ? payload.data
    : {};
  var shown = moveraNotice(payload);
  var trip = data.tripId || data.rideId || moveraTripOfLink(data.deepLink);
  event.waitUntil(
    self.clients.matchAll({type: 'window', includeUncontrolled: true}).then(function(clients) {
      var rider = moveraRiderWindows(clients);
      var visible = rider.some(function(client) {
        return client.visibilityState === 'visible';
      });
      if (visible && payload && typeof payload === 'object') {
        // rider-u243: a visible rider tab also shows the update in the app.
        // The browser hands pushes only to this worker, and the page's
        // FirebaseMessaging.onMessage fires only for a payload posted to it
        // in the Firebase SDK's own format (what its messaging worker does).
        payload.isFirebaseMessaging = true;
        payload.messageType = 'push-received';
        rider.forEach(function(client) {
          client.postMessage(payload);
        });
      }
    }).catch(function() {}).then(function() {
      // Always, whatever happened above (a rejected promise is silent too).
      // One notice per trip AND kind (L-WEB-ONE-NOTICE, safety): a chat
      // message or a trip moment never takes the place of a Ride Check that
      // waits for an answer, or of a ringing call; a newer push of the same
      // kind for the same trip replaces it. tripId is the trip; rideId is
      // only its legacy alias (contract 0.18.48, "Ids"). As the driver app.
      var kind = data.kind;
      var tag = trip
        ? 'movera-ride-' + trip + (kind ? '-' + kind : '')
        : (data.notificationId || undefined);
      return self.registration.showNotification(String(shown.title || 'Movera'), {
        body: shown.body ? String(shown.body) : '',
        icon: 'icons/Icon-192.png',
        data: data,
        tag: tag,
        // Owner Q1 (banner + sound every time): a notice that replaces one
        // with the same tag is otherwise shown silently. renotify needs a tag
        // (the browser throws without one).
        renotify: !!tag
      });
    })
  );
});

// A tap opens the app on the notice (contract v0.18.3, R7): an open tab gets
// a movera-push-open message, else the app opens with ?movera_push=<id>.
self.addEventListener('notificationclick', function(event) {
  event.notification.close();
  var target = new URL('./', self.registration.scope).href;
  var data = event.notification.data || {};
  var open = {
    type: 'movera-push-open',
    notificationId: String(data.notificationId || ''),
    kind: String(data.kind || data.type || ''),
    deepLink: String(data.deepLink || '')
  };
  // Contract 0.18.49 (owner Q9): the trip push names its trip as tripId; the
  // app routes on it, so a tap opens the ride, not the Notifications list.
  if (data.tripId) open.tripId = String(data.tripId);
  event.waitUntil(
    self.clients.matchAll({type: 'window', includeUncontrolled: true}).then(function(clients) {
      for (var i = 0; i < clients.length; i += 1) {
        if (clients[i].url.indexOf(target) === 0 && 'focus' in clients[i]) {
          if (open.notificationId) clients[i].postMessage(open);
          return clients[i].focus();
        }
      }
      var url = open.notificationId
        ? target + '?movera_push=' + encodeURIComponent(open.notificationId) +
          '&movera_kind=' + encodeURIComponent(open.kind) +
          '&movera_link=' + encodeURIComponent(open.deepLink) +
          (open.tripId ? '&movera_trip=' + encodeURIComponent(open.tripId) : '')
        : target;
      return self.clients.openWindow ? self.clients.openWindow(url) : undefined;
    })
  );
});
