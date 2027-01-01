import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'format.dart';
import 'theme.dart';
import 'widgets.dart';

class GridColumn<T> {
  const GridColumn(
    this.label,
    this.value, {
    this.show,
    this.flex = 2,
    this.total,
    this.color,
    this.bold = false,
    this.cell,
    this.hideBelow = 0,
  });

  final String label;
  final Object Function(T row) value;
  final String Function(T row)? show;
  final int flex;
  final String Function(List<T> rows)? total;
  final Color? Function(T row)? color;
  final bool bold;
  final Widget Function(T row)? cell;
  final double hideBelow;

  String text(T row) {
    if (show != null) return show!(row);
    final v = value(row);
    return switch (v) {
      num() => money(v),
      DateTime() => dateLabel(v),
      _ => '$v',
    };
  }

  String raw(T row) {
    final v = value(row);
    return switch (v) {
      num() => plain(v),
      DateTime() => isoDate(v),
      _ => '$v'.replaceAll(RegExp(r'[\t\r\n]+'), ' '),
    };
  }
}

class TableFilter<T> {
  const TableFilter(this.label, this.test);

  final String label;
  final bool Function(T row) test;
}

class TableView<T> extends StatefulWidget {
  const TableView({
    super.key,
    required this.rows,
    required this.columns,
    required this.search,
    required this.entry,
    required this.empty,
    this.searchLabel = 'بحث',
    this.title,
    this.onTap,
    this.dayOf,
    this.figures = const [],
    this.embedded = false,
    this.sortColumn,
    this.ascending = true,
    this.filters = const [],
    this.notice,
  });

  final List<T> rows;
  final List<GridColumn<T>> columns;
  final String Function(T row) search;
  final Widget Function(T row) entry;
  final String empty;
  final String searchLabel;
  final String? title;
  final void Function(T row)? onTap;
  final DateTime Function(T row)? dayOf;
  final List<Figure> figures;
  final bool embedded;
  final int? sortColumn;
  final bool ascending;
  final List<TableFilter<T>> filters;
  final String? notice;

  @override
  State<TableView<T>> createState() => _TableViewState<T>();
}

class _TableViewState<T> extends State<TableView<T>> {
  String _query = '';
  int? _filter;
  late int? _sort = widget.sortColumn;
  late bool _ascending = widget.ascending;

  List<T> get _rows {
    final q = _query.trim();
    final test = _filter == null ? null : widget.filters[_filter!].test;
    final rows = [
      for (final r in widget.rows)
        if ((test == null || test(r)) && (q.isEmpty || widget.search(r).contains(q))) r,
    ];
    final sort = _sort;
    if (sort == null) return rows;
    final value = widget.columns[sort].value;
    final order = _ascending ? 1 : -1;
    final indexed = rows.indexed.toList()
      ..sort((a, b) {
        final result = (value(a.$2) as Comparable<Object?>).compareTo(value(b.$2));
        return result == 0 ? a.$1.compareTo(b.$1) : result * order;
      });
    return [for (final (_, r) in indexed) r];
  }

  void _sortBy(int index) => setState(() {
    if (_sort == index) {
      _ascending = !_ascending;
    } else {
      _sort = index;
      _ascending = widget.rows.isEmpty || widget.columns[index].value(widget.rows.first) is String;
    }
  });

  Future<void> _copy(List<T> rows) async {
    final lines = [
      [for (final c in widget.columns) c.label].join('\t'),
      for (final r in rows) [for (final c in widget.columns) c.raw(r)].join('\t'),
    ];
    await Clipboard.setData(ClipboardData(text: lines.join('\n')));
    if (mounted) notify(context, 'اتنسخ الجدول، افتح إكسل والصقه');
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) => box.maxWidth < 760 ? _compact(context) : _grid(context));
  }

  Widget _searchField() => TextField(
    onChanged: (v) => setState(() => _query = v),
    style: type(14.5),
    decoration: InputDecoration(
      hintText: widget.searchLabel,
      hintStyle: type(14.5, color: muted),
      isDense: true,
      prefixIcon: const Icon(Icons.search, size: 20, color: muted),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(6),
        borderSide: const BorderSide(color: line),
      ),
    ),
  );

  String get _emptyText {
    if (widget.rows.isEmpty) return widget.empty;
    return _query.trim().isEmpty ? 'مفيش أصناف في الاختيار ده' : 'مفيش نتائج للبحث ده';
  }

  Widget _filterBar() {
    Widget option(String label, int count, int? index) {
      final selected = _filter == index;
      return OutlinedButton(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(0, 42),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          backgroundColor: selected ? brandSoft : Colors.white,
          foregroundColor: selected ? brand : ink,
          side: BorderSide(color: selected ? brand : line),
        ),
        onPressed: () => setState(() => _filter = index),
        child: Text('$label ($count)'),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        option('الكل', widget.rows.length, null),
        for (final (i, f) in widget.filters.indexed) option(f.label, widget.rows.where(f.test).length, i),
      ],
    );
  }

  Widget _compact(BuildContext context) {
    final rows = _rows;
    final children = <Widget>[
      if (widget.figures.isNotEmpty) ...[FigureStrip(widget.figures), const SizedBox(height: 14)],
      if (widget.notice != null) ...[_Notice(widget.notice!), const SizedBox(height: 14)],
      if (widget.embedded && widget.title != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(widget.title!, style: type(16, weight: strong)),
        ),
      if (widget.rows.length > 5) ...[_searchField(), const SizedBox(height: 14)],
      if (widget.filters.isNotEmpty) ...[_filterBar(), const SizedBox(height: 14)],
      if (rows.isEmpty) EmptyNote(_emptyText),
      if (rows.isNotEmpty)
        if (widget.dayOf != null)
          for (final (day, items) in groupByDay(rows, widget.dayOf!))
            Panel(title: dateLabel(day), children: [for (final r in items) _tappable(r)])
        else
          Panel(children: [for (final r in rows) _tappable(r)]),
    ];
    if (widget.embedded) return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
    return ListView(padding: const EdgeInsets.fromLTRB(14, 14, 14, 32), children: children);
  }

  Widget _tappable(T row) =>
      InkWell(onTap: widget.onTap == null ? null : () => widget.onTap!(row), child: widget.entry(row));

  Widget _grid(BuildContext context) {
    final rows = _rows;
    final card = _RimCard(
      child: LayoutBuilder(
        builder: (context, box) {
          final visible = [
            for (final (i, c) in widget.columns.indexed)
              if (box.maxWidth >= c.hideBelow) (i, c),
          ];
          final hasTotals = rows.isNotEmpty && visible.any((c) => c.$2.total != null);
          final body = ListView.builder(
            shrinkWrap: true,
            primary: false,
            physics: widget.embedded ? const NeverScrollableScrollPhysics() : null,
            itemCount: rows.length,
            itemExtent: 48,
            itemBuilder: (_, i) => _row(rows[i], visible, last: i == rows.length - 1),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _toolbar(rows),
              _header(visible),
              if (rows.isEmpty)
                EmptyNote(_emptyText)
              else if (widget.embedded)
                body
              else
                Flexible(child: body),
              if (hasTotals) _totals(rows, visible),
            ],
          );
        },
      ),
    );
    if (widget.embedded) return card;
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.figures.isNotEmpty) ...[FigureStrip(widget.figures), const SizedBox(height: 18)],
          if (widget.notice != null) ...[_Notice(widget.notice!), const SizedBox(height: 14)],
          Flexible(child: card),
        ],
      ),
    );
  }

  static bool _isZero(Object value) => value is num && value.abs() < 0.0005;

  Widget _toolbar(List<T> rows) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          if (widget.title != null) ...[
            Text(widget.title!, style: type(16, weight: strong)),
            const SizedBox(width: 20),
          ],
          Expanded(
            child: Align(
              alignment: AlignmentDirectional.centerStart,
              child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 260), child: _searchField()),
            ),
          ),
          if (widget.filters.isEmpty)
            Text('عدد السجلات ${rows.length}', style: type(13.5, color: muted))
          else
            Padding(padding: const EdgeInsetsDirectional.only(start: 12), child: _filterBar()),
          const SizedBox(width: 12),
          TextButton(onPressed: rows.isEmpty ? null : () => _copy(rows), child: const Text('نسخ لإكسل')),
        ],
      ),
    );
  }

  Widget _header(List<(int, GridColumn<T>)> visible) {
    return Container(
      height: 42,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: headerFill,
        border: Border.symmetric(horizontal: BorderSide(color: line)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, c) in visible)
            Expanded(
              flex: c.flex,
              child: InkWell(
                onTap: () => _sortBy(i),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          c.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: type(13.5, weight: strong, color: _sort == i ? brand : muted),
                        ),
                      ),
                      if (_sort == i)
                        Icon(
                          _ascending ? Icons.arrow_drop_up : Icons.arrow_drop_down,
                          size: 20,
                          color: brand,
                        ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _row(T row, List<(int, GridColumn<T>)> visible, {required bool last}) {
    return InkWell(
      onTap: widget.onTap == null ? null : () => widget.onTap!(row),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        decoration: BoxDecoration(
          border: last ? null : const Border(bottom: BorderSide(color: Color(0xFFEBEEF5))),
        ),
        child: Row(
          children: [
            for (final (_, c) in visible)
              Expanded(
                flex: c.flex,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child:
                      c.cell?.call(row) ??
                      Text(
                        c.text(row),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: type(
                          14.5,
                          weight: c.bold ? strong : FontWeight.w400,
                          color:
                              c.color?.call(row) ?? (_isZero(c.value(row)) ? const Color(0xFF8A94AB) : ink),
                        ),
                      ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _totals(List<T> rows, List<(int, GridColumn<T>)> visible) {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: const BoxDecoration(
        color: brandSoft,
        border: Border(top: BorderSide(color: line)),
      ),
      child: Row(
        children: [
          for (final (i, (_, c)) in visible.indexed)
            Expanded(
              flex: c.flex,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                child: Text(
                  c.total?.call(rows) ?? (i == 0 ? 'الإجمالي' : ''),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: type(14.5, weight: FontWeight.w700),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _Notice extends StatelessWidget {
  const _Notice(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xFFFCEFEF),
        border: Border.all(color: const Color(0xFFEBC4C6)),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(text, style: type(14, color: const Color(0xFF7D1820))),
    );
  }
}

class _RimCard extends StatelessWidget {
  const _RimCard({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SizedBox(height: 3, child: ColoredBox(color: brand)),
          Flexible(child: child),
        ],
      ),
    );
  }
}

class CompactFigures extends StatelessWidget {
  const CompactFigures({super.key, required this.title, this.status, required this.figures});

  final String title;
  final Widget? status;
  final List<Figure> figures;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(title, style: type(15.5, weight: strong)),
              ),
              if (status != null) status!,
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final f in figures)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(f.label, style: type(12.5, color: muted)),
                      Text(
                        f.value,
                        style: type(14.5, weight: strong, color: f.color ?? ink),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
