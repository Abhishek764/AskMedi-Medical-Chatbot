import 'package:flutter/foundation.dart';

import '../api/client.dart';
import '../api/models.dart';

enum SessionState { booting, unreachable, signedOut, signedIn }

/// Who is signed in. The app shell listens to this and swaps between the sign-in
/// screen and the main tabs.
class Session extends ChangeNotifier {
  Session(this.api) {
    api.onSessionExpired = _expired;
  }

  final ApiClient api;
  SessionState state = SessionState.booting;
  User? user;
  String? notice; // shown once on the sign-in screen, e.g. after a session expires

  Future<void> boot() async {
    if (state != SessionState.booting) {
      state = SessionState.booting;
      notifyListeners();
    }
    try {
      user = await api.restoreSession();
      state = user == null ? SessionState.signedOut : SessionState.signedIn;
    } on ServerUnreachable {
      // Keep the stored session; the free server may just be waking up.
      state = SessionState.unreachable;
    }
    notifyListeners();
  }

  Future<void> signIn(String email, String password) async {
    _set(await api.login(email.trim(), password));
  }

  Future<void> register(String email, String password) async {
    _set(await api.register(email.trim(), password));
  }

  Future<void> acceptConsent() async {
    _set(await api.consent());
  }

  Future<void> signOut() async {
    await api.logout();
    _clear(null);
  }

  Future<void> deleteAccount(String password) async {
    await api.deleteAccount(password);
    _clear('Your account and conversations were deleted.');
  }

  void _set(User u) {
    user = u;
    notice = null;
    state = SessionState.signedIn;
    notifyListeners();
  }

  void _clear(String? message) {
    user = null;
    notice = message;
    state = SessionState.signedOut;
    notifyListeners();
  }

  void _expired() {
    if (state == SessionState.signedIn) _clear('Your session ended. Please sign in again.');
  }
}
