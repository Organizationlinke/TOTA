import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../period.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class SalesPage extends StatelessWidget {
  const SalesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonthScope(
      builder: (month) => Loader(
        dependency: month,
        load: () => Api.sales(month, monthEnd(month)),
        builder: (context, rows) => _table(context, rows),
      ),
    );
  }

  Widget _table(BuildContext context, List<Sale> rows) {
    final total = rows.fold(0.0, (s, r) => s + r.total);
    final cost = rows.fold(0.0, (s, r) => s + r.cost);
    return TableView<Sale>(
      rows: rows,
      search: (r) => '${r.productName} ${r.note ?? ''}',
      searchLabel: 'ابحث عن منتج أو عميل',
      empty: 'مفيش مبيعات مسجلة في الشهر ده',
      dayOf: (r) => r.date,
      onTap: access.canOpen(Screen.sales) ? (r) => openPage(context, SaleForm(sale: r)) : null,
      figures: [
        Figure('المبيعات', money(total)),
        if (access.costs) Figure('التكلفة', money(cost)),
        if (access.costs)
          Figure(
            'الربح',
            money(total - cost),
            color: total < cost ? danger : positive,
            note: total > 0 ? '${percent((total - cost) / total)} من المبيعات' : null,
          ),
      ],
      columns: [
        GridColumn('التاريخ', (r) => r.date, flex: 3),
        GridColumn('المنتج', (r) => r.productName, flex: 4, bold: true),
        GridColumn('الكمية', (r) => r.qty, show: (r) => quantity(r.qty)),
        GridColumn('السعر', (r) => r.price),
        GridColumn(
          'الإجمالي',
          (r) => r.total,
          bold: true,
          total: (rows) => money(rows.fold(0, (s, r) => s + r.total)),
        ),
        if (access.costs)
          GridColumn('التكلفة', (r) => r.cost, total: (rows) => money(rows.fold(0, (s, r) => s + r.cost))),
        if (access.costs)
          GridColumn(
            'الربح',
            (r) => r.total - r.cost,
            color: (r) => r.total < r.cost ? danger : positive,
            total: (rows) => money(rows.fold(0, (s, r) => s + r.total - r.cost)),
          ),
        GridColumn('ملاحظة', (r) => r.note ?? '', flex: 3, hideBelow: 900),
      ],
      entry: (r) => EntryRow(
        title: r.productName,
        subtitle: ['العدد ${quantity(r.qty)} بسعر ${money(r.price)}', if (r.note != null) r.note!].join('\n'),
        value: money(r.total),
        valueNote: access.costs ? 'ربح ${money(r.total - r.cost)}' : null,
      ),
    );
  }
}

class SaleForm extends StatelessWidget {
  const SaleForm({super.key, this.sale, this.productId});

  final Sale? sale;
  final int? productId;

  @override
  Widget build(BuildContext context) {
    return FormLoader(
      load: Api.products,
      builder: (products) => _SaleEditor(sale, productId ?? sale?.productId, products),
    );
  }
}

class _SaleEditor extends StatefulWidget {
  const _SaleEditor(this.sale, this.productId, this.products);

  final Sale? sale;
  final int? productId;
  final List<ProductStock> products;

  @override
  State<_SaleEditor> createState() => _SaleEditorState();
}

class _SaleEditorState extends State<_SaleEditor> with FormActions {
  late DateTime _date = widget.sale?.date ?? today();
  late ProductStock? _product = widget.products.where((p) => p.id == widget.productId).firstOrNull;
  late final Map<int, double> _balance = {for (final p in widget.products) p.id: p.balanceQty};
  late final _qty = TextEditingController(text: widget.sale == null ? '' : plain(widget.sale!.qty));
  late final _price = TextEditingController(text: _initialPrice());
  late final _note = TextEditingController(text: widget.sale?.note);

  String _initialPrice() {
    if (widget.sale != null) return plain(widget.sale!.price);
    final price = _product?.salePrice ?? 0;
    return price > 0 ? plain(price) : '';
  }

  @override
  void dispose() {
    _qty.dispose();
    _price.dispose();
    _note.dispose();
    super.dispose();
  }

  double _available(ProductStock p) {
    final own = widget.sale != null && widget.sale!.productId == p.id ? widget.sale!.qty : 0;
    return (_balance[p.id] ?? 0) + own;
  }

  Future<void> _pick() async {
    final picked = await pickFrom(context, 'اختار المنتج', [
      for (final p in widget.products)
        if (p.active) Choice(p, p.name, 'الجاهز ${quantity(_available(p))}'),
    ]);
    if (picked == null) return;
    setState(() {
      _product = picked;
      _price.text = picked.salePrice > 0 ? plain(picked.salePrice) : '';
    });
  }

  Future<void> _save({bool another = false}) async {
    final product = _product;
    final qty = parseNumber(_qty.text);
    final price = parseNumber(_price.text);
    if (product == null) return notify(context, 'اختار المنتج');
    if (qty == null || qty <= 0) return notify(context, 'اكتب كمية صحيحة');
    if (price == null || price < 0) return notify(context, 'اكتب سعر البيع');
    if (qty > _available(product) + 0.0005) {
      final sure = await confirm(
        context,
        'الكمية أكبر من الجاهز',
        'الجاهز من ${product.name} هو ${quantity(_available(product))} بس. لو كملت الرصيد هيبقى بالسالب لحد ما تسجل الإنتاج.',
        'تسجيل البيع',
      );
      if (!sure) return;
    }
    final saved = await run(
      () => Api.saveSale(
        id: widget.sale?.id,
        date: _date,
        productId: product.id,
        qty: qty,
        price: price,
        note: _note.text,
      ),
      'اتسجل بيع ${product.name}',
    );
    if (!saved || !mounted) return;
    if (!another) return Navigator.pop(context);
    setState(() {
      _balance[product.id] = (_balance[product.id] ?? 0) - qty;
      _product = null;
      _qty.clear();
      _price.clear();
      _note.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final qty = parseNumber(_qty.text);
    final price = parseNumber(_price.text);
    return FormPage(
      title: widget.sale == null ? 'بيع منتج' : 'تعديل بيع',
      saving: saving,
      onSave: access.can(Screen.sales, widget.sale == null ? 'add' : 'edit') ? _save : null,
      onSaveAndAdd: widget.sale == null ? () => _save(another: true) : null,
      onDelete: widget.sale == null || !access.can(Screen.sales, 'delete')
          ? null
          : () => removeRow('sales', widget.sale!.id),
      children: [
        DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
        TapField(
          label: 'المنتج',
          value: _product?.name,
          onTap: _pick,
          helper: _product == null ? null : 'الجاهز ${quantity(_available(_product!))}',
        ),
        NumberField(controller: _qty, label: 'الكمية', onChanged: (_) => setState(() {})),
        NumberField(controller: _price, label: 'سعر الواحدة', onChanged: (_) => setState(() {})),
        if (qty != null && price != null)
          Text('الإجمالي ${money(qty * price)}', style: type(17, weight: strong)),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'ملاحظة أو اسم العميل (اختياري)'),
        ),
      ],
    );
  }
}
