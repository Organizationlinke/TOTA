import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class ProductsPage extends StatelessWidget {
  const ProductsPage({super.key});

  @override
  Widget build(BuildContext context) {
    return Loader(
      load: Api.products,
      builder: (context, rows) => TableView<ProductStock>(
        rows: rows,
        search: (p) => p.name,
        searchLabel: 'ابحث عن منتج',
        empty: 'ابدأ بإضافة المنتجات اللي بتبيعها ووصفة كل منتج',
        onTap: access.canOpen(Screen.products) ? (p) => openPage(context, ProductForm(product: p)) : null,
        columns: [
          GridColumn('المنتج', (p) => p.name, flex: 4, bold: true),
          GridColumn(
            'سعر البيع',
            (p) => p.salePrice,
            show: (p) => p.salePrice > 0 ? money(p.salePrice) : 'مش محدد',
            color: (p) => p.salePrice > 0 ? null : warning,
          ),
          GridColumn('الجاهز', (p) => p.balanceQty, show: (p) => quantity(p.balanceQty)),
          GridColumn('الوصفة', (p) => p.hasRecipe ? 'مسجلة' : 'ناقصة', cell: _recipe),
          GridColumn(
            'الحالة',
            (p) => p.active ? 'متاح' : 'موقوف',
            cell: (p) => p.active ? const Status('متاح', positive) : const Status('موقوف', muted),
          ),
        ],
        entry: (p) => EntryRow(
          title: p.name,
          subtitle: [p.hasRecipe ? 'الوصفة مسجلة' : 'الوصفة ناقصة', if (!p.active) 'موقوف'].join('، '),
          value: p.salePrice > 0 ? money(p.salePrice) : 'بدون سعر',
          valueColor: p.salePrice > 0 ? null : warning,
        ),
      ),
    );
  }

  static Status _recipe(ProductStock p) =>
      p.hasRecipe ? const Status('مسجلة', positive) : const Status('ناقصة', warning);
}

class ProductForm extends StatelessWidget {
  const ProductForm({super.key, this.product});

  final ProductStock? product;

  @override
  Widget build(BuildContext context) {
    return FormLoader(
      load: () =>
          (Api.materials(), product == null ? Future.value(<RecipeItem>[]) : Api.recipe(product!.id)).wait,
      builder: (data) => _ProductEditor(product, data.$1, data.$2),
    );
  }
}

class _Ingredient {
  _Ingredient(this.material, {double? qty, double? yieldQty})
    : qty = TextEditingController(text: qty == null ? '' : plain(qty)),
      yieldQty = TextEditingController(text: yieldQty == null ? '' : plain(yieldQty));

  final MaterialStock material;
  final TextEditingController qty;
  final TextEditingController yieldQty;

  double? get perUnit {
    final q = parseNumber(qty.text);
    final y = parseNumber(yieldQty.text);
    return q == null || y == null || q <= 0 || y <= 0 ? null : q / y;
  }

  double get cost => (perUnit ?? 0) * material.unitCost;

  void dispose() {
    qty.dispose();
    yieldQty.dispose();
  }
}

class _ProductEditor extends StatefulWidget {
  const _ProductEditor(this.product, this.materials, this.recipe);

  final ProductStock? product;
  final List<MaterialStock> materials;
  final List<RecipeItem> recipe;

  @override
  State<_ProductEditor> createState() => _ProductEditorState();
}

class _ProductEditorState extends State<_ProductEditor> with FormActions {
  late final _name = TextEditingController(text: widget.product?.name);
  late final _price = TextEditingController(
    text: (widget.product?.salePrice ?? 0) > 0 ? plain(widget.product!.salePrice) : '',
  );
  late bool _active = widget.product?.active ?? true;
  late final List<_Ingredient> _items = [
    for (final r in widget.recipe)
      _Ingredient(widget.materials.firstWhere((m) => m.id == r.materialId), qty: r.qty, yieldQty: r.yieldQty),
  ];

  @override
  void dispose() {
    _name.dispose();
    _price.dispose();
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  Future<void> _addIngredient() async {
    final taken = {for (final i in _items) i.material.id};
    final picked = await pickFrom(context, 'اختار الخامة', [
      for (final m in widget.materials)
        if (m.active && !taken.contains(m.id)) Choice(m, m.name, m.unit),
    ]);
    if (picked == null) return;
    final yieldQty = _items.isEmpty ? null : parseNumber(_items.last.yieldQty.text);
    setState(() => _items.add(_Ingredient(picked, yieldQty: yieldQty)));
  }

  void _removeIngredient(_Ingredient item) {
    setState(() => _items.remove(item));
    WidgetsBinding.instance.addPostFrameCallback((_) => item.dispose());
  }

  Future<void> _save() async {
    final price = _price.text.trim().isEmpty ? 0.0 : parseNumber(_price.text);
    if (_name.text.trim().isEmpty) return notify(context, 'اكتب اسم المنتج');
    if (price == null || price < 0) return notify(context, 'سعر البيع غير صحيح');
    final wrong = _items.where((i) => i.perUnit == null).firstOrNull;
    if (wrong != null) return notify(context, 'راجع كمية ${wrong.material.name}');
    final saved = await run(
      () => Api.saveProduct(
        id: widget.product?.id,
        name: _name.text,
        price: price,
        active: _active,
        items: [
          for (final i in _items)
            {
              'material_id': i.material.id,
              'qty': parseNumber(i.qty.text),
              'yield_qty': parseNumber(i.yieldQty.text),
            },
        ],
      ),
      'اتحفظ المنتج',
    );
    if (saved && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final product = widget.product;
    final cost = _items.fold(0.0, (s, i) => s + (i.perUnit ?? 0) * i.material.unitCost);
    final price = parseNumber(_price.text) ?? 0;
    final unpriced = [
      for (final i in _items)
        if (i.material.unitCost == 0) i.material.name,
    ];
    return FormPage(
      title: product == null ? 'منتج جديد' : 'تعديل منتج',
      saving: saving,
      onSave: access.can(Screen.products, product == null ? 'add' : 'edit') ? _save : null,
      onDelete: product == null || !access.can(Screen.products, 'delete')
          ? null
          : () => removeRow('products', product.id),
      children: [
        TextField(
          controller: _name,
          decoration: const InputDecoration(labelText: 'اسم المنتج'),
        ),
        NumberField(controller: _price, label: 'سعر البيع', onChanged: (_) => setState(() {})),
        Panel(
          title: 'الوصفة',
          children: [
            for (final i in _items)
              _IngredientRow(
                key: ObjectKey(i),
                item: i,
                onChanged: () => setState(() {}),
                onRemove: () => _removeIngredient(i),
              ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: TextButton(onPressed: _addIngredient, child: const Text('إضافة خامة للوصفة')),
            ),
          ],
        ),
        if (access.costs && cost > 0)
          Panel(
            children: [
              EntryRow(
                title: 'تكلفة الواحدة بأسعار الخامات الحالية',
                subtitle: unpriced.isEmpty ? null : 'من غير ${unpriced.join('، ')} لأن مالهاش سعر شراء',
                value: money(cost),
                valueNote: price > 0 ? 'ربح ${money(price - cost)}' : null,
              ),
            ],
          ),
        if (product != null)
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('متاح للبيع'),
            subtitle: const Text('لو وقفته مش هيظهر في الإنتاج والبيع'),
            value: _active,
            onChanged: (v) => setState(() => _active = v),
          ),
      ],
    );
  }
}

class _IngredientRow extends StatelessWidget {
  const _IngredientRow({super.key, required this.item, required this.onChanged, required this.onRemove});

  final _Ingredient item;
  final VoidCallback onChanged;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 8, 14, 12),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(item.material.name, style: type(15, weight: strong)),
              ),
              IconButton(tooltip: 'شيل الخامة', onPressed: onRemove, icon: const Icon(Icons.close, size: 20)),
            ],
          ),
          Row(
            children: [
              Expanded(
                child: NumberField(
                  controller: item.qty,
                  label: 'الكمية',
                  suffix: item.material.unit,
                  dense: true,
                  onChanged: (_) => onChanged(),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: NumberField(
                  controller: item.yieldQty,
                  label: 'بتكفي كام واحدة',
                  dense: true,
                  onChanged: (_) => onChanged(),
                ),
              ),
            ],
          ),
          if (access.costs && item.perUnit != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: Text(
                  item.material.unitCost > 0
                      ? 'تكلفتها في الواحدة ${money(item.cost)}، سعر الوحدة (${item.material.unit}) ${money(item.material.unitCost)}'
                      : 'مالهاش سعر شراء مسجل',
                  style: type(13.5, color: item.material.unitCost > 0 ? muted : danger),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
