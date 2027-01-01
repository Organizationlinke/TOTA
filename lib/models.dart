typedef Json = Map<String, dynamic>;

double _num(dynamic v) => v == null ? 0 : (v as num).toDouble();

class Lookup {
  Lookup.fromJson(Json j) : id = j['id'] as int, name = j['name'] as String;

  final int id;
  final String name;
}

class MaterialStock {
  MaterialStock.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      unit = j['unit'] as String,
      minQty = _num(j['min_qty']),
      active = j['is_active'] as bool,
      boughtQty = _num(j['bought_qty']),
      boughtValue = _num(j['bought_value']),
      usedQty = _num(j['used_qty']),
      usedValue = _num(j['used_value']),
      adjustedQty = _num(j['adjusted_qty']),
      balanceQty = _num(j['balance_qty']),
      balanceValue = _num(j['balance_qty']).abs() < 0.0005 ? 0 : _num(j['balance_value']),
      lastPrice = _num(j['last_price']);

  final int id;
  final String name;
  final String unit;
  final double minQty;
  final bool active;
  final double boughtQty;
  final double boughtValue;
  final double usedQty;
  final double usedValue;
  final double adjustedQty;
  final double balanceQty;
  final double balanceValue;
  final double lastPrice;

  bool get isShort => balanceQty < -0.0005 || (minQty > 0 && balanceQty <= minQty);

  double get unitCost => balanceQty > 0.0005 && balanceValue > 0 ? balanceValue / balanceQty : lastPrice;
}

class ProductStock {
  ProductStock.fromJson(Json j)
    : id = j['id'] as int,
      name = j['name'] as String,
      salePrice = _num(j['sale_price']),
      active = j['is_active'] as bool,
      producedQty = _num(j['produced_qty']),
      soldQty = _num(j['sold_qty']),
      adjustedQty = _num(j['adjusted_qty']),
      balanceQty = _num(j['balance_qty']),
      balanceValue = _num(j['balance_value']),
      hasRecipe = j['has_recipe'] as bool;

  final int id;
  final String name;
  final double salePrice;
  final bool active;
  final double producedQty;
  final double soldQty;
  final double adjustedQty;
  final double balanceQty;
  final double balanceValue;
  final bool hasRecipe;
}

class RecipeItem {
  RecipeItem.fromJson(Json j)
    : materialId = j['material_id'] as int,
      qty = _num(j['qty']),
      yieldQty = _num(j['yield_qty']);

  final int materialId;
  final double qty;
  final double yieldQty;
}

class Purchase {
  Purchase.fromJson(Json j)
    : id = j['id'] as int,
      date = DateTime.parse(j['purchase_date'] as String),
      materialId = j['material_id'] as int,
      materialName = j['material_name'] as String,
      unit = j['unit'] as String,
      qty = _num(j['qty']),
      total = _num(j['total']),
      note = j['note'] as String?;

  final int id;
  final DateTime date;
  final int materialId;
  final String materialName;
  final String unit;
  final double qty;
  final double total;
  final String? note;
}

class ProductionItem {
  ProductionItem.fromJson(Json j)
    : materialId = j['material_id'] as int,
      planned = _num(j['planned_qty']),
      qty = _num(j['qty']),
      cost = _num(j['cost']);

  final int materialId;
  final double planned;
  final double qty;
  final double cost;
}

class Production {
  Production.fromJson(Json j)
    : id = j['id'] as int,
      date = DateTime.parse(j['production_date'] as String),
      productId = j['product_id'] as int,
      productName = j['product_name'] as String,
      qty = _num(j['qty']),
      note = j['note'] as String?,
      items = [for (final i in j['items'] as List) ProductionItem.fromJson(i as Json)];

  final int id;
  final DateTime date;
  final int productId;
  final String productName;
  final double qty;
  final String? note;
  final List<ProductionItem> items;

  double get cost => items.fold(0, (sum, i) => sum + i.cost);
}

class Sale {
  Sale.fromJson(Json j)
    : id = j['id'] as int,
      date = DateTime.parse(j['sale_date'] as String),
      productId = j['product_id'] as int,
      productName = j['product_name'] as String,
      qty = _num(j['qty']),
      price = _num(j['price']),
      total = _num(j['total']),
      cost = _num(j['cost']),
      note = j['note'] as String?;

  final int id;
  final DateTime date;
  final int productId;
  final String productName;
  final double qty;
  final double price;
  final double total;
  final double cost;
  final String? note;
}

class CashMonth {
  CashMonth.fromJson(Json j)
    : month = DateTime.parse(j['month'] as String),
      spent = _num(j['spent']),
      collected = _num(j['collected']);

  final DateTime month;
  final double spent;
  final double collected;

  double get difference => collected - spent;
}

class CashReport {
  CashReport.fromJson(Json j)
    : materials = _num(j['materials']),
      products = _num(j['products']),
      negative = _num(j['negative']),
      negativeCount = j['negative_count'] as int,
      months = [for (final m in (j['months'] as List).reversed) CashMonth.fromJson(m as Json)];

  final double materials;
  final double products;
  final double negative;
  final int negativeCount;
  final List<CashMonth> months;

  double get spent => months.fold(0, (s, m) => s + m.spent);
  double get collected => months.fold(0, (s, m) => s + m.collected);
  double get difference => collected - spent;
  double get stock => materials + products;
  double get result => difference + stock + negative;
}

class DaySales {
  DaySales.fromJson(Json j)
    : day = DateTime.parse(j['day'] as String),
      sales = _num(j['sales']),
      cost = _num(j['cost']);

  final DateTime day;
  final double sales;
  final double cost;
}

class Adjustment {
  Adjustment.fromJson(Json j)
    : id = j['id'] as int,
      date = DateTime.parse(j['adjustment_date'] as String),
      itemName = j['item_name'] as String,
      isMaterial = j['is_material'] as bool,
      reason = j['reason'] as String,
      qtyChange = _num(j['qty_change']),
      cost = _num(j['cost']),
      note = j['note'] as String?;

  final int id;
  final DateTime date;
  final String itemName;
  final bool isMaterial;
  final String reason;
  final double qtyChange;
  final double cost;
  final String? note;
}

class Reason {
  Reason.fromJson(Json j) : id = j['id'] as int, name = j['name'] as String, isCount = j['is_count'] as bool;

  final int id;
  final String name;
  final bool isCount;
}

class ProductReport {
  ProductReport.fromJson(Json j)
    : name = j['name'] as String,
      producedQty = _num(j['produced_qty']),
      soldQty = _num(j['sold_qty']),
      sales = _num(j['sales_value']),
      cost = _num(j['sales_cost']),
      profit = _num(j['profit']);

  final String name;
  final double producedQty;
  final double soldQty;
  final double sales;
  final double cost;
  final double profit;
}

class MaterialReport {
  MaterialReport.fromJson(Json j)
    : name = j['name'] as String,
      unit = j['unit'] as String,
      boughtQty = _num(j['bought_qty']),
      boughtValue = _num(j['bought_value']),
      usedQty = _num(j['used_qty']),
      usedValue = _num(j['used_value']);

  final String name;
  final String unit;
  final double boughtQty;
  final double boughtValue;
  final double usedQty;
  final double usedValue;
}

class PeriodReport {
  PeriodReport(this.products, this.materials, this.losses);

  final List<ProductReport> products;
  final List<MaterialReport> materials;
  final double losses;

  double get sales => products.fold(0, (s, p) => s + p.sales);
  double get cost => products.fold(0, (s, p) => s + p.cost);
  double get purchases => materials.fold(0, (s, m) => s + m.boughtValue);
  double get used => materials.fold(0, (s, m) => s + m.usedValue);
  double get profit => sales - cost - losses;
}
