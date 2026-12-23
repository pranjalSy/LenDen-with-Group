import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

/// Whether the phone has working internet, behind an interface so tests can
/// fake it.
abstract interface class NetworkSource {
  /// Now, and again on every change.
  Stream<bool> get online;

  Future<bool> check();

  /// Android's own Wi-Fi and mobile data switches.
  Future<void> openSettings();
}

/// Used unless bootstrap.dart says otherwise: never in the way.
class AlwaysOnline implements NetworkSource {
  const AlwaysOnline();

  @override
  Stream<bool> get online => const Stream<bool>.empty();

  @override
  Future<bool> check() async => true;

  @override
  Future<void> openSettings() async {}
}

/// Android's view of the network (MainActivity.kt): "ok" when Android itself
/// has reached the internet through it, "none" without a network, "unsure"
/// for one that is connected but not proven, such as Wi-Fi with no internet
/// behind it.
class DeviceNetwork implements NetworkSource {
  const DeviceNetwork();

  static const MethodChannel _device = MethodChannel('com.lenden.app/device');
  static const EventChannel _changes = EventChannel('com.lenden.app/network');

  @override
  Stream<bool> get online => _changes.receiveBroadcastStream().asyncMap((s) => _works(s as String?));

  @override
  Future<bool> check() async {
    try {
      return await _works(await _device.invokeMethod<String>('network'));
    } on PlatformException {
      return true; // Can't tell: don't lock anyone out of their ledger.
    } on MissingPluginException {
      return true;
    }
  }

  static Future<bool> _works(String? state) async => switch (state) {
    'none' => false,
    'unsure' => await _probe(),
    _ => true,
  };

  /// Asks the address Android itself uses for this. Nothing is sent.
  static Future<bool> _probe() async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 3);
    try {
      final request = await client.getUrl(Uri.parse('https://connectivitycheck.gstatic.com/generate_204'));
      final response = await request.close().timeout(const Duration(seconds: 3));
      return response.statusCode == HttpStatus.noContent;
    } on Object {
      return false;
    } finally {
      client.close(force: true);
    }
  }

  @override
  Future<void> openSettings() async {
    try {
      await _device.invokeMethod<void>('internetSettings');
    } on PlatformException {
      // No such screen on this phone; the user can still open it by hand.
    } on MissingPluginException {
      // Not on Android.
    }
  }
}
