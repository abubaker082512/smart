import 'package:web/web.dart' as web;

void saveWebSessionStorage(String uid, String email) {
  web.window.localStorage.setItem('abt_pos_uid', uid);
  web.window.localStorage.setItem('abt_pos_email', email);
}

(String, String)? readWebSessionStorage() {
  final uid = web.window.localStorage.getItem('abt_pos_uid');
  final email = web.window.localStorage.getItem('abt_pos_email');
  if (uid != null && uid.isNotEmpty) {
    return (uid, email ?? '');
  }
  return null;
}

void clearWebSessionStorage() {
  web.window.localStorage.removeItem('abt_pos_uid');
  web.window.localStorage.removeItem('abt_pos_email');
}
