import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class StockPage extends StatelessWidget {
  const StockPage({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Column(
        children: [
          const Material(
            color: Colors.white,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'مخزن الخامات'),
                  Tab(text: 'المنتجات الجاهزة'),
                ],
              ),
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                Loader(load: Api.materials, builder: (_, rows) => _materials(rows)),
                Loader(load: Api.products, builder: (_, rows) => _products(rows)),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static Status _materialStatus(MaterialStock m) {
    if (m.balanceQty < -0.0005) return const Status('بالسالب', danger);
    if (m.balanceQty.abs() <= 0.0005) return Status(m.boughtQty > 0 ? 'خلصت' : 'لسه متشترتش', muted);
    if (m.isShort) return const Status('قربت تخلص', warning);
    return const Status('متوفرة', positive);
  }

  static Status _productStatus(ProductStock p) {
    if (p.balanceQty < -0.0005) return const Status('بالسالب', danger);
    if (p.balanceQty.abs() <= 0.0005) return const Status('مفيش رصيد', muted);
    return const Status('جاهز للبيع', positive);
  }

  Widget _materials(List<MaterialStock> all) {
    final rows = [
      for (final m in all)
        if (m.active || m.balanceQty.abs() > 0.0005) m,
    ];
    double sum(double Function(MaterialStock m) of) => rows.fold(0, (s, m) => s + of(m));
    final negative = rows.where((m) => m.balanceQty < -0.0005).length;
    return TableView<MaterialStock>(
      rows: rows,
      notice: negative == 0
          ? null
          : 'خامات بالسالب ($negative): المسجل إنك استخدمت منها أكتر من اللي اشتريته. '
                'السبب غالباً شراء متسجلش، أو وحدة مختلفة زي شراء بالكيلو ووصفة بالجرام.',
      filters: [
        TableFilter('متوفر', (m) => m.balanceQty > 0.0005),
        TableFilter('غير متوفر', (m) => m.balanceQty <= 0.0005),
        if (negative > 0) TableFilter('بالسالب', (m) => m.balanceQty < -0.0005),
      ],
      search: (m) => m.name,
      searchLabel: 'ابحث عن خامة',
      empty: 'مفيش خامات مسجلة',
      figures: !access.costs
          ? const []
          : [
              Figure('قيمة المشتريات', money(sum((m) => m.boughtValue))),
              Figure('قيمة المستخدم', money(sum((m) => m.usedValue))),
              Figure('قيمة الباقي', money(sum((m) => m.balanceValue)), color: brand),
            ],
      columns: [
        GridColumn('الخامة', (m) => m.name, flex: 3, bold: true),
        GridColumn('الوحدة', (m) => m.unit, flex: 2, hideBelow: 860),
        GridColumn('المشترى', (m) => m.boughtQty, show: (m) => quantity(m.boughtQty)),
        GridColumn('المستخدم', (m) => m.usedQty, show: (m) => quantity(m.usedQty)),
        GridColumn('جرد وتالف', (m) => m.adjustedQty, show: (m) => quantity(m.adjustedQty), hideBelow: 960),
        GridColumn(
          'الباقي',
          (m) => m.balanceQty,
          show: (m) => quantity(m.balanceQty),
          bold: true,
          color: (m) => m.isShort ? danger : null,
        ),
        if (access.costs) GridColumn('تكلفة الوحدة', (m) => m.unitCost, hideBelow: 860),
        if (access.costs)
          GridColumn(
            'قيمة الباقي',
            (m) => m.balanceValue,
            total: (rows) => money(rows.fold(0, (s, m) => s + m.balanceValue)),
          ),
        GridColumn('الحالة', (m) => _materialStatus(m).text, flex: 3, cell: _materialStatus),
      ],
      entry: (m) => CompactFigures(
        title: m.name,
        status: _materialStatus(m),
        figures: [
          Figure('المشترى', quantity(m.boughtQty)),
          Figure('المستخدم', quantity(m.usedQty)),
          Figure('الباقي (${m.unit})', quantity(m.balanceQty), color: m.isShort ? danger : null),
          if (access.costs) Figure('قيمته', money(m.balanceValue)),
        ],
      ),
    );
  }

  Widget _products(List<ProductStock> all) {
    final rows = [
      for (final p in all)
        if (p.active || p.balanceQty.abs() > 0.0005) p,
    ];
    final ready = rows.where((p) => p.balanceQty > 0);
    final negative = rows.where((p) => p.balanceQty < -0.0005).length;
    return TableView<ProductStock>(
      rows: rows,
      notice: negative == 0
          ? null
          : 'منتجات بالسالب ($negative): المسجل إنك بعت منها أكتر من اللي أنتجته. '
                'السبب غالباً إنتاج متسجلش.',
      filters: [
        TableFilter('متوفر', (p) => p.balanceQty > 0.0005),
        TableFilter('غير متوفر', (p) => p.balanceQty <= 0.0005),
        if (negative > 0) TableFilter('بالسالب', (p) => p.balanceQty < -0.0005),
      ],
      search: (p) => p.name,
      searchLabel: 'ابحث عن منتج',
      empty: 'مفيش منتجات مسجلة',
      figures: [
        if (access.costs) Figure('تكلفة الجاهز', money(rows.fold(0, (s, p) => s + p.balanceValue))),
        Figure(
          'قيمته بسعر البيع',
          money(ready.fold(0, (s, p) => s + p.balanceQty * p.salePrice)),
          color: brand,
          note: ready.any((p) => p.salePrice == 0) ? 'فيه منتجات من غير سعر بيع' : null,
        ),
      ],
      columns: [
        GridColumn('المنتج', (p) => p.name, flex: 4, bold: true),
        GridColumn('اتعمل', (p) => p.producedQty, show: (p) => quantity(p.producedQty)),
        GridColumn('اتباع', (p) => p.soldQty, show: (p) => quantity(p.soldQty)),
        GridColumn('جرد وتالف', (p) => p.adjustedQty, show: (p) => quantity(p.adjustedQty), hideBelow: 860),
        GridColumn(
          'الباقي',
          (p) => p.balanceQty,
          show: (p) => quantity(p.balanceQty),
          bold: true,
          color: (p) => p.balanceQty < 0 ? danger : null,
        ),
        if (access.costs)
          GridColumn(
            'تكلفة الباقي',
            (p) => p.balanceValue,
            total: (rows) => money(rows.fold(0, (s, p) => s + p.balanceValue)),
          ),
        GridColumn('الحالة', (p) => _productStatus(p).text, flex: 3, cell: _productStatus),
      ],
      entry: (p) => CompactFigures(
        title: p.name,
        status: _productStatus(p),
        figures: [
          Figure('اتعمل', quantity(p.producedQty)),
          Figure('اتباع', quantity(p.soldQty)),
          Figure('الباقي', quantity(p.balanceQty), color: p.balanceQty < 0 ? danger : null),
          if (access.costs) Figure('تكلفته', money(p.balanceValue)),
        ],
      ),
    );
  }
}
