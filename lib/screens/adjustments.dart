import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../period.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class AdjustmentsPage extends StatefulWidget {
  const AdjustmentsPage({super.key});

  @override
  State<AdjustmentsPage> createState() => _AdjustmentsPageState();
}

class _AdjustmentsPageState extends State<AdjustmentsPage> with FormActions {
  Future<void> _delete(Adjustment a) async {
    final sure = await confirm(
      context,
      'حذف الحركة',
      'هتتحذف حركة ${a.itemName} والرصيد هيرجع زي ما كان.',
      'حذف',
      destructive: true,
    );
    if (sure) await run(() => Api.delete('adjustments', a.id), 'اتحذف');
  }

  static String _signed(Adjustment a) => '${a.qtyChange > 0 ? '\u200E+' : ''}${quantity(a.qtyChange)}';

  @override
  Widget build(BuildContext context) {
    return MonthScope(
      builder: (month) => Loader(
        dependency: month,
        load: () => Api.adjustments(month, monthEnd(month)),
        builder: (context, rows) => TableView<Adjustment>(
          rows: rows,
          search: (a) => '${a.itemName} ${a.reason} ${a.note ?? ''}',
          searchLabel: 'ابحث عن صنف أو سبب',
          empty: 'مفيش جرد أو تالف مسجل في الشهر ده',
          dayOf: (a) => a.date,
          onTap: access.can(Screen.adjustments, 'delete') ? _delete : null,
          columns: [
            GridColumn('التاريخ', (a) => a.date, flex: 3),
            GridColumn('الصنف', (a) => a.itemName, flex: 3, bold: true),
            GridColumn('النوع', (a) => a.isMaterial ? 'خامة' : 'منتج'),
            GridColumn('السبب', (a) => a.reason, flex: 3),
            GridColumn(
              'الكمية',
              (a) => a.qtyChange,
              show: _signed,
              bold: true,
              color: (a) => a.qtyChange < 0 ? danger : positive,
            ),
            if (access.costs)
              GridColumn(
                'التكلفة',
                (a) => a.cost,
                total: (rows) => money(rows.fold(0, (s, a) => s + a.cost)),
              ),
            GridColumn('ملاحظة', (a) => a.note ?? '', flex: 3, hideBelow: 860),
          ],
          entry: (a) => EntryRow(
            title: a.itemName,
            subtitle: [a.reason, if (a.note != null) a.note!].join('\n'),
            value: _signed(a),
            valueColor: a.qtyChange < 0 ? danger : positive,
            valueNote: access.costs ? 'بقيمة ${money(a.cost.abs())}' : null,
          ),
        ),
      ),
    );
  }
}

class AdjustmentForm extends StatelessWidget {
  const AdjustmentForm({super.key});

  @override
  Widget build(BuildContext context) {
    return FormLoader(
      load: () => (Api.materials(), Api.products(), Api.reasons()).wait,
      builder: (data) => _AdjustmentEditor([
        for (final m in data.$1) _Item(m.name, m.unit, m.balanceQty, materialId: m.id),
        for (final p in data.$2) _Item(p.name, 'منتج جاهز', p.balanceQty, productId: p.id),
      ], data.$3),
    );
  }
}

class _Item {
  const _Item(this.name, this.unit, this.balance, {this.materialId, this.productId});

  final String name;
  final String unit;
  final double balance;
  final int? materialId;
  final int? productId;
}

class _AdjustmentEditor extends StatefulWidget {
  const _AdjustmentEditor(this.items, this.reasons);

  final List<_Item> items;
  final List<Reason> reasons;

  @override
  State<_AdjustmentEditor> createState() => _AdjustmentEditorState();
}

class _AdjustmentEditorState extends State<_AdjustmentEditor> with FormActions {
  late Reason _reason = widget.reasons.first;
  DateTime _date = today();
  _Item? _item;
  final _qty = TextEditingController();
  final _note = TextEditingController();

  @override
  void dispose() {
    _qty.dispose();
    _note.dispose();
    super.dispose();
  }

  double? get _change {
    final qty = parseNumber(_qty.text);
    if (qty == null || qty < 0 || _item == null) return null;
    final change = _reason.isCount ? qty - _item!.balance : -qty;
    return double.parse(change.toStringAsFixed(6));
  }

  Future<void> _pickItem() async {
    final picked = await pickFrom(context, 'اختار الصنف', [
      for (final i in widget.items) Choice(i, i.name, '${i.unit}، المسجل ${quantity(i.balance)}'),
    ]);
    if (picked != null) setState(() => _item = picked);
  }

  Future<void> _pickReason() async {
    final picked = await pickFrom(context, 'السبب', [for (final r in widget.reasons) Choice(r, r.name)]);
    if (picked != null) setState(() => _reason = picked);
  }

  Future<void> _save() async {
    final item = _item;
    final change = _change;
    if (item == null) return notify(context, 'اختار الصنف');
    if (change == null) return notify(context, 'اكتب كمية صحيحة');
    if (change == 0)
      return notify(context, _reason.isCount ? 'الكمية مطابقة للمسجل، مفيش فرق' : 'اكتب كمية صحيحة');
    final saved = await run(
      () => Api.saveAdjustment(
        date: _reason.isCount ? today() : _date,
        materialId: item.materialId,
        productId: item.productId,
        qtyChange: change,
        reasonId: _reason.id,
        note: _note.text,
      ),
      'اتسجلت الحركة',
    );
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final change = _change;
    return FormPage(
      title: 'جرد أو تالف',
      saving: saving,
      onSave: _save,
      children: [
        TapField(label: 'السبب', value: _reason.name, onTap: _pickReason),
        if (!_reason.isCount) DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
        TapField(
          label: 'الصنف',
          value: _item?.name,
          onTap: _pickItem,
          helper: _item == null ? null : 'الرصيد المسجل ${quantity(_item!.balance)}',
        ),
        NumberField(
          controller: _qty,
          label: _reason.isCount ? 'الكمية الموجودة فعلياً' : 'الكمية المخصومة',
          onChanged: (_) => setState(() {}),
        ),
        if (_reason.isCount && change != null && change != 0)
          Text(change < 0 ? 'عجز ${quantity(-change)}' : 'زيادة ${quantity(change)}'),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
        ),
      ],
    );
  }
}
