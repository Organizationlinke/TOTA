import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../chart.dart';
import '../format.dart';
import '../models.dart';
import '../period.dart';
import '../theme.dart';
import '../widgets.dart';
import 'purchases.dart';
import 'reports.dart';
import 'sales.dart';

class HomePage extends StatelessWidget {
  const HomePage({super.key});

  static Future<_HomeData> _load(DateTime month) async {
    final previous = DateTime(month.year, month.month - 1);
    final (report, before, sales, materials, products) = await (
      Api.report(month, monthEnd(month)),
      Api.report(previous, monthEnd(previous)),
      Api.days(month, monthEnd(month)),
      Api.materials(),
      Api.products(),
    ).wait;
    return _HomeData(month, report, before, sales, materials, products);
  }

  @override
  Widget build(BuildContext context) {
    return MonthScope(
      builder: (month) => Loader(
        dependency: month,
        load: () => _load(month),
        builder: (context, data) => LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 860 ? _wide(context, data) : _narrow(context, data),
        ),
      ),
    );
  }

  Widget _wide(BuildContext context, _HomeData data) {
    return PageList(
      children: [
        FigureStrip(data.figures),
        const SizedBox(height: 18),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(flex: 7, child: _chart(data)),
            const SizedBox(width: 18),
            Expanded(flex: 4, child: _shortages(context, data, limit: 4)),
          ],
        ),
        const SizedBox(height: 2),
        _readyStrip(context, data),
        const SizedBox(height: 2),
        productReportTable(data.report.products, 'أداء المنتجات في ${monthLabel(data.month)}'),
      ],
    );
  }

  Widget _narrow(BuildContext context, _HomeData data) {
    return PageList(
      children: [
        FigureStrip(data.figures),
        const SizedBox(height: 16),
        _shortages(context, data),
        _chart(data),
        _ready(context, data),
        productReportTable(data.report.products, 'أداء المنتجات في ${monthLabel(data.month)}'),
      ],
    );
  }

  Widget _chart(_HomeData data) {
    return Panel(
      title: 'المبيعات اليومية',
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
          child: data.sales.isEmpty
              ? const SizedBox(height: 230, child: Center(child: EmptyNote('مفيش مبيعات مسجلة في الشهر ده')))
              : DailySalesChart(points: data.days),
        ),
      ],
    );
  }

  Widget _shortages(BuildContext context, _HomeData data, {int limit = 6}) {
    final all = data.shortages;
    final short = all.take(limit).toList();
    return Panel(
      title: 'خامات محتاجة شراء',
      children: [
        if (short.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('كل الخامات رصيدها كافي', style: type(14.5, color: muted)),
          ),
        for (final m in short)
          EntryRow(
            title: m.name,
            subtitle: m.balanceQty < 0 ? 'المستخدم أكتر من المشترى المسجل' : 'وصلت للحد الأدنى',
            value: '${quantity(m.balanceQty)} ${m.unit}',
            valueColor: danger,
            onTap: access.can(Screen.purchases, 'add')
                ? () => openPage(context, PurchaseForm(materialId: m.id))
                : null,
          ),
        if (all.length > limit)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            child: Text('وكمان ${all.length - limit} في شاشة المخزون', style: type(13.5, color: muted)),
          ),
      ],
    );
  }

  Widget _readyStrip(BuildContext context, _HomeData data) {
    return Panel(
      title: 'المنتجات الجاهزة للبيع',
      children: [
        if (data.ready.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('مفيش منتجات جاهزة دلوقتي', style: type(14.5, color: muted)),
          )
        else
          Wrap(
            children: [
              for (final p in data.ready)
                InkWell(
                  onTap: access.can(Screen.sales, 'add')
                      ? () => openPage(context, SaleForm(productId: p.id))
                      : null,
                  child: Padding(
                    padding: const EdgeInsetsDirectional.fromSTEB(16, 12, 28, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.name, style: type(14, color: muted)),
                        Text(
                          quantity(p.balanceQty),
                          style: type(20, weight: FontWeight.w700, color: p.balanceQty < 0 ? danger : ink),
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
      ],
    );
  }

  Widget _ready(BuildContext context, _HomeData data) {
    return Panel(
      title: 'المنتجات الجاهزة للبيع',
      children: [
        if (data.ready.isEmpty)
          Padding(
            padding: const EdgeInsets.all(16),
            child: Text('مفيش منتجات جاهزة دلوقتي', style: type(14.5, color: muted)),
          ),
        for (final p in data.ready)
          EntryRow(
            title: p.name,
            value: quantity(p.balanceQty),
            valueColor: p.balanceQty < 0 ? danger : null,
            onTap: access.can(Screen.sales, 'add')
                ? () => openPage(context, SaleForm(productId: p.id))
                : null,
          ),
      ],
    );
  }
}

class _HomeData {
  _HomeData(this.month, this.report, this.before, this.sales, this.materials, this.products);

  final DateTime month;
  final PeriodReport report;
  final PeriodReport before;
  final List<DaySales> sales;
  final List<MaterialStock> materials;
  final List<ProductStock> products;

  List<MaterialStock> get shortages => [
    for (final m in materials)
      if (m.active && m.isShort) m,
  ];

  List<ProductStock> get ready => [
    for (final p in products)
      if (p.balanceQty.abs() > 0.0005) p,
  ];

  late final List<DayPoint> days = [
    for (var d = 1; d <= monthEnd(month).day; d++) _day(DateTime(month.year, month.month, d)),
  ];

  DayPoint _day(DateTime day) {
    final row = sales.where((s) => s.day == day).firstOrNull;
    if (row == null) return DayPoint(day, 0, 0);
    return DayPoint(day, row.sales, access.costs ? row.sales - row.cost : null);
  }

  String? _change(double now, double old) {
    if (old <= 0) return null;
    final change = (now - old) / old;
    final name = monthName(month.month == 1 ? 12 : month.month - 1);
    if (change.abs() < 0.005) return 'زي $name';
    return '${change > 0 ? 'أعلى' : 'أقل'} من $name بـ ${percent(change.abs())}';
  }

  List<Figure> get figures => [
    Figure('المبيعات', money(report.sales), note: _change(report.sales, before.sales)),
    if (access.costs)
      Figure(
        'صافي الربح',
        money(report.profit),
        color: report.profit < 0 ? danger : positive,
        note: report.sales > 0 ? '${percent(report.profit / report.sales)} من المبيعات' : null,
      ),
    if (access.costs) Figure('تكلفة المباع', money(report.cost)),
    if (access.costs)
      Figure('المشتريات', money(report.purchases), note: _change(report.purchases, before.purchases)),
    if (access.costs) Figure('قيمة مخزون الخامات', money(materials.fold(0, (s, m) => s + m.balanceValue))),
  ];
}
