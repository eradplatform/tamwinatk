import 'package:flutter/material.dart';
import '../../hardware/voice/voice_mic_button.dart';
import '../erp_tokens.dart';
import 'erp_card.dart';
import 'erp_state_views.dart';

/// Column definition for [ErpDataTable].
class ErpColumn<T> {
  final String label;
  final Widget Function(T row) cellBuilder;
  final bool numeric;

  const ErpColumn({
    required this.label,
    required this.cellBuilder,
    this.numeric = false,
  });
}

/// Reusable enterprise data table supporting client-side search, pagination, and empty/loading states.
class ErpDataTable<T> extends StatefulWidget {
  final List<T> rows;
  final List<ErpColumn<T>> columns;
  final bool isLoading;
  final String emptyTitle;
  final String? searchHint;
  final bool Function(T row, String query)? searchFilter;
  final void Function(T row)? onRowTap;
  final int rowsPerPage;

  const ErpDataTable({
    super.key,
    required this.rows,
    required this.columns,
    this.isLoading = false,
    this.emptyTitle = 'No records found',
    this.searchHint,
    this.searchFilter,
    this.onRowTap,
    this.rowsPerPage = 10,
  });

  @override
  State<ErpDataTable<T>> createState() => _ErpDataTableState<T>();
}

class _ErpDataTableState<T> extends State<ErpDataTable<T>> {
  final _searchCtrl = TextEditingController();
  String _query = '';
  int _page = 0;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final filtered = (_query.isEmpty || widget.searchFilter == null)
        ? widget.rows
        : widget.rows.where((r) => widget.searchFilter!(r, _query)).toList();

    final totalPages = (filtered.length / widget.rowsPerPage).ceil().clamp(1, 9999);
    final safePage = _page.clamp(0, totalPages - 1);
    final start = safePage * widget.rowsPerPage;
    final pageRows = filtered.skip(start).take(widget.rowsPerPage).toList();

    return ErpCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.searchFilter != null)
            Padding(
              padding: const EdgeInsets.all(ErpSpacing.sm),
              child: TextField(
                controller: _searchCtrl,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search, size: 18),
                  hintText: widget.searchHint ?? 'Search...',
                  suffixIcon: VoiceMicButton(
                    controller: _searchCtrl,
                    onTextRecognized: (val) => setState(() {
                      _query = val.trim().toLowerCase();
                      _page = 0;
                    }),
                  ),
                ),
                onChanged: (val) => setState(() {
                  _query = val.trim().toLowerCase();
                  _page = 0;
                }),
              ),
            ),
          if (widget.isLoading)
            const ErpLoadingState()
          else if (filtered.isEmpty)
            ErpEmptyState(title: widget.emptyTitle)
          else
            LayoutBuilder(
              builder: (context, constraints) {
                return SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(minWidth: constraints.maxWidth),
                    child: DataTable(
                      showCheckboxColumn: false,
                      headingRowHeight: 42,
                      dataRowMinHeight: 46,
                      dataRowMaxHeight: 54,
                      horizontalMargin: 18,
                      columnSpacing: 24,
                      dividerThickness: 0.8,
                      headingRowColor: WidgetStatePropertyAll(ErpColors.surfaceSubtle(context)),
                      dataRowColor: WidgetStateProperty.resolveWith((states) {
                        if (states.contains(WidgetState.hovered)) {
                          return ErpColors.primary.withValues(alpha: 0.045);
                        }
                        return Colors.transparent;
                      }),
                      columns: widget.columns
                          .map(
                            (c) => DataColumn(
                              numeric: c.numeric,
                              label: Text(
                                c.label.toUpperCase(),
                                style: ErpTypography.micro(context),
                              ),
                            ),
                          )
                          .toList(),
                      rows: pageRows
                          .map(
                            (r) => DataRow(
                              onSelectChanged: widget.onRowTap == null ? null : (_) => widget.onRowTap!(r),
                              cells: widget.columns.map((c) => DataCell(c.cellBuilder(r))).toList(),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                );
              },
            ),
          if (filtered.length > widget.rowsPerPage)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: ErpSpacing.md, vertical: ErpSpacing.xs),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${start + 1}-${start + pageRows.length} / ${filtered.length}',
                    style: ErpTypography.caption(context),
                  ),
                  Row(
                    children: [
                      IconButton(
                        icon: const Icon(Icons.chevron_left, size: 18),
                        onPressed: safePage > 0 ? () => setState(() => _page = safePage - 1) : null,
                      ),
                      Text('${safePage + 1} / $totalPages', style: ErpTypography.caption(context)),
                      IconButton(
                        icon: const Icon(Icons.chevron_right, size: 18),
                        onPressed: safePage + 1 < totalPages
                            ? () => setState(() => _page = safePage + 1)
                            : null,
                      ),
                    ],
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
