import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class MaterialsPage extends StatelessWidget {
  const MaterialsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Loader(
      load: Api.materials,
      builder: (context, rows) => TableView<MaterialStock>(
        rows: rows,
        search: (m) => m.name,
        searchLabel: 'ابحث عن خامة',
        empty: 'ابدأ بإضافة الخامات اللي بتشتريها',
        onTap: access.canOpen(Screen.materials) ? (m) => openPage(context, MaterialForm(material: m)) : null,
        columns: [
          GridColumn('الخامة', (m) => m.name, flex: 3, bold: true),
          GridColumn('الوحدة', (m) => m.unit),
          if (_prices)
            GridColumn(
              'آخر سعر شراء',
              (m) => m.lastPrice,
              show: (m) => m.lastPrice > 0 ? money(m.lastPrice) : 'لسه',
            ),
          GridColumn('الرصيد', (m) => m.balanceQty, show: (m) => quantity(m.balanceQty)),
          GridColumn(
            'الحد الأدنى',
            (m) => m.minQty,
            show: (m) => m.minQty > 0 ? quantity(m.minQty) : 'مش محدد',
          ),
          GridColumn('الحالة', (m) => m.active ? 'مستخدمة' : 'موقوفة', cell: _status),
        ],
        entry: (m) => EntryRow(
          title: m.name,
          subtitle: [
            m.unit,
            if (m.minQty > 0) 'الحد الأدنى ${quantity(m.minQty)}',
            if (!m.active) 'موقوفة',
          ].join('، '),
          value: m.lastPrice > 0 ? money(m.lastPrice) : null,
          valueNote: !_prices ? null : (m.lastPrice > 0 ? 'آخر سعر' : 'لسه متشترتش'),
        ),
      ),
    );
  }

  static bool get _prices => access.costs || access.can(Screen.purchases);

  static Status _status(MaterialStock m) =>
      m.active ? const Status('مستخدمة', positive) : const Status('موقوفة', muted);
}

class MaterialForm extends StatelessWidget {
  const MaterialForm({super.key, this.material});

  final MaterialStock? material;

  @override
  Widget build(BuildContext context) {
    return FormLoader(load: Api.units, builder: (units) => _MaterialEditor(material, units));
  }
}

class _MaterialEditor extends StatefulWidget {
  const _MaterialEditor(this.material, this.units);

  final MaterialStock? material;
  final List<Lookup> units;

  @override
  State<_MaterialEditor> createState() => _MaterialEditorState();
}

class _MaterialEditorState extends State<_MaterialEditor> with FormActions {
  late final List<Lookup> _units = [...widget.units];
  late Lookup? _unit = _units.where((u) => u.name == widget.material?.unit).firstOrNull;
  late final _name = TextEditingController(text: widget.material?.name);
  late final _min = TextEditingController(
    text: (widget.material?.minQty ?? 0) > 0 ? plain(widget.material!.minQty) : '',
  );
  late bool _active = widget.material?.active ?? true;

  @override
  void dispose() {
    _name.dispose();
    _min.dispose();
    super.dispose();
  }

  Future<void> _pickUnit() async {
    final picked = await pickFrom<int>(context, 'اختار الوحدة', [
      for (final u in _units) Choice(u.id, u.name),
      const Choice(-1, 'وحدة جديدة...'),
    ]);
    if (picked == null || !mounted) return;
    if (picked != -1) {
      setState(() => _unit = _units.firstWhere((u) => u.id == picked));
      return;
    }
    final name = await showDialog<String>(context: context, builder: (_) => const _UnitDialog());
    if (name == null || name.trim().isEmpty || !mounted) return;
    await run(() async {
      final unit = await Api.addUnit(name);
      _units.add(unit);
      _unit = unit;
    }, 'اتضافت الوحدة');
  }

  Future<void> _save({bool another = false}) async {
    final unit = _unit;
    final min = _min.text.trim().isEmpty ? 0.0 : parseNumber(_min.text);
    if (_name.text.trim().isEmpty) return notify(context, 'اكتب اسم الخامة');
    if (unit == null) return notify(context, 'اختار الوحدة');
    if (min == null || min < 0) return notify(context, 'الحد الأدنى غير صحيح');
    final saved = await run(
      () => Api.saveMaterial(
        id: widget.material?.id,
        name: _name.text,
        unitId: unit.id,
        minQty: min,
        active: _active,
      ),
      'اتحفظت الخامة',
    );
    if (!saved || !mounted) return;
    if (!another) return Navigator.pop(context);
    setState(() {
      _name.clear();
      _min.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final material = widget.material;
    return FormPage(
      title: material == null ? 'خامة جديدة' : 'تعديل خامة',
      saving: saving,
      onSave: access.can(Screen.materials, material == null ? 'add' : 'edit') ? _save : null,
      onSaveAndAdd: material == null ? () => _save(another: true) : null,
      onDelete: material == null || !access.can(Screen.materials, 'delete')
          ? null
          : () => removeRow('materials', material.id),
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'اسم الخامة'),
        ),
        TapField(label: 'الوحدة', value: _unit?.name, onTap: _pickUnit),
        NumberField(controller: _min, label: 'نبهني لما الرصيد يوصل إلى (اختياري)', suffix: _unit?.name),
        if (material != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('مستخدمة حالياً'),
            subtitle: const Text('لو وقفتها مش هتظهر في الشراء'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
      ],
    );
  }
}

class _UnitDialog extends StatefulWidget {
  const _UnitDialog();

  @override
  State<_UnitDialog> createState() => _UnitDialogState();
}

class _UnitDialogState extends State<_UnitDialog> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('وحدة جديدة', style: TextStyle(fontSize: 18)),
      content: TextField(
        controller: _name,
        autofocus: true,
        decoration: const InputDecoration(labelText: 'اسم الوحدة'),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context), child: const Text('رجوع')),
        TextButton(onPressed: () => Navigator.pop(context, _name.text), child: const Text('إضافة')),
      ],
    );
  }
}
