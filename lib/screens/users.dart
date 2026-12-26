import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class UsersPage extends StatelessWidget {
  const UsersPage({super.key});

  static Status _status(AppUser u) {
    if (!u.active) return const Status('موقوف', muted);
    if (!u.admin && u.permissions.isEmpty) return const Status('من غير صلاحيات', warning);
    return const Status('مفعّل', positive);
  }

  static String _screens(AppUser u) {
    if (u.admin) return 'كل الشاشات';
    if (u.permissions.isEmpty) return 'ولا شاشة';
    return u.permissions.keys.map((s) => s.title).join('، ');
  }

  @override
  Widget build(BuildContext context) {
    return Loader(
      load: Api.users,
      builder: (context, rows) => TableView<AppUser>(
        rows: rows,
        search: (u) => '${u.name ?? ''} ${u.login ?? u.email}',
        searchLabel: 'ابحث بالاسم أو اسم المستخدم',
        empty: 'مفيش مستخدمين',
        onTap: (u) => openPage(context, UserForm(user: u)),
        columns: [
          GridColumn('الاسم', (u) => u.name ?? '', show: (u) => u.name ?? 'بدون اسم', flex: 3, bold: true),
          GridColumn('اسم المستخدم', (u) => u.login ?? u.email, flex: 4),
          GridColumn('النوع', (u) => u.admin ? 'مدير' : 'مستخدم'),
          GridColumn('الشاشات', _screens, flex: 5, hideBelow: 900),
          GridColumn(
            'آخر دخول',
            (u) => u.lastSignIn ?? DateTime(2000),
            show: (u) => u.lastSignIn == null ? 'لسه' : dateLabel(u.lastSignIn!),
            flex: 3,
          ),
          GridColumn('الحالة', (u) => _status(u).text, flex: 3, cell: _status),
        ],
        entry: (u) => Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(u.label, style: type(15, weight: strong)),
                    if (u.name != null) Text(u.login ?? u.email, style: type(13, color: muted)),
                    Text(u.admin ? 'مدير' : _screens(u), style: type(13, color: muted)),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              _status(u),
            ],
          ),
        ),
      ),
    );
  }
}

const _actionLabels = {'view': 'يشوف', 'add': 'يضيف', 'edit': 'يعدل', 'delete': 'يحذف'};

class _Preset {
  const _Preset(this.label, this.permissions);

  final String label;
  final Permissions permissions;
}

final _presets = [
  const _Preset('بيع فقط', {
    Screen.sales: {'view', 'add'},
  }),
  const _Preset('مطبخ ومشتريات', {
    Screen.purchases: {'view', 'add'},
    Screen.production: {'view', 'add'},
    Screen.stock: {'view'},
    Screen.adjustments: {'view', 'add'},
  }),
  _Preset('مشاهدة فقط', {
    for (final s in Screen.values) s: const {'view'},
  }),
  _Preset('كل الصلاحيات', {
    for (final s in Screen.values) s: {'view', ...s.actions},
  }),
];

class UserForm extends StatefulWidget {
  const UserForm({super.key, this.user});

  final AppUser? user;

  @override
  State<UserForm> createState() => _UserFormState();
}

class _UserFormState extends State<UserForm> with FormActions {
  late final _name = TextEditingController(text: widget.user?.name);
  late final _login = TextEditingController(text: widget.user?.login);
  final _password = TextEditingController();
  late bool _admin = widget.user?.admin ?? false;
  late bool _active = widget.user?.active ?? true;
  late bool _costs = widget.user?.costs ?? false;
  late Permissions _permissions = _copy(widget.user?.permissions ?? const {});

  bool get _isMe => widget.user != null && widget.user!.id == Api.userId;

  static Permissions _copy(Permissions source) => {
    for (final e in source.entries) e.key: {...e.value},
  };

  @override
  void dispose() {
    _name.dispose();
    _login.dispose();
    _password.dispose();
    super.dispose();
  }

  void _toggle(Screen screen, String action, bool on) => setState(() {
    final actions = _permissions.putIfAbsent(screen, () => {});
    if (on) {
      actions.addAll({'view', action});
    } else if (action == 'view') {
      actions.clear();
    } else {
      actions.remove(action);
    }
    if (actions.isEmpty) _permissions.remove(screen);
  });

  Future<void> _save() async {
    final user = widget.user;
    final password = _password.text;
    final login = cleanLogin(_login.text);
    final keepsEmail = user != null && user.login == null && login.isEmpty;
    if (!keepsEmail && !isLogin(login)) {
      return notify(context, 'اسم المستخدم: 3 حروف إنجليزي أو أرقام على الأقل، من غير مسافات');
    }
    if ((user == null || password.isNotEmpty) && password.length < 8) {
      return notify(context, 'كلمة السر لازم تكون 8 حروف أو أكتر');
    }
    if (!_admin && _active && _permissions.isEmpty) {
      return notify(context, 'اختار شاشة واحدة على الأقل');
    }
    final saved = await run(
      () => Api.saveUser(
        id: user?.id,
        login: keepsEmail || login == user?.login ? null : login,
        password: password,
        name: _name.text,
        admin: _admin,
        active: _active,
        costs: _costs,
        permissions: _permissions,
      ),
      'اتحفظ المستخدم',
    );
    if (saved && mounted) Navigator.pop(context);
  }

  Future<void> _delete() async {
    final sure = await confirm(
      context,
      'حذف المستخدم',
      'حساب ${widget.user!.label} هيتحذف ومش هيقدر يدخل تاني. الحركات اللي سجلها هتفضل موجودة.',
      'حذف',
      destructive: true,
    );
    if (!sure) return;
    if (await run(() => Api.deleteUser(widget.user!.id), 'اتحذف المستخدم') && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final user = widget.user;
    return FormPage(
      title: user == null ? 'مستخدم جديد' : 'تعديل مستخدم',
      saving: saving,
      onSave: _save,
      onDelete: user == null || _isMe ? null : _delete,
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'الاسم'),
        ),
        TextField(
          controller: _login,
          autocorrect: false,
          enableSuggestions: false,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: 'اسم المستخدم',
            helperText: user != null && user.login == null
                ? 'بيدخل دلوقتي بـ ${user.email}، اكتب اسم مستخدم بداله'
                : 'حروف إنجليزي وأرقام، مثال: ahmed',
          ),
        ),
        TextField(
          controller: _password,
          obscureText: true,
          textDirection: TextDirection.ltr,
          autofillHints: const [AutofillHints.newPassword],
          decoration: InputDecoration(
            labelText: user == null ? 'كلمة السر' : 'كلمة سر جديدة (اختياري)',
            helperText: user == null ? '8 حروف أو أكتر' : 'سيبها فاضية لو مش هتغيرها',
          ),
        ),
        if (!_isMe)
          Panel(
            gap: 0,
            children: [
              _switch('الحساب مفعّل', 'لو وقفته مش هيقدر يشوف أي بيانات', _active, (v) => _active = v),
              _switch('مدير', 'كل الشاشات، وإضافة المستخدمين وتعديل صلاحياتهم', _admin, (v) => _admin = v),
              if (!_admin)
                _switch(
                  'يشوف التكلفة والأرباح',
                  'لو مقفولة هيشوف الكميات وأسعار البيع بس',
                  _costs,
                  (v) => _costs = v,
                ),
            ],
          ),
        if (_isMe)
          Text(
            'ده حسابك: مدير ومفعّل، ومينفعش توقفه أو تشيل منه الإدارة بنفسك',
            style: type(13.5, color: muted),
          ),
        if (!_admin) ...[
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text('اختيار سريع', style: type(14, color: muted)),
              for (final p in _presets)
                OutlinedButton(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size(0, 38),
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                  ),
                  onPressed: () => setState(() => _permissions = _copy(p.permissions)),
                  child: Text(p.label),
                ),
            ],
          ),
          _matrix(),
        ],
      ],
    );
  }

  Widget _switch(String title, String note, bool value, void Function(bool v) change) => SwitchListTile(
    title: Text(title, style: type(15, weight: strong)),
    subtitle: Text(note, style: type(13, color: muted)),
    value: value,
    onChanged: (v) => setState(() => change(v)),
  );

  Widget _matrix() {
    return LayoutBuilder(
      builder: (context, box) {
        final cell = box.maxWidth < 400 ? 46.0 : 64.0;
        return Panel(
          gap: 0,
          children: [
            Container(
              color: headerFill,
              padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
              height: 40,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'الشاشة',
                      style: type(13.5, weight: strong, color: muted),
                    ),
                  ),
                  for (final label in _actionLabels.values)
                    SizedBox(
                      width: cell,
                      child: Text(
                        label,
                        textAlign: TextAlign.center,
                        style: type(13, weight: strong, color: muted),
                      ),
                    ),
                ],
              ),
            ),
            for (final s in Screen.values)
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 14, end: 6),
                child: SizedBox(
                  height: 48,
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(s.title, style: type(14.5, weight: medium, height: 1.25)),
                      ),
                      for (final action in _actionLabels.keys)
                        SizedBox(
                          width: cell,
                          child: action == 'view' || s.actions.contains(action)
                              ? Checkbox(
                                  semanticLabel: '${_actionLabels[action]} ${s.title}',
                                  value: _permissions[s]?.contains(action) ?? false,
                                  onChanged: (v) => _toggle(s, action, v ?? false),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}
