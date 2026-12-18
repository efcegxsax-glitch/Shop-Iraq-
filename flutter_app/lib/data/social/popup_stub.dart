/// Off the web there is no Firebase pop-up (tests, other platforms).
Future<String> socialPopup(String provider) async =>
    '{"ok":false,"code":"ak/no-auth"}';
