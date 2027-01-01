import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../period.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductionPage extends StatelessWidget {
  const ProductionPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonthScope(
      builder: (month) => Loader(
        dependency: month,
        load: () => Api.productions(month, monthEnd(month)),
        builder: (context, rows) => TableView<Production>(
          rows: rows,
          search: (r) => '${r.productName} ${r.note ?? ''}',
          searchLabel: 'ابحث عن منتج أو ملاحظة',
          empty: 'مفيش إنتاج مسجل في الشهر ده',
          dayOf: (r) => r.date,
          onTap: access.canOpen(Screen.production)
              ? (r) => openPage(context, ProductionForm(production: r))
              : null,
          figures: [
            if (access.costs) Figure('تكلفة خامات الإنتاج', money(rows.fold(0, (s, r) => s + r.cost))),
            Figure('الوحدات المنتجة', quantity(rows.fold(0, (s, r) => s + r.qty))),
          ],
          columns: [
            GridColumn('التاريخ', (r) => r.date, flex: 3),
            GridColumn('المنتج', (r) => r.productName, flex: 4, bold: true),
            GridColumn(
              'العدد',
              (r) => r.qty,
              show: (r) => quantity(r.qty),
              total: (rows) => quantity(rows.fold(0, (s, r) => s + r.qty)),
            ),
            if (access.costs) GridColumn('تكلفة الواحدة', (r) => r.cost / r.qty),
            if (access.costs)
              GridColumn(
                'إجمالي التكلفة',
                (r) => r.cost,
                bold: true,
                total: (rows) => money(rows.fold(0, (s, r) => s + r.cost)),
              ),
            GridColumn('ملاحظة', (r) => r.note ?? '', flex: 4, hideBelow: 860),
          ],
          entry: (r) => EntryRow(
            title: r.productName,
            subtitle: [
              'العدد ${quantity(r.qty)}${access.costs ? '، تكلفة الواحدة ${money(r.cost / r.qty)}' : ''}',
              if (r.note != null) r.note!,
            ].join('\n'),
            value: access.costs ? money(r.cost) : null,
          ),
        ),
      ),
    );
  }
}

class ProductionForm extends StatelessWidget {
  const ProductionForm({super.key, this.production});

  final Production? production;

  @override
  Widget build(BuildContext context) {
    return FormLoader(
      load: () => (Api.products(), Api.materials()).wait,
      builder: (data) => _ProductionEditor(production, data.$1, data.$2),
    );
  }
}

class _Line {
  _Line(this.material, this.perUnit, this.available, double planned, double actual, {double? unitCost})
    : planned = planned,
      unitCost = unitCost ?? material.unitCost,
      controller = TextEditingController(text: plain(actual));

  final MaterialStock material;
  final double perUnit;
  final double available;
  final double unitCost;
  final TextEditingController controller;
  double planned;
  bool touched = false;

  double? get actual => parseNumber(controller.text);

  double get cost => (actual ?? 0) * unitCost;

  bool get isShort => (actual ?? 0) > available + 0.0005;
}

class _ProductionEditor extends StatefulWidget {
  const _ProductionEditor(this.production, this.products, this.materials);

  final Production? production;
  final List<ProductStock> products;
  final List<MaterialStock> materials;

  @override
  State<_ProductionEditor> createState() => _ProductionEditorState();
}

class _ProductionEditorState extends State<_ProductionEditor> with FormActions {
  late DateTime _date = widget.production?.date ?? today();
  late ProductStock? _product = widget.products
      .where((p) => p.id == widget.production?.productId)
      .firstOrNull;
  late final _qty = TextEditingController(
    text: widget.production == null ? '' : plain(widget.production!.qty),
  );
  late final _note = TextEditingController(text: widget.production?.note);
  List<_Line> _lines = [];
  bool _loadingRecipe = false;

  @override
  void initState() {
    super.initState();
    final production = widget.production;
    if (production != null) {
      _lines = [
        for (final i in production.items)
          _Line(
            _material(i.materialId),
            i.planned / production.qty,
            _material(i.materialId).balanceQty + i.qty,
            i.planned,
            i.qty,
            unitCost: i.qty > 0 ? i.cost / i.qty : null,
          )..touched = (i.qty - i.planned).abs() > 0.0005,
      ];
    }
  }

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    for (final l in _lines) {
      l.controller.dispose();
    }
    super.dispose();
  }

  MaterialStock _material(int id) => widget.materials.firstWhere((m) => m.id == id);

  double _available(int id) {
    final own = widget.production?.items.where((i) => i.materialId == id).firstOrNull?.qty ?? 0;
    return _material(id).balanceQty + own;
  }

  Future<void> _pick() async {
    final picked = await pickFrom(context, 'اختار المنتج', [
      for (final p in widget.products)
        if (p.active)
          Choice(p, p.name, p.hasRecipe ? 'الجاهز ${quantity(p.balanceQty)}' : 'مالوش وصفة مسجلة'),
    ]);
    if (picked == null) return;
    if (!picked.hasRecipe) {
      if (mounted) notify(context, 'سجل وصفة ${picked.name} الأول من شاشة المنتجات والوصفات');
      return;
    }
    setState(() {
      _product = picked;
      _loadingRecipe = true;
    });
    try {
      final recipe = await Api.recipe(picked.id);
      if (!mounted || _product != picked) return;
      final old = _lines;
      setState(() {
        final qty = parseNumber(_qty.text) ?? 0;
        _lines = [
          for (final r in recipe)
            _Line(
              _material(r.materialId),
              r.qty / r.yieldQty,
              _available(r.materialId),
              r.qty / r.yieldQty * qty,
              r.qty / r.yieldQty * qty,
            ),
        ];
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final l in old) {
          l.controller.dispose();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _product = null);
      notify(context, errorText(e));
    } finally {
      if (mounted) setState(() => _loadingRecipe = false);
    }
  }

  void _qtyChanged(String text) {
    final qty = parseNumber(text) ?? 0;
    setState(() {
      for (final l in _lines) {
        l.planned = l.perUnit * qty;
        if (!l.touched) l.controller.text = plain(l.planned);
      }
    });
  }

  Future<void> _save() async {
    final product = _product;
    final qty = parseNumber(_qty.text);
    if (product == null || _loadingRecipe) return notify(context, 'اختار المنتج');
    if (qty == null || qty <= 0) return notify(context, 'اكتب كمية صحيحة');
    if (_lines.any((l) => l.actual == null || l.actual! < 0)) {
      return notify(context, 'راجع كميات الخامات');
    }
    final short = [
      for (final l in _lines)
        if (l.isShort) l.material.name,
    ];
    if (short.isNotEmpty) {
      final sure = await confirm(
        context,
        'خامات غير كافية',
        'الرصيد المسجل مش كفاية من: ${short.join('، ')}. لو كملت الرصيد هيبقى بالسالب لحد ما تسجل الشراء.',
        'تسجيل الإنتاج',
      );
      if (!sure) return;
    }
    final saved = await run(
      () => Api.saveProduction(
        id: widget.production?.id,
        date: _date,
        productId: product.id,
        qty: qty,
        note: _note.text,
        items: [
          for (final l in _lines)
            {
              'material_id': l.material.id,
              'planned_qty': double.parse(l.planned.toStringAsFixed(6)),
              'qty': l.touched ? l.actual! : double.parse(l.planned.toStringAsFixed(6)),
            },
        ],
      ),
      'اتسجل إنتاج ${product.name}',
    );
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final cost = _lines.fold(0.0, (s, l) => s + l.cost);
    final qty = parseNumber(_qty.text) ?? 0;
    return FormPage(
      title: widget.production == null ? 'تسجيل إنتاج' : 'تعديل إنتاج',
      saving: saving,
      onSave: access.can(Screen.production, widget.production == null ? 'add' : 'edit') ? _save : null,
      onDelete: widget.production == null || !access.can(Screen.production, 'delete')
          ? null
          : () => removeRow('productions', widget.production!.id),
      children: [
        DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
        TapField(label: 'المنتج', value: _product?.name, onTap: _pick),
        NumberField(controller: _qty, label: 'العدد المنتج', onChanged: _qtyChanged),
        if (_loadingRecipe) const LinearProgressIndicator(),
        if (_lines.isNotEmpty && qty > 0)
          Panel(
            title: 'الخامات المستخدمة',
            children: [
              for (final l in _lines)
                _LineRow(line: l, total: cost, onChanged: () => setState(() => l.touched = true)),
              if (access.costs)
                EntryRow(
                  title: 'إجمالي تكلفة الخامات',
                  subtitle: 'تكلفة الواحدة ${money(cost / qty)}',
                  value: money(cost),
                ),
            ],
          ),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
        ),
      ],
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow({required this.line, required this.total, required this.onChanged});

  final _Line line;
  final double total;
  final VoidCallback onChanged;

  @override
  Widget build(BuildContext context) {
    final share = total > 0 ? line.cost / total : 0.0;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(line.material.name, style: type(15, weight: strong)),
                Text(
                  'الموجود ${quantity(line.available)} ${line.material.unit}',
                  style: type(13, color: line.isShort ? danger : muted),
                ),
                if (access.costs) ...[
                  Text(
                    line.unitCost > 0
                        ? 'سعر الوحدة (${line.material.unit}) ${money(line.unitCost)}'
                        : 'مالهاش سعر شراء مسجل',
                    style: type(13, color: line.unitCost > 0 ? muted : danger),
                  ),
                  Text(
                    'التكلفة ${money(line.cost)} (${percent(share)} من الإجمالي)',
                    style: type(14, weight: strong, color: share >= 0.6 ? danger : ink),
                  ),
                ],
                if (line.touched) Text('حسب الوصفة ${quantity(line.planned)}', style: type(13, color: muted)),
              ],
            ),
          ),
          SizedBox(
            width: 140,
            child: NumberField(
              controller: line.controller,
              label: 'المستخدم',
              suffix: line.material.unit,
              dense: true,
              onChanged: (_) => onChanged(),
            ),
          ),
        ],
      ),
    );
  }
}
