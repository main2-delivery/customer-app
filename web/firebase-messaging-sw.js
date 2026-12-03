// 웹 푸시 (DUDU-93 번외): 크롬 탭이 뒤에 있거나 닫혀 있을 때 알림을 띄워 주는 브라우저 백그라운드 파일
// - Flutter 웹의 firebase_messaging 이 이 이름(firebase-messaging-sw.js)으로 찾아서 등록함
// - 서버가 notification(제목·내용)을 담아 보내면 Firebase 가 알아서 알림을 띄움
// - 아래 값은 Firebase 웹 앱 공개 설정값 (비밀 키 아님. 서버 키는 백엔드 secrets 에만 있음)
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-app-compat.js');
importScripts('https://www.gstatic.com/firebasejs/10.13.2/firebase-messaging-compat.js');

firebase.initializeApp({
  apiKey: 'AIzaSyAYY6diQw_V6VCJmSTNifiSLuKt4uEdaac',
  authDomain: 'ddip-347c8.firebaseapp.com',
  projectId: 'ddip-347c8',
  storageBucket: 'ddip-347c8.firebasestorage.app',
  messagingSenderId: '71540993847',
  appId: '1:71540993847:web:f5057492831822dd3174b2',
});

firebase.messaging();
