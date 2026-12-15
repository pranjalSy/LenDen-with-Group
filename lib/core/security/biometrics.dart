import 'package:local_auth/local_auth.dart';

/// Fingerprint unlock. LenDen only gets a yes or no; the fingerprint never
/// leaves Android.
abstract interface class Biometrics {
  /// The phone has a fingerprint (or other strong biometric) set up.
  Future<bool> isAvailable();

  /// Shows Android's fingerprint prompt. False on fail, cancel or error.
  Future<bool> authenticate(String reason);
}

class LocalBiometrics implements Biometrics {
  LocalBiometrics([LocalAuthentication? auth]) : _auth = auth ?? LocalAuthentication();

  final LocalAuthentication _auth;

  @override
  Future<bool> isAvailable() async {
    try {
      if (!await _auth.canCheckBiometrics) return false;
      return (await _auth.getAvailableBiometrics()).isNotEmpty;
    } on Object {
      return false;
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(localizedReason: reason, biometricOnly: true);
    } on Object {
      return false;
    }
  }
}
