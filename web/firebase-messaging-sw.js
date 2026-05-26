importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js");
importScripts("https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js");

firebase.initializeApp({
  apiKey: "AIzaSyApP1Sugx0qbCHhaphfi2ILIzKI-rJ-DpI",
  appId: "1:967762250036:web:bb3c4f03cb89851db53d61",
  messagingSenderId: "967762250036",
  projectId: "connek-fcm",
  authDomain: "connek-fcm.firebaseapp.com",
  storageBucket: "connek-fcm.firebasestorage.app",
  measurementId: "G-E3JB8N9TXX",
});

const messaging = firebase.messaging();

messaging.onBackgroundMessage((message) => {
  const notification = message.notification;
  if (!notification) return;

  return self.registration.showNotification(notification.title, {
    body: notification.body,
    icon: "/icons/Icon-192.png",
    badge: "/icons/Icon-192.png",
    data: message.data,
  });
});
