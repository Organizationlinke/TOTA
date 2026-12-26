import 'models.dart';

enum Screen {
  home('الرئيسية', {}),
  purchases('المشتريات', {'add', 'edit', 'delete'}),
  production('الإنتاج', {'add', 'edit', 'delete'}),
  sales('المبيعات', {'add', 'edit', 'delete'}),
  stock('المخزون', {}),
  reports('التقارير', {}),
  products('المنتجات والوصفات', {'add', 'edit', 'delete'}),
  materials('الخامات', {'add', 'edit', 'delete'}),
  adjustments('الجرد والتالف', {'add', 'delete'});

  const Screen(this.title, this.actions);

  final String title;
  final Set<String> actions;
}

typedef Permissions = Map<Screen, Set<String>>;

Permissions permissionsFromJson(dynamic json) {
  final map = json as Json;
  return {
    for (final s in Screen.values)
      if (map[s.name] != null)
        s: {
          for (final e in (map[s.name] as Json).entries)
            if (e.value == true) e.key,
        },
  };
}

Json permissionsToJson(Permissions permissions) => {
  for (final e in permissions.entries)
    if (e.value.isNotEmpty) e.key.name: {for (final action in e.value) action: true},
};

class Access {
  const Access({this.name, this.admin = false, this.costs = false, this.permissions = const {}});

  Access.fromJson(Json j)
    : name = j['name'] as String?,
      admin = j['is_admin'] as bool,
      costs = j['can_see_costs'] as bool,
      permissions = permissionsFromJson(j['permissions']);

  final String? name;
  final bool admin;
  final bool costs;
  final Permissions permissions;

  bool can(Screen screen, [String action = 'view']) =>
      admin || (permissions[screen]?.contains(action) ?? false);

  bool canOpen(Screen screen) => can(screen, 'edit') || can(screen, 'delete');
}

Access access = const Access();

const _loginDomain = '@matbakhi.internal';

final _loginPattern = RegExp(r'^[a-z0-9][a-z0-9._-]{2,29}$');

String cleanLogin(String text) => text.trim().toLowerCase();

bool isLogin(String text) => _loginPattern.hasMatch(text) && !text.contains('..') && !text.endsWith('.');

String loginToEmail(String text) {
  final login = cleanLogin(text);
  return login.contains('@') ? login : '$login$_loginDomain';
}

String? emailToLogin(String email) =>
    email.endsWith(_loginDomain) ? email.substring(0, email.length - _loginDomain.length) : null;

class AppUser {
  AppUser.fromJson(Json j)
    : id = j['user_id'] as String,
      email = j['email'] as String? ?? '',
      name = j['display_name'] as String?,
      admin = j['is_admin'] as bool,
      active = j['is_active'] as bool,
      costs = j['can_see_costs'] as bool,
      lastSignIn = j['last_sign_in_at'] == null
          ? null
          : DateTime.parse(j['last_sign_in_at'] as String).toLocal(),
      permissions = permissionsFromJson(j['permissions']);

  final String id;
  final String email;
  final String? name;
  final bool admin;
  final bool active;
  final bool costs;
  final DateTime? lastSignIn;
  final Permissions permissions;

  String? get login => emailToLogin(email);

  String get label => name ?? login ?? email;
}
