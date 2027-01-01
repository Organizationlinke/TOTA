import 'package:flutter/material.dart';

import '../access.dart';
import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';
import 'cash.dart';

Widget productReportTable(List<ProductReport> rows, String title) {
  double sum(List<ProductReport> rows, double Function(ProductReport p) of) =>
      rows.fold(0, (s, p) => s + of(p));
  double margin(ProductReport p) => p.sales > 0 ? p.profit / p.sales : 0;
  return TableView<ProductReport>(
    embedded: true,
    title: title,
    rows: rows,
    search: (p) => p.name,
    searchLabel: 'ابحث عن منتج',
    empty: 'مفيش إنتاج أو بيع في الفترة دي',
    columns: [
      GridColumn('المنتج', (p) => p.name, flex: 4, bold: true),
      GridColumn('الإنتاج', (p) => p.producedQty, show: (p) => quantity(p.producedQty), hideBelow: 860),
      GridColumn('المباع', (p) => p.soldQty, show: (p) => quantity(p.soldQty)),
      GridColumn('المبيعات', (p) => p.sales, total: (r) => money(sum(r, (p) => p.sales))),
      if (access.costs) GridColumn('التكلفة', (p) => p.cost, total: (r) => money(sum(r, (p) => p.cost))),
      if (access.costs)
        GridColumn(
          'الربح',
          (p) => p.profit,
          bold: true,
          color: (p) => p.profit < 0 ? danger : (p.profit > 0 ? positive : null),
          total: (r) => money(sum(r, (p) => p.profit)),
        ),
      if (access.costs)
        GridColumn('هامش الربح', margin, flex: 3, cell: (p) => MarginBar(p.sales > 0 ? margin(p) : null)),
    ],
    entry: (p) => CompactFigures(
      title: p.name,
      figures: [
        Figure('المباع', quantity(p.soldQty)),
        Figure('المبيعات', money(p.sales)),
        if (access.costs) Figure('التكلفة', money(p.cost)),
        if (access.costs) Figure('الربح', money(p.profit), color: p.profit < 0 ? danger : positive),
      ],
    ),
  );
}

class MarginBar extends StatelessWidget {
  const MarginBar(this.margin, {super.key});

  final double? margin;

  @override
  Widget build(BuildContext context) {
    final value = margin;
    if (value == null) return Text('لا يوجد بيع', style: type(13.5, color: muted));
    return Row(
      children: [
        SizedBox(
          width: 46,
          child: Text(
            percent(value),
            style: type(14, weight: strong, color: value < 0 ? danger : ink),
          ),
        ),
        Expanded(
          child: LinearProgressIndicator(
            value: value.clamp(0, 1).toDouble(),
            minHeight: 6,
            color: brand,
            backgroundColor: brandSoft,
          ),
        ),
      ],
    );
  }
}

class ReportsPage extends StatelessWidget {
  const ReportsPage({super.key});

  @override
  Widget build(BuildContext context) {
    if (!access.costs) return const _PeriodReports();
    return const DefaultTabController(
      length: 2,
      child: Column(
        children: [
          Material(
            color: Colors.white,
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: TabBar(
                isScrollable: true,
                tabAlignment: TabAlignment.start,
                tabs: [
                  Tab(text: 'حركة الفلوس'),
                  Tab(text: 'الأرباح والخامات'),
                ],
              ),
            ),
          ),
          Expanded(child: TabBarView(children: [CashReportView(), _PeriodReports()])),
        ],
      ),
    );
  }
}

class _PeriodReports extends StatefulWidget {
  const _PeriodReports();

  @override
  State<_PeriodReports> createState() => _PeriodReportsState();
}

class _PeriodReportsState extends State<_PeriodReports> {
  DateTimeRange _range = DateTimeRange(start: monthStart(today()), end: monthEnd(today()));

  Future<void> _custom() async {
    final picked = await showDateRangePicker(
      context: context,
      initialDateRange: _range,
      firstDate: DateTime(2020),
      lastDate: DateTime(DateTime.now().year + 1, 12, 31),
      builder: (context, child) => isWide(context)
          ? Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480, maxHeight: 640),
                child: ClipRRect(borderRadius: BorderRadius.circular(10), child: child),
              ),
            )
          : child!,
    );
    if (picked != null) setState(() => _range = picked);
  }

  @override
  Widget build(BuildContext context) {
    final now = today();
    final lastMonth = DateTime(now.year, now.month - 1);
    final presets = [
      ('النهارده', DateTimeRange(start: now, end: now)),
      ('الشهر ده', DateTimeRange(start: monthStart(now), end: monthEnd(now))),
      ('الشهر اللي فات', DateTimeRange(start: lastMonth, end: monthEnd(lastMonth))),
      ('السنة دي', DateTimeRange(start: DateTime(now.year), end: DateTime(now.year, 12, 31))),
    ];
    final custom = !presets.any((p) => p.$2 == _range);
    return Loader(
      dependency: _range,
      load: () => Api.report(_range.start, _range.end),
      builder: (context, report) => PageList(
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              for (final (label, range) in presets)
                _RangeButton(label, range == _range, () => setState(() => _range = range)),
              _RangeButton('فترة تانية', custom, _custom),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8),
                child: Text(
                  'من ${dateLabel(_range.start)} إلى ${dateLabel(_range.end)}',
                  style: type(14, color: muted),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          FigureStrip([
            if (access.costs)
              Figure(
                'صافي الربح',
                money(report.profit),
                color: report.profit < 0 ? danger : positive,
                note: report.sales > 0 ? '${percent(report.profit / report.sales)} من المبيعات' : null,
              ),
            Figure('المبيعات', money(report.sales)),
            if (access.costs) Figure('تكلفة المباع', money(report.cost)),
            if (access.costs) Figure('تالف وفروق جرد', money(report.losses)),
            if (access.costs) Figure('المشتريات', money(report.purchases)),
          ]),
          const SizedBox(height: 18),
          productReportTable(report.products, 'ربحية المنتجات'),
          const SizedBox(height: 18),
          _materials(report.materials),
        ],
      ),
    );
  }

  Widget _materials(List<MaterialReport> rows) {
    return TableView<MaterialReport>(
      embedded: true,
      title: 'حركة الخامات',
      rows: rows,
      search: (m) => m.name,
      searchLabel: 'ابحث عن خامة',
      empty: 'مفيش حركة خامات في الفترة دي',
      columns: [
        GridColumn('الخامة', (m) => m.name, flex: 3, bold: true),
        GridColumn('الوحدة', (m) => m.unit),
        GridColumn('كمية المشترى', (m) => m.boughtQty, show: (m) => quantity(m.boughtQty)),
        if (access.costs)
          GridColumn(
            'قيمة المشترى',
            (m) => m.boughtValue,
            total: (r) => money(r.fold(0, (s, m) => s + m.boughtValue)),
          ),
        GridColumn('كمية المستخدم', (m) => m.usedQty, show: (m) => quantity(m.usedQty)),
        if (access.costs)
          GridColumn(
            'قيمة المستخدم',
            (m) => m.usedValue,
            total: (r) => money(r.fold(0, (s, m) => s + m.usedValue)),
          ),
      ],
      entry: (m) => CompactFigures(
        title: '${m.name} (${m.unit})',
        figures: [
          Figure('المشترى', quantity(m.boughtQty)),
          if (access.costs) Figure('قيمته', money(m.boughtValue)),
          Figure('المستخدم', quantity(m.usedQty)),
          if (access.costs) Figure('قيمته', money(m.usedValue)),
        ],
      ),
    );
  }
}

class _RangeButton extends StatelessWidget {
  const _RangeButton(this.label, this.selected, this.onPressed);

  final String label;
  final bool selected;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, 40),
        padding: const EdgeInsets.symmetric(horizontal: 14),
        backgroundColor: selected ? brandSoft : Colors.white,
        foregroundColor: selected ? brand : ink,
        side: BorderSide(color: selected ? brand : lineStrong),
      ),
      onPressed: onPressed,
      child: Text(label),
    );
  }
}
