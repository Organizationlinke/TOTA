import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../period.dart';
import '../table.dart';
import '../widgets.dart';

class PurchasesPage extends StatelessWidget {
  const PurchasesPage({super.key});

  @override
  Widget build(BuildContext context) {
    return MonthScope(
      builder: (month) => Loader(
        dependency: month,
        load: () => Api.purchases(month, monthEnd(month)),
        builder: (context, rows) => TableView<Purchase>(
          rows: rows,
          search: (r) => '${r.materialName} ${r.note ?? ''}',
          searchLabel: 'ابحث عن خامة أو ملاحظة',
          empty: 'مفيش مشتريات مسجلة في الشهر ده',
          dayOf: (r) => r.date,
          onTap: access.canOpen(Screen.purchases)
              ? (r) => openPage(context, PurchaseForm(purchase: r))
              : null,
          figures: [
            Figure('إجمالي المشتريات', money(rows.fold(0, (s, r) => s + r.total))),
            Figure('عدد العمليات', '${rows.length}'),
          ],
          columns: [
            GridColumn('التاريخ', (r) => r.date, flex: 3),
            GridColumn('الخامة', (r) => r.materialName, flex: 3, bold: true),
            GridColumn('الكمية', (r) => r.qty, show: (r) => quantity(r.qty)),
            GridColumn('الوحدة', (r) => r.unit),
            GridColumn('سعر الوحدة', (r) => r.total / r.qty),
            GridColumn(
              'الإجمالي',
              (r) => r.total,
              bold: true,
              total: (rows) => money(rows.fold(0, (s, r) => s + r.total)),
            ),
            GridColumn('ملاحظة', (r) => r.note ?? '', flex: 4, hideBelow: 860),
          ],
          entry: (r) => EntryRow(
            title: r.materialName,
            subtitle: [
              '${quantity(r.qty)} ${r.unit}، سعر الوحدة ${money(r.total / r.qty)}',
              if (r.note != null) r.note!,
            ].join('\n'),
            value: money(r.total),
          ),
        ),
      ),
    );
  }
}

class PurchaseForm extends StatelessWidget {
  const PurchaseForm({super.key, this.purchase, this.materialId});

  final Purchase? purchase;
  final int? materialId;

  @override
  Widget build(BuildContext context) {
    return FormLoader(
      load: Api.materials,
      builder: (materials) => _PurchaseEditor(purchase, materialId ?? purchase?.materialId, materials),
    );
  }
}

class _PurchaseEditor extends StatefulWidget {
  const _PurchaseEditor(this.purchase, this.materialId, this.materials);

  final Purchase? purchase;
  final int? materialId;
  final List<MaterialStock> materials;

  @override
  State<_PurchaseEditor> createState() => _PurchaseEditorState();
}

class _PurchaseEditorState extends State<_PurchaseEditor> with FormActions {
  late DateTime _date = widget.purchase?.date ?? today();
  late MaterialStock? _material = widget.materials.where((m) => m.id == widget.materialId).firstOrNull;
  late final _qty = TextEditingController(text: widget.purchase == null ? '' : plain(widget.purchase!.qty));
  late final _total = TextEditingController(
    text: widget.purchase == null ? '' : plain(widget.purchase!.total),
  );
  late final _note = TextEditingController(text: widget.purchase?.note);

  @override
  void dispose() {
    _qty.dispose();
    _total.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pick() async {
    final picked = await pickFrom(context, 'اختار الخامة', [
      for (final m in widget.materials)
        if (m.active) Choice(m, m.name, 'الموجود ${quantity(m.balanceQty)} ${m.unit}'),
    ]);
    if (picked != null) setState(() => _material = picked);
  }

  Future<void> _save({bool another = false}) async {
    final material = _material;
    final qty = parseNumber(_qty.text);
    final total = parseNumber(_total.text);
    if (material == null) return notify(context, 'اختار الخامة');
    if (qty == null || qty <= 0) return notify(context, 'اكتب كمية صحيحة');
    if (total == null || total < 0) return notify(context, 'اكتب المبلغ المدفوع');
    final saved = await run(
      () => Api.savePurchase(
        id: widget.purchase?.id,
        date: _date,
        materialId: material.id,
        qty: qty,
        total: total,
        note: _note.text,
      ),
      'اتسجل شراء ${material.name}',
    );
    if (!saved || !mounted) return;
    if (!another) return Navigator.pop(context);
    setState(() {
      _material = null;
      _qty.clear();
      _total.clear();
      _note.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final qty = parseNumber(_qty.text);
    final total = parseNumber(_total.text);
    final hasPrice = qty != null && qty > 0 && total != null;
    return FormPage(
      title: widget.purchase == null ? 'شراء خامة' : 'تعديل شراء',
      saving: saving,
      onSave: access.can(Screen.purchases, widget.purchase == null ? 'add' : 'edit') ? _save : null,
      onSaveAndAdd: widget.purchase == null ? () => _save(another: true) : null,
      onDelete: widget.purchase == null || !access.can(Screen.purchases, 'delete')
          ? null
          : () => removeRow('purchases', widget.purchase!.id),
      children: [
        DateField(value: _date, onChanged: (d) => setState(() => _date = d)),
        TapField(
          label: 'الخامة',
          value: _material?.name,
          onTap: _pick,
          helper: _material == null || _material!.lastPrice == 0
              ? null
              : 'آخر سعر شراء ${money(_material!.lastPrice)} لكل ${_material!.unit}',
        ),
        NumberField(
          controller: _qty,
          label: 'الكمية',
          suffix: _material?.unit,
          onChanged: (_) => setState(() {}),
        ),
        NumberField(controller: _total, label: 'المبلغ المدفوع كله', onChanged: (_) => setState(() {})),
        if (hasPrice) Text('سعر الوحدة ${money(total / qty)}'),
        TextField(
          controller: _note,
          decoration: const InputDecoration(labelText: 'ملاحظة (اختياري)'),
        ),
      ],
    );
  }
}
