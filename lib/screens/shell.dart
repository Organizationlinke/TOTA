import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../config.dart';
import '../period.dart';
import '../theme.dart';
import '../widgets.dart';
import 'adjustments.dart';
import 'home.dart';
import 'materials.dart';
import 'production.dart';
import 'products.dart';
import 'purchases.dart';
import 'reports.dart';
import 'sales.dart';
import 'stock.dart';
import 'users.dart';

class _Section {
  const _Section(this.screen, this.icon, this.page, {this.monthly = false, this.addLabel, this.addPage});

  final Screen? screen;
  final IconData icon;
  final Widget page;
  final bool monthly;
  final String? addLabel;
  final Widget Function()? addPage;

  String get title => screen?.title ?? 'المستخدمين';

  bool get visible => screen == null ? access.admin : access.can(screen!);

  bool get canAdd => addPage != null && (screen == null || access.can(screen!, 'add'));
}

final _all = <_Section>[
  const _Section(Screen.home, Icons.home_outlined, HomePage(), monthly: true),
  _Section(
    Screen.purchases,
    Icons.shopping_basket_outlined,
    const PurchasesPage(),
    monthly: true,
    addLabel: 'تسجيل شراء',
    addPage: () => const PurchaseForm(),
  ),
  _Section(
    Screen.production,
    Icons.soup_kitchen_outlined,
    const ProductionPage(),
    monthly: true,
    addLabel: 'تسجيل إنتاج',
    addPage: () => const ProductionForm(),
  ),
  _Section(
    Screen.sales,
    Icons.receipt_long_outlined,
    const SalesPage(),
    monthly: true,
    addLabel: 'تسجيل بيع',
    addPage: () => const SaleForm(),
  ),
  const _Section(Screen.stock, Icons.inventory_2_outlined, StockPage()),
  const _Section(Screen.reports, Icons.bar_chart_outlined, ReportsPage()),
  _Section(
    Screen.products,
    Icons.menu_book_outlined,
    const ProductsPage(),
    addLabel: 'منتج جديد',
    addPage: () => const ProductForm(),
  ),
  _Section(
    Screen.materials,
    Icons.category_outlined,
    const MaterialsPage(),
    addLabel: 'خامة جديدة',
    addPage: () => const MaterialForm(),
  ),
  _Section(
    Screen.adjustments,
    Icons.fact_check_outlined,
    const AdjustmentsPage(),
    monthly: true,
    addLabel: 'تسجيل جرد أو تالف',
    addPage: () => const AdjustmentForm(),
  ),
  _Section(
    null,
    Icons.group_outlined,
    const UsersPage(),
    addLabel: 'مستخدم جديد',
    addPage: () => const UserForm(),
  ),
];

const _setup = {Screen.products, Screen.materials, Screen.adjustments, null};
const _quickOrder = [Screen.sales, Screen.production, Screen.purchases];
const _barOrder = [
  Screen.home,
  Screen.sales,
  Screen.stock,
  Screen.purchases,
  Screen.production,
  Screen.reports,
  Screen.adjustments,
  Screen.products,
  Screen.materials,
];

class Shell extends StatefulWidget {
  const Shell({super.key});

  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  late _Section _current = _sections.first;
  late final AppLifecycleListener _lifecycle = AppLifecycleListener(onResume: _refreshAccess);

  List<_Section> get _sections => [
    for (final s in _all)
      if (s.visible) s,
  ];

  List<_Section> get _quick => [
    for (final screen in _quickOrder)
      for (final s in _sections)
        if (s.screen == screen && s.canAdd) s,
  ];

  List<_Section> get _bar => [
    for (final screen in _barOrder)
      for (final s in _sections)
        if (s.screen == screen) s,
  ].take(3).toList();

  @override
  void initState() {
    super.initState();
    _lifecycle;
    dataVersion.addListener(_rebuild);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    dataVersion.removeListener(_rebuild);
    super.dispose();
  }

  Future<void> _refreshAccess() async {
    try {
      final latest = await Api.access();
      if (!mounted) return;
      if (latest == null || !(latest.admin || latest.permissions.isNotEmpty)) {
        await Api.signOut();
        return;
      }
      setState(() {
        access = latest;
        if (!_current.visible) _current = _sections.first;
      });
    } catch (_) {
      return;
    }
  }

  void _rebuild() => setState(() {});

  Future<void> _refresh() async {
    dataVersion.value++;
    await _refreshAccess();
  }

  void _go(_Section section) => setState(() => _current = section);

  Future<void> _signOut() async {
    if (await confirm(context, 'تسجيل الخروج', 'هتحتاج تكتب اسم المستخدم وكلمة السر تاني.', 'خروج')) {
      await Api.signOut();
    }
  }

  Future<void> _more() async {
    final bar = _bar;
    var leave = false;
    final picked = await showModalBottomSheet<_Section>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (context) => SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in _sections)
                if (!bar.contains(s))
                  ListTile(
                    selected: s == _current,
                    leading: Icon(s.icon),
                    title: Text(
                      s.title,
                      style: type(16, weight: medium, color: s == _current ? brand : ink),
                    ),
                    onTap: () => Navigator.pop(context, s),
                  ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.logout),
                title: Text('تسجيل الخروج', style: type(16, weight: medium)),
                subtitle: Text(Api.login, style: type(13, color: muted)),
                onTap: () {
                  leave = true;
                  Navigator.pop(context);
                },
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    if (leave) return _signOut();
    if (picked != null) _go(picked);
  }

  Future<void> _quickAdd() async {
    final picked = await showModalBottomSheet<_Section>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final s in _quick)
                ListTile(
                  minTileHeight: 60,
                  leading: Icon(s.icon, color: brand),
                  title: Text(s.addLabel!, style: type(16.5, weight: strong)),
                  onTap: () => Navigator.pop(context, s),
                ),
            ],
          ),
        ),
      ),
    );
    if (picked != null && mounted) await openPage(context, picked.addPage!());
  }

  @override
  Widget build(BuildContext context) {
    final section = _current;
    final body = KeyedSubtree(key: ObjectKey(section), child: section.page);
    if (isWide(context)) {
      return Scaffold(
        body: Row(
          children: [
            _Sidebar(
              sections: _sections,
              current: _current,
              expanded: MediaQuery.sizeOf(context).width >= 1140,
              onSelect: _go,
              onSignOut: _signOut,
            ),
            Expanded(
              child: Column(
                children: [
                  _header(section),
                  Expanded(child: body),
                ],
              ),
            ),
          ],
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 60,
        title: Text(section.title),
        actions: [
          _RefreshButton(_refresh),
          if (section.canAdd)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 8),
              child: TextButton(
                onPressed: () => openPage(context, section.addPage!()),
                child: const Text('إضافة'),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if (section.monthly)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Center(child: MonthPicker()),
            ),
          Expanded(child: body),
        ],
      ),
      bottomNavigationBar: _BottomBar(
        sections: _bar,
        current: _current,
        onSelect: _go,
        onAdd: _quick.isEmpty ? null : _quickAdd,
        onMore: _more,
      ),
    );
  }

  Widget _header(_Section section) {
    return Container(
      height: 72,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(section.title, style: type(22, weight: FontWeight.w700)),
          ),
          _RefreshButton(_refresh, labelled: true),
          const SizedBox(width: 12),
          if (section.monthly) const MonthPicker(),
          if (section.canAdd) ...[
            const SizedBox(width: 12),
            FilledButton(
              style: FilledButton.styleFrom(minimumSize: const Size(64, 42)),
              onPressed: () => openPage(context, section.addPage!()),
              child: Text(section.addLabel!),
            ),
          ],
          if (section.screen == Screen.home)
            for (final (i, s) in _quick.indexed) ...[
              const SizedBox(width: 10),
              if (i == 0)
                FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size(64, 42)),
                  onPressed: () => openPage(context, s.addPage!()),
                  child: Text(s.addLabel!),
                )
              else
                OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(64, 42)),
                  onPressed: () => openPage(context, s.addPage!()),
                  child: Text(s.addLabel!),
                ),
            ],
        ],
      ),
    );
  }
}

class _RefreshButton extends StatefulWidget {
  const _RefreshButton(this.onRefresh, {this.labelled = false});

  final bool labelled;
  final Future<void> Function() onRefresh;

  @override
  State<_RefreshButton> createState() => _RefreshButtonState();
}

class _RefreshButtonState extends State<_RefreshButton> {
  bool _busy = false;

  Future<void> _run() async {
    setState(() => _busy = true);
    await Future.wait([widget.onRefresh(), Future<void>.delayed(const Duration(milliseconds: 500))]);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final icon = _busy
        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2.4))
        : const Icon(Icons.refresh, size: 20);
    if (!widget.labelled) {
      return IconButton(tooltip: 'تحديث البيانات', onPressed: _busy ? null : _run, icon: icon);
    }
    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 42),
        padding: const EdgeInsets.symmetric(horizontal: 14),
      ),
      onPressed: _busy ? null : _run,
      icon: icon,
      label: const Text('تحديث'),
    );
  }
}

class _Sidebar extends StatelessWidget {
  const _Sidebar({
    required this.sections,
    required this.current,
    required this.expanded,
    required this.onSelect,
    required this.onSignOut,
  });

  final List<_Section> sections;
  final _Section current;
  final bool expanded;
  final ValueChanged<_Section> onSelect;
  final VoidCallback onSignOut;

  static const _soft = Color(0xFFB9C3E2);

  @override
  Widget build(BuildContext context) {
    return Material(
      color: navy,
      child: SizedBox(
        width: expanded ? 236 : 72,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              height: 72,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 19),
                child: Row(
                  children: [
                    const PlateMark(),
                    if (expanded) ...[
                      const SizedBox(width: 12),
                      Text(
                        appName,
                        style: type(21, weight: FontWeight.w700, color: Colors.white),
                      ),
                    ],
                  ],
                ),
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  for (final (i, s) in sections.indexed) ...[
                    if (i > 0 && _setup.contains(s.screen) && !_setup.contains(sections[i - 1].screen))
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                        child: Divider(color: navyRaised),
                      ),
                    _item(s.title, s.icon, s == current, () => onSelect(s)),
                  ],
                ],
              ),
            ),
            const Divider(color: navyRaised),
            if (expanded)
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 0),
                child: Text(
                  Api.login,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  textDirection: TextDirection.ltr,
                  style: type(13, color: _soft),
                ),
              ),
            _item('تسجيل الخروج', Icons.logout, false, onSignOut),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
  }

  Widget _item(String title, IconData icon, bool selected, VoidCallback onTap) {
    final color = selected ? Colors.white : _soft;
    final tile = InkWell(
      onTap: onTap,
      hoverColor: navyRaised.withValues(alpha: 0.6),
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          color: selected ? navyRaised : null,
          border: BorderDirectional(
            start: BorderSide(color: selected ? Colors.white : Colors.transparent, width: 4),
          ),
        ),
        padding: const EdgeInsetsDirectional.only(start: 20, end: 12),
        child: Row(
          children: [
            Icon(icon, size: 22, color: color),
            if (expanded) ...[
              const SizedBox(width: 14),
              Expanded(
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(15, weight: selected ? strong : FontWeight.w400, color: color),
                ),
              ),
            ],
          ],
        ),
      ),
    );
    return expanded ? tile : Tooltip(message: title, child: tile);
  }
}

class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.sections,
    required this.current,
    required this.onSelect,
    required this.onAdd,
    required this.onMore,
  });

  final List<_Section> sections;
  final _Section current;
  final ValueChanged<_Section> onSelect;
  final VoidCallback? onAdd;
  final VoidCallback onMore;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: line)),
      ),
      child: SafeArea(
        top: false,
        child: Material(
          type: MaterialType.transparency,
          child: SizedBox(
            height: 66,
            child: Row(
              children: [
                for (final s in sections.take(2)) _section(s),
                if (onAdd != null)
                  Expanded(
                    child: Center(
                      child: SizedBox(
                        width: 52,
                        height: 52,
                        child: FilledButton(
                          style: FilledButton.styleFrom(
                            minimumSize: Size.zero,
                            padding: EdgeInsets.zero,
                            shape: const CircleBorder(),
                          ),
                          onPressed: onAdd,
                          child: const Icon(Icons.add, size: 28, semanticLabel: 'تسجيل حركة'),
                        ),
                      ),
                    ),
                  ),
                for (final s in sections.skip(2)) _section(s),
                _item('المزيد', Icons.menu, !sections.contains(current), onMore),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _section(_Section s) => _item(s.title, s.icon, s == current, () => onSelect(s));

  Widget _item(String label, IconData icon, bool selected, VoidCallback onTap) {
    final color = selected ? brand : muted;
    return Expanded(
      child: InkWell(
        onTap: onTap,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 24, color: color),
            const SizedBox(height: 2),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: type(12.5, weight: selected ? strong : medium, color: color),
            ),
          ],
        ),
      ),
    );
  }
}
