import 'package:flutter/material.dart';

import '../api.dart';
import '../format.dart';
import '../models.dart';
import '../table.dart';
import '../theme.dart';
import '../widgets.dart';

class CashReportView extends StatelessWidget {
  const CashReportView({super.key});

  @override
  Widget build(BuildContext context) {
    return Loader(
      load: Api.cash,
      builder: (context, cash) => PageList(
        children: [
          Text('من أول حركة مسجلة لحد النهارده', style: type(16, weight: strong)),
          const SizedBox(height: 14),
          FigureStrip([
            Figure('صرفت', money(cash.spent), note: 'كل المشتريات'),
            Figure('حصّلت', money(cash.collected), note: 'كل المبيعات'),
            Figure(
              'الفرق',
              money(cash.difference),
              color: cash.difference < 0 ? danger : positive,
              note: cash.difference < 0 ? 'لسه ماحصّلتش كل اللي صرفته' : 'اللي حصّلته أكتر من اللي صرفته',
            ),
            Figure('عندك في المخزن', money(cash.stock), color: brand, note: 'بسعر التكلفة'),
          ]),
          const SizedBox(height: 18),
          Panel(
            title: 'الخلاصة',
            children: [
              EntryRow(title: 'حصّلت من المبيعات', value: money(cash.collected)),
              EntryRow(title: 'صرفت على المشتريات', value: money(-cash.spent)),
              EntryRow(title: 'خامات موجودة في المخزن', value: money(cash.materials)),
              EntryRow(title: 'منتجات جاهزة لسه متباعتش', value: money(cash.products)),
              if (cash.negativeCount > 0)
                EntryRow(
                  title: 'أرصدة بالسالب محتاجة مراجعة',
                  subtitle: 'عدد الأصناف ${cash.negativeCount}، راجعها من شاشة المخزون',
                  value: money(cash.negative),
                  valueColor: danger,
                ),
              EntryRow(
                title: cash.result < 0 ? 'الخسارة لحد دلوقتي' : 'المكسب لحد دلوقتي',
                subtitle: 'اللي حصّلته + اللي في المخزن - اللي صرفته',
                value: money(cash.result),
                valueColor: cash.result < 0 ? danger : positive,
              ),
            ],
          ),
          const SizedBox(height: 2),
          _months(cash.months),
          const SizedBox(height: 12),
          Text(
            'المصروف هنا هو مشتريات الخامات المسجلة بس، من غير الغاز والتوصيل وأي مصاريف تانية.',
            style: type(13.5, color: muted),
          ),
        ],
      ),
    );
  }

  Widget _months(List<CashMonth> months) {
    double sum(List<CashMonth> rows, double Function(CashMonth m) of) => rows.fold(0, (s, m) => s + of(m));
    Color color(double value) => value < 0 ? danger : positive;
    return TableView<CashMonth>(
      embedded: true,
      title: 'شهر بشهر',
      rows: months,
      search: (m) => monthLabel(m.month),
      searchLabel: 'ابحث عن شهر',
      empty: 'مفيش مشتريات أو مبيعات مسجلة',
      columns: [
        GridColumn('الشهر', (m) => m.month, show: (m) => monthLabel(m.month), flex: 3, bold: true),
        GridColumn('صرفت', (m) => m.spent, total: (r) => money(sum(r, (m) => m.spent))),
        GridColumn('حصّلت', (m) => m.collected, total: (r) => money(sum(r, (m) => m.collected))),
        GridColumn(
          'الفرق',
          (m) => m.difference,
          bold: true,
          color: (m) => color(m.difference),
          total: (r) => money(sum(r, (m) => m.difference)),
        ),
      ],
      entry: (m) => CompactFigures(
        title: monthLabel(m.month),
        figures: [
          Figure('صرفت', money(m.spent)),
          Figure('حصّلت', money(m.collected)),
          Figure('الفرق', money(m.difference), color: color(m.difference)),
        ],
      ),
    );
  }
}
