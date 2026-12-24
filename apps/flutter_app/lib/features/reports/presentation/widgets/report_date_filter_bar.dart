import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../../core/design_system/design_system.dart';
import '../../../../core/l10n/erp_strings.dart';

/// All 12 supported report date-range presets.
enum ReportDatePreset {
  today,
  yesterday,
  thisWeek,
  lastWeek,
  thisMonth,
  lastMonth,
  thisQuarter,
  lastQuarter,
  thisYear,
  lastYear,
  custom,
  allTime,
}

/// Computes inclusive start (`00:00:00`) and end (`23:59:59.999`) local dates
/// for a given [preset], respecting [weekStartDay] (default Saturday).
DateTimeRange resolveReportPresetRange(
  ReportDatePreset preset, {
  DateTime? now,
  int weekStartDay = DateTime.saturday,
}) {
  final ref = now ?? DateTime.now();
  final todayStart = DateTime(ref.year, ref.month, ref.day);
  final todayEnd = DateTime(ref.year, ref.month, ref.day, 23, 59, 59, 999);

  DateTime startOfWeek(DateTime day) {
    final diff = (day.weekday - weekStartDay + 7) % 7;
    return DateTime(day.year, day.month, day.day).subtract(Duration(days: diff));
  }

  switch (preset) {
    case ReportDatePreset.today:
      return DateTimeRange(start: todayStart, end: todayEnd);
    case ReportDatePreset.yesterday:
      final y = todayStart.subtract(const Duration(days: 1));
      return DateTimeRange(
        start: y,
        end: DateTime(y.year, y.month, y.day, 23, 59, 59, 999),
      );
    case ReportDatePreset.thisWeek:
      final s = startOfWeek(todayStart);
      return DateTimeRange(start: s, end: todayEnd);
    case ReportDatePreset.lastWeek:
      final thisW = startOfWeek(todayStart);
      final s = thisW.subtract(const Duration(days: 7));
      final e = thisW.subtract(const Duration(days: 1));
      return DateTimeRange(
        start: s,
        end: DateTime(e.year, e.month, e.day, 23, 59, 59, 999),
      );
    case ReportDatePreset.thisMonth:
      return DateTimeRange(
        start: DateTime(ref.year, ref.month, 1),
        end: todayEnd,
      );
    case ReportDatePreset.lastMonth:
      final firstThisMonth = DateTime(ref.year, ref.month, 1);
      final lastDayPrev = firstThisMonth.subtract(const Duration(days: 1));
      return DateTimeRange(
        start: DateTime(lastDayPrev.year, lastDayPrev.month, 1),
        end: DateTime(lastDayPrev.year, lastDayPrev.month, lastDayPrev.day, 23, 59, 59, 999),
      );
    case ReportDatePreset.thisQuarter:
      final qStartMonth = ((ref.month - 1) ~/ 3) * 3 + 1;
      return DateTimeRange(
        start: DateTime(ref.year, qStartMonth, 1),
        end: todayEnd,
      );
    case ReportDatePreset.lastQuarter:
      final qStartMonth = ((ref.month - 1) ~/ 3) * 3 + 1;
      final thisQStart = DateTime(ref.year, qStartMonth, 1);
      final prevQEnd = thisQStart.subtract(const Duration(days: 1));
      final prevQStartMonth = ((prevQEnd.month - 1) ~/ 3) * 3 + 1;
      return DateTimeRange(
        start: DateTime(prevQEnd.year, prevQStartMonth, 1),
        end: DateTime(prevQEnd.year, prevQEnd.month, prevQEnd.day, 23, 59, 59, 999),
      );
    case ReportDatePreset.thisYear:
      return DateTimeRange(
        start: DateTime(ref.year, 1, 1),
        end: todayEnd,
      );
    case ReportDatePreset.lastYear:
      return DateTimeRange(
        start: DateTime(ref.year - 1, 1, 1),
        end: DateTime(ref.year - 1, 12, 31, 23, 59, 59, 999),
      );
    case ReportDatePreset.allTime:
      return DateTimeRange(
        start: DateTime(2020, 1, 1),
        end: todayEnd,
      );
    case ReportDatePreset.custom:
      return DateTimeRange(
        start: todayStart.subtract(const Duration(days: 29)),
        end: todayEnd,
      );
  }
}

/// Reusable date filter bar with 12 presets, custom From/To pickers, validation, and reset.
class ReportDateFilterBar extends StatelessWidget {
  final ReportDatePreset activePreset;
  final DateTime start;
  final DateTime end;
  final ValueChanged<ReportDatePreset> onPresetSelected;
  final void Function(DateTime start, DateTime end) onCustomRangeApplied;
  final VoidCallback onReset;

  const ReportDateFilterBar({
    super.key,
    required this.activePreset,
    required this.start,
    required this.end,
    required this.onPresetSelected,
    required this.onCustomRangeApplied,
    required this.onReset,
  });

  String _presetLabel(ErpStrings strings, ReportDatePreset preset) {
    switch (preset) {
      case ReportDatePreset.today:
        return strings.t('Today', 'اليوم');
      case ReportDatePreset.yesterday:
        return strings.t('Yesterday', 'أمس');
      case ReportDatePreset.thisWeek:
        return strings.t('This Week', 'هذا الأسبوع');
      case ReportDatePreset.lastWeek:
        return strings.t('Last Week', 'الأسبوع الماضي');
      case ReportDatePreset.thisMonth:
        return strings.t('This Month', 'هذا الشهر');
      case ReportDatePreset.lastMonth:
        return strings.t('Last Month', 'الشهر الماضي');
      case ReportDatePreset.thisQuarter:
        return strings.t('This Quarter', 'هذا الربع');
      case ReportDatePreset.lastQuarter:
        return strings.t('Last Quarter', 'الربع الماضي');
      case ReportDatePreset.thisYear:
        return strings.t('This Year', 'هذا العام');
      case ReportDatePreset.lastYear:
        return strings.t('Last Year', 'العام الماضي');
      case ReportDatePreset.custom:
        return strings.t('Custom Range', 'نطاق مخصص');
      case ReportDatePreset.allTime:
        return strings.t('All Time', 'كل الوقت');
    }
  }

  Future<void> _openCustomDialog(BuildContext context) async {
    final strings = ErpStrings.of(context);
    DateTime fromDate = DateTime(start.year, start.month, start.day);
    DateTime toDate = DateTime(end.year, end.month, end.day);
    String? validationError;

    await showErpDialog<void>(
      context: context,
      title: strings.t('Select Custom Date Range', 'تحديد نطاق تاريخ مخصص'),
      maxWidth: 400,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final fmt = DateFormat('yyyy-MM-dd');
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: Text(strings.t('From Date', 'من تاريخ')),
                subtitle: Text(fmt.format(fromDate)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: fromDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setDialogState(() {
                      fromDate = picked;
                      validationError = fromDate.isAfter(toDate)
                          ? strings.t(
                              'End date cannot be earlier than start date.',
                              'لا يمكن أن يكون تاريخ النهاية قبل تاريخ البداية.',
                            )
                          : null;
                    });
                  }
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.event_outlined),
                title: Text(strings.t('To Date', 'إلى تاريخ')),
                subtitle: Text(fmt.format(toDate)),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: ctx,
                    initialDate: toDate,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (picked != null) {
                    setDialogState(() {
                      toDate = picked;
                      validationError = fromDate.isAfter(toDate)
                          ? strings.t(
                              'End date cannot be earlier than start date.',
                              'لا يمكن أن يكون تاريخ النهاية قبل تاريخ البداية.',
                            )
                          : null;
                    });
                  }
                },
              ),
              if (validationError != null) ...[
                const SizedBox(height: ErpSpacing.xs),
                Text(
                  validationError!,
                  style: TextStyle(color: Theme.of(ctx).colorScheme.error, fontSize: 12),
                ),
              ],
              const SizedBox(height: ErpSpacing.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  ErpButton(
                    label: strings.t('Cancel', 'إلغاء'),
                    variant: ErpButtonVariant.secondary,
                    onPressed: () => Navigator.of(ctx).pop(),
                  ),
                  const SizedBox(width: ErpSpacing.xs),
                  ErpButton(
                    label: strings.t('Apply', 'تطبيق'),
                    onPressed: () {
                      if (fromDate.isAfter(toDate)) {
                        setDialogState(() {
                          validationError = strings.t(
                            'End date cannot be earlier than start date.',
                            'لا يمكن أن يكون تاريخ النهاية قبل تاريخ البداية.',
                          );
                        });
                        return;
                      }
                      Navigator.of(ctx).pop();
                      onCustomRangeApplied(
                        DateTime(fromDate.year, fromDate.month, fromDate.day),
                        DateTime(toDate.year, toDate.month, toDate.day, 23, 59, 59, 999),
                      );
                    },
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final strings = ErpStrings.of(context);
    final dateLabel =
        '${DateFormat('yyyy-MM-dd').format(start)}  →  ${DateFormat('yyyy-MM-dd').format(end)}';

    return Wrap(
      spacing: ErpSpacing.xs,
      runSpacing: ErpSpacing.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        DropdownButtonHideUnderline(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
            decoration: BoxDecoration(
              border: Border.all(color: Theme.of(context).dividerColor),
              borderRadius: BorderRadius.circular(ErpRadius.md),
            ),
            child: DropdownButton<ReportDatePreset>(
              value: activePreset,
              isDense: true,
              items: [
                for (final p in ReportDatePreset.values)
                  DropdownMenuItem(
                    value: p,
                    child: Text(_presetLabel(strings, p)),
                  ),
              ],
              onChanged: (p) {
                if (p == null) return;
                if (p == ReportDatePreset.custom) {
                  _openCustomDialog(context);
                } else {
                  onPresetSelected(p);
                }
              },
            ),
          ),
        ),
        for (final quick in const [
          ReportDatePreset.today,
          ReportDatePreset.thisWeek,
          ReportDatePreset.thisMonth,
          ReportDatePreset.thisYear,
        ])
          ChoiceChip(
            label: Text(_presetLabel(strings, quick)),
            selected: activePreset == quick,
            onSelected: (_) => onPresetSelected(quick),
          ),
        ActionChip(
          avatar: const Icon(Icons.date_range_outlined, size: 16),
          label: Text(strings.t('Custom', 'مخصص')),
          onPressed: () => _openCustomDialog(context),
        ),
        ActionChip(
          avatar: const Icon(Icons.restart_alt_rounded, size: 16),
          label: Text(strings.t('Reset', 'إعادة تعيين')),
          onPressed: onReset,
        ),
        ErpBadge(label: dateLabel, tone: ErpBadgeTone.neutral),
      ],
    );
  }
}
