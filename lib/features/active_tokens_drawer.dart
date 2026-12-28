import 'dart:async';

import 'package:delicious_stop/services/hub_tracking.dart';
import 'package:delicious_stop/services/local_orders_storage.dart';
import 'package:delicious_stop/theme/choorluk_theme.dart';
import 'package:flutter/material.dart';

/// Created only while the drawer is visible. The Hub has no guest account list.
class ActiveTokensDrawer extends StatefulWidget {
  final HubTracking hub;
  final HubSnapshot? current;
  final String selectedCode;
  final void Function(HubSnapshot snapshot, String code) onSelect;
  final ValueChanged<HubSnapshot> onRefreshCurrent;
  final void Function(TrackingId id, TrackingError failure) onCurrentError;
  final VoidCallback onTrack;

  const ActiveTokensDrawer({
    super.key,
    required this.hub,
    required this.current,
    required this.selectedCode,
    required this.onSelect,
    required this.onRefreshCurrent,
    required this.onCurrentError,
    required this.onTrack,
  });

  @override
  State<ActiveTokensDrawer> createState() => _ActiveTokensDrawerState();
}

class _ActiveTokensDrawerState extends State<ActiveTokensDrawer>
    with WidgetsBindingObserver {
  final _orders = <String, HubSnapshot>{};
  final _finished = <String>{};
  Timer? _timer;
  Timer? _spacing;
  Completer<void>? _gap;

  void _stop() {
    ++_run;
    _timer?.cancel();
    _spacing?.cancel();
    if (_gap?.isCompleted == false) _gap!.complete();
  }

  Future<void> _pace() {
    final gap = Completer<void>();
    _gap = gap;
    _spacing = Timer(const Duration(milliseconds: 800), () => gap.complete());
    return gap.future;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Paused apps may not rebuild their parent until the next frame.
    _stop();
    if (state == AppLifecycleState.resumed && mounted) _check();
  }

  bool _checking = true;
  bool _failed = false;
  int _run = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final current = widget.current;
    if (current != null && !current.isFinal) _orders[current.id.code] = current;
    _check(first: true);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _stop();
    super.dispose();
  }

  // Space requests out even when importing a large pre-upgrade history.
  // Ended entries are persisted, so later scans skip them entirely.
  Future<void> _check({bool first = false}) async {
    final run = ++_run;
    _timer?.cancel();
    if (!first)
      setState(() {
        _checking = true;
        _failed = false;
      });
    try {
      final saved = await LocalOrdersStorage.getOrders();
      if (!mounted || run != _run) return;
      final queue = <String, TrackingId>{};
      final current = widget.current;
      if (current != null && !current.isFinal)
        queue[current.id.code] = current.id;
      for (final entry in saved) {
        if (entry.isFinal ||
            entry.trackingToken.isEmpty ||
            !TrackingId.isCode(entry.code))
          continue;
        try {
          final id = TrackingId(entry.code, entry.trackingToken);
          if (!_finished.contains(id.code))
            queue.putIfAbsent(id.code, () => id);
        } on TrackingError {
          continue;
        }
      }
      _orders.removeWhere((key, _) => !queue.containsKey(key));
      var requested = false;
      for (final id in queue.values) {
        if (first && id == current?.id) continue;
        if (requested) await _pace();
        if (!mounted || run != _run) return;
        if (widget.hub.retryAfter > Duration.zero) {
          _failed = true;
          break;
        }
        requested = true;
        try {
          final snapshot = await widget.hub.fetch(id);
          if (!mounted || run != _run) return;
          setState(() {
            if (snapshot.isFinal) {
              _orders.remove(id.code);
              _finished.add(id.code);
            } else {
              _orders[id.code] = snapshot;
            }
          });
          if (id.code == current?.id.code && id.token == current?.id.token) {
            widget.onRefreshCurrent(snapshot);
          }
          await LocalOrdersStorage.recordTracking(
            snapshot.toSavedOrder(),
            allowInsert: false,
          );
          if (!mounted || run != _run) return;
        } on TrackingError catch (e) {
          if (!mounted || run != _run) return;
          _orders.remove(id.code);
          if (id.code == current?.id.code && id.token == current?.id.token) {
            widget.onCurrentError(id, e);
          }
          if (e.notFound) {
            _finished.add(id.code);
          } else {
            _failed = true;
            if (widget.hub.retryAfter > Duration.zero) break;
          }
        } catch (_) {
          if (!mounted || run != _run) return;
          _failed = true;
        }
      }
    } catch (_) {
      if (!mounted || run != _run) return;
      _failed = true;
    }
    if (!mounted || run != _run) return;
    setState(() => _checking = false);
    final wait = widget.hub.retryAfter;
    if (_orders.isNotEmpty || _failed) {
      _timer = Timer(
        wait > const Duration(seconds: 12) ? wait : const Duration(seconds: 12),
            () => _check(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    // A customer may have imported both a full bill and one child separately.
    final rows = <String, ({HubSnapshot snapshot, TrackedPart part})>{};
    for (final snapshot in _orders.values) {
      for (final part in snapshot.parts) {
        if (part.isFinal) continue;
        if (snapshot.id.isBill || !rows.containsKey(part.id.code)) {
          rows[part.id.code] = (snapshot: snapshot, part: part);
        }
      }
    }
    return SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 4, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Active tokens',
                    style: ChoorlukTypography.headlineSm(
                      color: ChoorlukColors.brandEspresso,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Refresh active tokens',
                  onPressed: _checking ? null : () => _check(),
                  icon: const Icon(Icons.refresh),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Scaffold.of(context).closeEndDrawer(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          if (_checking)
            const LinearProgressIndicator(
              minHeight: 2,
              color: ChoorlukColors.brandCrimson,
            ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 8),
              children: [
                if (rows.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(18),
                    child: Text(
                      _checking
                          ? 'Checking saved tokens…'
                          : _failed
                          ? 'Could not check saved tokens.'
                          : 'No active orders on this device.',
                      style: ChoorlukTypography.bodyMd(
                        color: ChoorlukColors.lightOnSurfaceVariant,
                      ),
                    ),
                  ),
                for (final row in rows.values)
                  ListTile(
                    key: ValueKey('active-${row.part.id.code}'),
                    selected: row.part.id.code == widget.selectedCode,
                    selectedTileColor: const Color(0xFFFDF1F2),
                    selectedColor: ChoorlukColors.brandCrimson,
                    title: Text(
                      row.part.order.restaurantName ?? 'Restaurant',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${row.part.id.code}  ·  ${row.part.id.masked}\n${row.part.order.statusLabel}'
                          '${row.snapshot.id.isBill ? "  ·  ${row.snapshot.id.code}" : ""}',
                    ),
                    isThreeLine: true,
                    trailing: const Icon(Icons.chevron_right),
                    onTap:
                        () => widget.onSelect(row.snapshot, row.part.id.code),
                  ),
                if (_failed && rows.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Some orders could not be refreshed.'),
                  ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: TextButton.icon(
              key: const ValueKey('drawer-manual-track'),
              onPressed: widget.onTrack,
              icon: const Icon(Icons.add),
              label: const Text('Track another order'),
              style: TextButton.styleFrom(
                foregroundColor: ChoorlukColors.brandCrimson,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
