// File ini di-generate berdasarkan google-services.json project iotmade
import 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, TargetPlatform;

class DefaultFirebaseOptions {
  static FirebaseOptions get currentPlatform {
    if (kIsWeb) {
      return web;
    }
    switch (defaultTargetPlatform) {
      case TargetPlatform.android:
        return android;
      case TargetPlatform.iOS:
        return ios;
      default:
        return android;
    }
  }

  static const FirebaseOptions android = FirebaseOptions(
    apiKey: 'AIzaSyCfV1SKtW8JPujExcmQbfmMZktto_yBJP4',
    appId: '1:753775126655:android:c1ee5e9752492e3ba8f74a',
    messagingSenderId: '753775126655',
    projectId: 'iotmade',
    databaseURL:
        'https://iotmade-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'iotmade.firebasestorage.app',
  );

  static const FirebaseOptions web = FirebaseOptions(
    apiKey: 'AIzaSyCfV1SKtW8JPujExcmQbfmMZktto_yBJP4',
    appId: '1:753775126655:web:placeholder',
    messagingSenderId: '753775126655',
    projectId: 'iotmade',
    databaseURL:
        'https://iotmade-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'iotmade.firebasestorage.app',
  );

  static const FirebaseOptions ios = FirebaseOptions(
    apiKey: 'AIzaSyCfV1SKtW8JPujExcmQbfmMZktto_yBJP4',
    appId: '1:753775126655:ios:placeholder',
    messagingSenderId: '753775126655',
    projectId: 'iotmade',
    databaseURL:
        'https://iotmade-default-rtdb.asia-southeast1.firebasedatabase.app',
    storageBucket: 'iotmade.firebasestorage.app',
  );
}
