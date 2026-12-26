import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'api.dart';
import 'format.dart';
import 'theme.dart';

const formWidth = 560.0;

class Loader<T> extends StatefulWidget {
  const Loader({super.key, required this.load, required this.builder, this.dependency});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;
  final Object? dependency;

  @override
  State<Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<Loader<T>> {
  T? _data;
  Object? _error;
  bool _busy = true;
  bool _stale = false;
  int _request = 0;

  @override
  void initState() {
    super.initState();
    dataVersion.addListener(_reload);
    _reload();
  }

  @override
  void didUpdateWidget(Loader<T> oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.dependency != widget.dependency) {
      _stale = true;
      _reload();
    }
  }

  @override
  void dispose() {
    dataVersion.removeListener(_reload);
    super.dispose();
  }

  Future<void> _reload() async {
    final request = ++_request;
    _busy = true;
    _error = null;
    if (mounted && request > 1) setState(() {});
    try {
      final data = await widget.load();
      if (!mounted || request != _request) return;
      setState(() {
        _data = data;
        _busy = false;
        _stale = false;
      });
    } catch (e) {
      if (!mounted || request != _request) return;
      setState(() {
        _error = e;
        _busy = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final data = _data;
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(errorText(_error!), textAlign: TextAlign.center),
              const SizedBox(height: 16),
              OutlinedButton(onPressed: _reload, child: const Text('إعادة المحاولة')),
            ],
          ),
        ),
      );
    }
    if (data == null) return const Center(child: CircularProgressIndicator());
    return Column(
      children: [
        SizedBox(height: 2, child: _busy ? const LinearProgressIndicator(minHeight: 2) : null),
        Expanded(
          child: IgnorePointer(
            ignoring: _stale,
            child: Opacity(opacity: _stale ? 0.4 : 1, child: widget.builder(context, data)),
          ),
        ),
      ],
    );
  }
}

class PageList extends StatelessWidget {
  const PageList({super.key, required this.children, this.width});

  final List<Widget> children;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final gutter = isWide(context) ? 24.0 : 14.0;
    return LayoutBuilder(
      builder: (context, box) {
        final limit = width;
        final side = limit != null && box.maxWidth > limit + gutter * 2 ? (box.maxWidth - limit) / 2 : gutter;
        return ListView(padding: EdgeInsets.fromLTRB(side, 20, side, 32), children: children);
      },
    );
  }
}

class Panel extends StatelessWidget {
  const Panel({super.key, this.title, this.gap = 16, required this.children});

  final String? title;
  final double gap;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(bottom: gap),
      child: Material(
        color: Colors.white,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(6),
          side: const BorderSide(color: line),
        ),
        clipBehavior: Clip.antiAlias,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (title != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: Text(title!, style: type(15.5, weight: strong)),
              ),
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0 || title != null) const Divider(),
              children[i],
            ],
          ],
        ),
      ),
    );
  }
}

class EntryRow extends StatelessWidget {
  const EntryRow({
    super.key,
    required this.title,
    this.subtitle,
    this.value,
    this.valueNote,
    this.valueColor,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? value;
  final String? valueNote;
  final Color? valueColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: type(15, weight: strong)),
                  if (subtitle != null) Text(subtitle!, style: type(13, color: muted)),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (value != null)
                  Text(
                    value!,
                    style: type(15, weight: strong, color: valueColor ?? ink),
                  ),
                if (valueNote != null) Text(valueNote!, style: type(13, color: muted)),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class Figure {
  const Figure(this.label, this.value, {this.color, this.note});

  final String label;
  final String value;
  final Color? color;
  final String? note;
}

class FigureStrip extends StatelessWidget {
  const FigureStrip(this.figures, {super.key});

  final List<Figure> figures;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(6),
        side: const BorderSide(color: line),
      ),
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, box) {
          final perRow = box.maxWidth >= 640 ? figures.length : 2;
          final odd = figures.length % perRow == 1 && figures.length > 1;
          final rows = <List<Figure>>[];
          var rest = figures;
          if (odd) {
            rows.add([rest.first]);
            rest = rest.sublist(1);
          }
          for (var i = 0; i < rest.length; i += perRow) {
            rows.add(rest.sublist(i, i + perRow > rest.length ? rest.length : i + perRow));
          }
          return Column(
            children: [
              for (final (i, row) in rows.indexed) ...[
                if (i > 0) const Divider(),
                IntrinsicHeight(
                  child: Row(
                    children: [
                      for (final (j, f) in row.indexed) ...[
                        if (j > 0) const VerticalDivider(width: 1, color: line),
                        Expanded(child: _FigureCell(f, wide: box.maxWidth >= 640)),
                      ],
                    ],
                  ),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FigureCell extends StatelessWidget {
  const _FigureCell(this.figure, {required this.wide});

  final Figure figure;
  final bool wide;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: wide ? 20 : 16, vertical: wide ? 16 : 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            figure.label,
            style: type(13.5, color: muted, weight: medium),
          ),
          const SizedBox(height: 2),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              figure.value,
              style: type(wide ? 26 : 21, weight: FontWeight.w700, color: figure.color ?? ink, height: 1.35),
            ),
          ),
          if (figure.note != null) Text(figure.note!, style: type(12.5, color: muted)),
        ],
      ),
    );
  }
}

class EmptyNote extends StatelessWidget {
  const EmptyNote(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 16),
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: type(15, color: muted),
      ),
    );
  }
}

class NumberField extends StatelessWidget {
  const NumberField({
    super.key,
    required this.controller,
    required this.label,
    this.suffix,
    this.onChanged,
    this.dense = false,
  });

  final TextEditingController controller;
  final String label;
  final String? suffix;
  final ValueChanged<String>? onChanged;
  final bool dense;

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: controller,
      onChanged: onChanged,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: InputDecoration(labelText: label, suffixText: suffix, isDense: dense),
    );
  }
}

class TapField extends StatelessWidget {
  const TapField({super.key, required this.label, required this.value, required this.onTap, this.helper});

  final String label;
  final String? value;
  final VoidCallback? onTap;
  final String? helper;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(6),
      child: InputDecorator(
        isEmpty: value == null,
        decoration: InputDecoration(
          labelText: label,
          helperText: helper,
          suffixIcon: const Icon(Icons.arrow_drop_down),
        ),
        child: value == null ? null : Text(value!, style: type(16)),
      ),
    );
  }
}

class DateField extends StatelessWidget {
  const DateField({super.key, required this.value, required this.onChanged});

  final DateTime value;
  final ValueChanged<DateTime> onChanged;

  @override
  Widget build(BuildContext context) {
    return TapField(
      label: 'التاريخ',
      value: dateLabel(value),
      onTap: () async {
        final picked = await showDatePicker(
          context: context,
          initialDate: value,
          firstDate: DateTime(2020),
          lastDate: DateTime(DateTime.now().year + 1, 12, 31),
        );
        if (picked != null) onChanged(picked);
      },
    );
  }
}

class Choice<T> {
  const Choice(this.value, this.title, [this.note]);

  final T value;
  final String title;
  final String? note;
}

Future<T?> pickFrom<T>(BuildContext context, String title, List<Choice<T>> choices) {
  if (isWide(context)) {
    return showDialog<T>(
      context: context,
      builder: (context) => Dialog(
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: 440,
          child: _Picker<T>(title: title, choices: choices),
        ),
      ),
    );
  }
  return showModalBottomSheet<T>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.white,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(14))),
    builder: (context) => _Picker<T>(title: title, choices: choices),
  );
}

class _Picker<T> extends StatefulWidget {
  const _Picker({required this.title, required this.choices});

  final String title;
  final List<Choice<T>> choices;

  @override
  State<_Picker<T>> createState() => _PickerState<T>();
}

class _PickerState<T> extends State<_Picker<T>> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final found = [
      for (final c in widget.choices)
        if (c.title.contains(_query.trim())) c,
    ];
    final media = MediaQuery.of(context);
    return Padding(
      padding: EdgeInsets.only(bottom: media.viewInsets.bottom),
      child: SizedBox(
        height: isWide(context)
            ? (110.0 + widget.choices.length * 73).clamp(260.0, media.size.height * 0.65)
            : media.size.height * 0.65,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: TextField(
                autofocus: isWide(context) && widget.choices.length > 6,
                onChanged: (v) => setState(() => _query = v),
                decoration: InputDecoration(labelText: widget.title, suffixIcon: const Icon(Icons.search)),
              ),
            ),
            Expanded(
              child: found.isEmpty
                  ? const EmptyNote('مفيش نتائج')
                  : ListView.separated(
                      itemCount: found.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, i) => ListTile(
                        title: Text(found[i].title),
                        subtitle: found[i].note == null ? null : Text(found[i].note!),
                        onTap: () => Navigator.pop(context, found[i].value),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirm(
  BuildContext context,
  String title,
  String message,
  String action, {
  bool destructive = false,
}) async {
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title, style: type(18, weight: strong)),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: Text(message, style: type(15, color: muted)),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('رجوع')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: destructive ? danger : brand),
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

void notify(BuildContext context, String text) {
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      SnackBar(width: math.min(380, MediaQuery.sizeOf(context).width - 28), content: Text(text)),
    );
}

Future<void> openPage(BuildContext context, Widget page) {
  if (!isWide(context)) {
    return Navigator.push<void>(context, MaterialPageRoute(builder: (_) => page));
  }
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'إغلاق',
    barrierColor: navy.withValues(alpha: 0.35),
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (_, _, _) => Align(
      alignment: AlignmentDirectional.centerEnd,
      child: SizedBox(
        width: formWidth,
        height: double.infinity,
        child: Material(elevation: 12, child: page),
      ),
    ),
    transitionBuilder: (context, animation, _, child) {
      if (MediaQuery.disableAnimationsOf(context)) return child;
      final slide = Tween(begin: const Offset(-0.15, 0), end: Offset.zero);
      final curve = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic);
      return FadeTransition(
        opacity: curve,
        child: SlideTransition(position: slide.animate(curve), child: child),
      );
    },
  );
}

mixin FormActions<W extends StatefulWidget> on State<W> {
  bool saving = false;

  Future<bool> run(Future<void> Function() action, String done) async {
    if (saving) return false;
    setState(() => saving = true);
    try {
      await action();
      if (mounted) notify(context, done);
      return true;
    } catch (e) {
      if (mounted) notify(context, errorText(e));
      return false;
    } finally {
      if (mounted) setState(() => saving = false);
    }
  }

  Future<void> removeRow(String table, int id) async {
    final sure = await confirm(
      context,
      'حذف',
      'البيانات دي هتتحذف نهائياً والأرصدة هتتحسب من جديد.',
      'حذف',
      destructive: true,
    );
    if (!sure) return;
    if (await run(() => Api.delete(table, id), 'اتحذف') && mounted) Navigator.pop(context);
  }
}

class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.title,
    required this.children,
    required this.onSave,
    required this.saving,
    this.onSaveAndAdd,
    this.onDelete,
  });

  final String title;
  final List<Widget> children;
  final VoidCallback? onSave;
  final VoidCallback? onSaveAndAdd;
  final VoidCallback? onDelete;
  final bool saving;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        toolbarHeight: 64,
        leading: IconButton(
          tooltip: 'إغلاق',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.maybePop(context),
        ),
        title: Text(title),
        actions: [
          if (onDelete != null)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: 12),
              child: TextButton(
                onPressed: saving ? null : onDelete,
                style: TextButton.styleFrom(foregroundColor: danger),
                child: const Text('حذف'),
              ),
            ),
        ],
      ),
      body: PageList(
        width: formWidth,
        children: [
          for (final child in children) Padding(padding: const EdgeInsets.only(bottom: 16), child: child),
        ],
      ),
      bottomNavigationBar: onSave == null
          ? null
          : DecoratedBox(
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(top: BorderSide(color: line)),
              ),
              child: SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Row(
                    children: [
                      Expanded(
                        child: FilledButton(onPressed: saving ? null : onSave, child: const Text('حفظ')),
                      ),
                      if (onSaveAndAdd != null) ...[
                        const SizedBox(width: 12),
                        Expanded(
                          child: OutlinedButton(
                            onPressed: saving ? null : onSaveAndAdd,
                            child: const Text('حفظ وإضافة آخر'),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}

class FutureLoader<T> extends StatefulWidget {
  const FutureLoader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(BuildContext context, T data) builder;

  @override
  State<FutureLoader<T>> createState() => _FutureLoaderState<T>();
}

class _FutureLoaderState<T> extends State<FutureLoader<T>> {
  late Future<T> _future = widget.load();

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<T>(
      future: _future,
      builder: (context, snapshot) {
        if (snapshot.hasError && snapshot.connectionState == ConnectionState.done) {
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(errorText(snapshot.error!), textAlign: TextAlign.center),
                const SizedBox(height: 16),
                OutlinedButton(
                  onPressed: () => setState(() {
                    _future = widget.load();
                  }),
                  child: const Text('إعادة المحاولة'),
                ),
              ],
            ),
          );
        }
        if (!snapshot.hasData) return const Center(child: CircularProgressIndicator());
        return widget.builder(context, snapshot.data as T);
      },
    );
  }
}

class FormLoader<T> extends StatelessWidget {
  const FormLoader({super.key, required this.load, required this.builder});

  final Future<T> Function() load;
  final Widget Function(T data) builder;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.white,
      body: FutureLoader<T>(load: load, builder: (_, data) => builder(data)),
    );
  }
}

List<(DateTime, List<T>)> groupByDay<T>(List<T> rows, DateTime Function(T row) dateOf) {
  final groups = <DateTime, List<T>>{};
  for (final row in rows) {
    groups.putIfAbsent(dateOf(row), () => []).add(row);
  }
  return [for (final e in groups.entries) (e.key, e.value)];
}

class Status extends StatelessWidget {
  const Status(this.text, this.color, {super.key});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            text,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: type(13.5, weight: medium, color: color),
          ),
        ),
      ],
    );
  }
}

class PlateMark extends StatelessWidget {
  const PlateMark({super.key, this.size = 34});

  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(size: Size.square(size), painter: const PlatePainter());
}

class PlatePainter extends CustomPainter {
  const PlatePainter();

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    canvas.drawCircle(center, radius, Paint()..color = brand);
    canvas.drawCircle(center, radius * 0.9, Paint()..color = Colors.white);
    canvas.drawCircle(
      center,
      radius * 0.58,
      Paint()
        ..color = brand
        ..style = PaintingStyle.stroke
        ..strokeWidth = radius * 0.05,
    );
  }

  @override
  bool shouldRepaint(PlatePainter oldDelegate) => false;
}
