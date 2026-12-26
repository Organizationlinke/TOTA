import 'package:flutter/material.dart';

import 'format.dart';
import 'theme.dart';

final selectedMonth = ValueNotifier<DateTime>(monthStart(today()));

class MonthScope extends StatelessWidget {
  const MonthScope({super.key, required this.builder});

  final Widget Function(DateTime month) builder;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder(valueListenable: selectedMonth, builder: (_, month, _) => builder(month));
  }
}

class MonthPicker extends StatelessWidget {
  const MonthPicker({super.key});

  void _shift(int by) {
    final m = selectedMonth.value;
    selectedMonth.value = DateTime(m.year, m.month + by);
  }

  Future<void> _choose(BuildContext context) async {
    final picked = await showDialog<DateTime>(
      context: context,
      builder: (_) => _MonthDialog(selectedMonth.value),
    );
    if (picked != null) selectedMonth.value = picked;
  }

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: lineStrong),
      ),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        height: 42,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'الشهر السابق',
              icon: const Icon(Icons.chevron_left, size: 20),
              onPressed: () => _shift(-1),
            ),
            InkWell(
              onTap: () => _choose(context),
              child: SizedBox(
                width: 124,
                height: 42,
                child: Center(
                  child: MonthScope(
                    builder: (m) => Text(monthLabel(m), style: type(15, weight: strong)),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'الشهر التالي',
              icon: const Icon(Icons.chevron_right, size: 20),
              onPressed: () => _shift(1),
            ),
          ],
        ),
      ),
    );
  }
}

class _MonthDialog extends StatefulWidget {
  const _MonthDialog(this.current);

  final DateTime current;

  @override
  State<_MonthDialog> createState() => _MonthDialogState();
}

class _MonthDialogState extends State<_MonthDialog> {
  late int _year = widget.current.year;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      child: SizedBox(
        width: 340,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    tooltip: 'السنة السابقة',
                    icon: const Icon(Icons.chevron_left),
                    onPressed: () => setState(() => _year--),
                  ),
                  Text('$_year', style: type(18, weight: strong)),
                  IconButton(
                    tooltip: 'السنة التالية',
                    icon: const Icon(Icons.chevron_right),
                    onPressed: () => setState(() => _year++),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (var row = 0; row < 4; row++)
                Row(children: [for (var col = 0; col < 3; col++) Expanded(child: _month(row * 3 + col + 1))]),
            ],
          ),
        ),
      ),
    );
  }

  Widget _month(int number) {
    final date = DateTime(_year, number);
    final current = date == widget.current;
    return Padding(
      padding: const EdgeInsets.all(3),
      child: TextButton(
        style: TextButton.styleFrom(
          minimumSize: const Size(0, 44),
          backgroundColor: current ? brand : null,
          foregroundColor: current ? Colors.white : ink,
        ),
        onPressed: () => Navigator.pop(context, date),
        child: Text(monthName(number)),
      ),
    );
  }
}
