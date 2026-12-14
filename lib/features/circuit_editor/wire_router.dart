import 'dart:ui';

import 'circuit_model.dart';

/// Routes all wires of a circuit along the grid with right angles only (A* search).
///
/// - Part bodies are obstacles, the space around them costs extra; so are terminals and junctions other than the
///   wire's own ends, so a wire never seems to connect where it does not.
/// - A wire leaves and enters a terminal along its lead, or sideways at the cost of a corner.
/// - Corners cost extra, running along a wire of another net costs a lot (it would look like
///   one wire), crossing one costs a little; wires of the same net may share a path. Wires
///   are routed in order, each seeing the earlier ones.
/// - If no path exists, the wire falls back to [routeWire].
class WireRouter {
  WireRouter(this.doc) {
    final points = <Offset>[
      for (final p in doc.parts) ...[p.bounds.topLeft, p.bounds.bottomRight],
      for (final j in doc.junctions) j.position,
    ];
    if (points.isEmpty) {
      _minX = _minY = 0;
      _width = _height = 1;
    } else {
      final xs = points.map((p) => p.dx), ys = points.map((p) => p.dy);
      _minX = xs.reduce((a, b) => a < b ? a : b).floor() - _margin;
      _minY = ys.reduce((a, b) => a < b ? a : b).floor() - _margin;
      _width = xs.reduce((a, b) => a > b ? a : b).ceil() + _margin - _minX + 1;
      _height = ys.reduce((a, b) => a > b ? a : b).ceil() + _margin - _minY + 1;
    }
    _blocked = List.filled(_width * _height, false);
    _nearBody = List.filled(_width * _height, false);
    _connection = List.filled(_width * _height, false);
    void cover(Rect r, List<bool> cells) {
      for (var x = r.left.ceil(); x <= r.right.floor(); x++) {
        for (var y = r.top.ceil(); y <= r.bottom.floor(); y++) {
          final i = _index(x, y);
          if (i != null) cells[i] = true;
        }
      }
    }

    for (final part in doc.parts) {
      cover(part.bounds, _blocked);
      cover(part.bounds.inflate(bodyMargin), _nearBody);
    }
    for (final (_, at) in doc.terminals) {
      final i = _indexOf(at);
      if (i != null) _connection[i] = true;
    }
    for (final j in doc.junctions) {
      final i = _indexOf(j.position);
      if (i != null) _connection[i] = true;
    }
    _horizontalUse = List.filled(_width * _height, _free);
    _verticalUse = List.filled(_width * _height, _free);
  }

  final CircuitDoc doc;

  /// Space kept around part bodies, in grid units: passing there costs extra, so wires keep
  /// their distance unless there is no other way (bodies themselves are never passed).
  static const double bodyMargin = 0.3;
  static const double _nearBodyCost = 3;

  static const int _margin = 6;
  static const double _stepCost = 1;
  static const double _turnCost = 2;
  static const double _overlapCost = 20;
  static const double _crossCost = 0.5;

  late final int _minX, _minY, _width, _height;
  late final List<bool> _blocked, _nearBody, _connection;

  /// Grid edges used by routed wires: from point i to the right / downwards.
  late final List<int> _horizontalUse, _verticalUse;

  /// Edge marks: free, or the net using it, or [_mixed] for several nets.
  static const int _free = -1, _mixed = -2;

  /// The net of the wire being routed.
  int _net = _free;

  int? _index(int x, int y) {
    final cx = x - _minX, cy = y - _minY;
    if (cx < 0 || cy < 0 || cx >= _width || cy >= _height) return null;
    return cy * _width + cx;
  }

  int? _indexOf(Offset p) {
    final x = p.dx.round(), y = p.dy.round();
    if ((p.dx - x).abs() > 1e-6 || (p.dy - y).abs() > 1e-6) return null;
    return _index(x, y);
  }

  // Headings: 0 right, 1 down, 2 left, 3 up.
  static const _dx = [1, 0, -1, 0];
  static const _dy = [0, 1, 0, -1];

  static int? _heading(Offset? d) {
    if (d == null) return null;
    for (var h = 0; h < 4; h++) {
      if (d.dx.round() == _dx[h] && d.dy.round() == _dy[h]) return h;
    }
    return null;
  }

  /// The routes of all wires by wire id, in the order of [CircuitDoc.wires].
  Map<String, List<Offset>> routeAll() {
    final routes = <String, List<Offset>>{};
    for (final w in doc.wires) {
      final a = doc.endpointPosition(w.from), b = doc.endpointPosition(w.to);
      if (a == null || b == null) continue;
      final dirA = doc.endpointDirection(w.from), dirB = doc.endpointDirection(w.to);
      _net = doc.nets[w.from] ?? _free;
      final route = _search(a, dirA, b, dirB) ?? routeWire(a, dirA, b, dirB);
      _mark(route);
      routes[w.id] = route;
    }
    return routes;
  }

  void _mark(List<Offset> route) {
    for (var k = 1; k < route.length; k++) {
      final a = route[k - 1], b = route[k];
      final steps = (b - a).distance.round();
      if (steps == 0) continue;
      final d = (b - a) / steps.toDouble();
      for (var s = 0; s < steps; s++) {
        final p = a + d * s.toDouble(), q = p + d;
        final from = d.dx + d.dy > 0 ? p : q; // the edge is stored at its left / upper point
        final i = _indexOf(from);
        if (i == null) continue;
        final marks = d.dy.abs() < 1e-9 ? _horizontalUse : _verticalUse;
        marks[i] = marks[i] == _free || marks[i] == _net ? _net : _mixed;
      }
    }
  }

  /// Whether a wire of another net uses the edge from (x, y) in [heading]. Wires of the same
  /// net may share a path: it is one node, and the dots show where it branches.
  bool _edgeUsed(int x, int y, int heading) {
    final (ex, ey) = switch (heading) {
      0 => (x, y),
      2 => (x - 1, y),
      1 => (x, y),
      _ => (x, y - 1),
    };
    final i = _index(ex, ey);
    if (i == null) return false;
    final mark = heading.isEven ? _horizontalUse[i] : _verticalUse[i];
    return mark != _free && mark != _net;
  }

  /// Whether a wire of another net passes through (x, y).
  bool _pointUsed(int x, int y) {
    for (var h = 0; h < 4; h++) {
      if (_edgeUsed(x, y, h)) return true;
    }
    return false;
  }

  List<Offset>? _search(Offset a, Offset? dirA, Offset b, Offset? dirB) {
    final start = _indexOf(a), goal = _indexOf(b);
    if (start == null || goal == null) return null;
    if (start == goal) return [a, b];
    final startHeading = _heading(dirA);
    // Entering a terminal along its lead means moving against the lead's direction.
    final endLead = _heading(dirB);
    final goalHeading = endLead == null ? null : (endLead + 2) % 4;
    final gx = b.dx.round(), gy = b.dy.round();

    final n = _width * _height * 4;
    final cost = List<double>.filled(n, double.infinity);
    final previous = List<int>.filled(n, -1);
    final heap = _Heap();

    double h(int x, int y) => ((x - gx).abs() + (y - gy).abs()).toDouble();

    // First moves: along the lead, or any direction from a junction.
    final ax = a.dx.round(), ay = a.dy.round();
    for (var hd = 0; hd < 4; hd++) {
      final x = ax + _dx[hd], y = ay + _dy[hd];
      final i = _index(x, y);
      if (i == null) continue;
      if (!_enterable(i, goal)) continue;
      final s = i * 4 + hd;
      // Sideways out of a terminal costs like a corner (backwards runs into the body).
      final c =
          _stepCost +
          (startHeading != null && hd != startHeading ? _turnCost : 0) +
          _arrival(i, goal, hd, goalHeading) +
          _edgePenalty(ax, ay, hd, x, y, goal);
      if (c < cost[s]) {
        cost[s] = c;
        previous[s] = -1 - start; // marks the start
        heap.push(c + h(x, y), s);
      }
    }

    var found = -1;
    while (heap.isNotEmpty) {
      final (f, s) = heap.pop();
      final i = s ~/ 4, hd = s % 4;
      final x = i % _width + _minX, y = i ~/ _width + _minY;
      if (f - h(x, y) > cost[s] + 1e-9) continue; // stale entry
      if (i == goal) {
        found = s;
        break;
      }
      for (var nh = 0; nh < 4; nh++) {
        if (nh == (hd + 2) % 4) continue; // no reversing
        final nx = x + _dx[nh], ny = y + _dy[nh];
        final ni = _index(nx, ny);
        if (ni == null || !_enterable(ni, goal)) continue;
        final ns = ni * 4 + nh;
        final c =
            cost[s] +
            _stepCost +
            (nh == hd ? 0 : _turnCost) +
            _arrival(ni, goal, nh, goalHeading) +
            _edgePenalty(x, y, nh, nx, ny, goal);
        if (c < cost[ns]) {
          cost[ns] = c;
          previous[ns] = s;
          heap.push(c + h(nx, ny), ns);
        }
      }
    }
    if (found < 0) return null;

    final cells = <Offset>[b];
    var s = found;
    while (true) {
      final p = previous[s];
      if (p < 0) break;
      final i = p ~/ 4;
      cells.add(Offset((i % _width + _minX).toDouble(), (i ~/ _width + _minY).toDouble()));
      s = p;
    }
    cells.add(a);
    return _corners(cells.reversed.toList());
  }

  /// Entering the goal terminal other than along its lead costs like a corner.
  static double _arrival(int i, int goal, int heading, int? goalHeading) =>
      i == goal && goalHeading != null && heading != goalHeading ? _turnCost : 0;

  bool _enterable(int i, int goal) => i == goal || (!_blocked[i] && !_connection[i]);

  /// Extra cost of the step from (x, y) in [heading] to (nx, ny): along an earlier wire, or
  /// crossing one.
  double _edgePenalty(int x, int y, int heading, int nx, int ny, int goal) {
    final ni = _index(nx, ny)!;
    var penalty = ni != goal && _nearBody[ni] ? _nearBodyCost : 0.0;
    if (_edgeUsed(x, y, heading)) return penalty + _overlapCost;
    if (ni != goal && _pointUsed(nx, ny)) penalty += _crossCost;
    return penalty;
  }

  /// Only the corners of a path of grid points.
  static List<Offset> _corners(List<Offset> path) {
    final result = <Offset>[path.first];
    for (var k = 1; k < path.length - 1; k++) {
      final d1 = path[k] - path[k - 1], d2 = path[k + 1] - path[k];
      if ((d1.dx - d2.dx).abs() > 1e-9 || (d1.dy - d2.dy).abs() > 1e-9) result.add(path[k]);
    }
    result.add(path.last);
    return result;
  }
}

/// A binary min-heap of (priority, state).
class _Heap {
  final _priorities = <double>[];
  final _states = <int>[];

  bool get isNotEmpty => _states.isNotEmpty;

  void push(double priority, int state) {
    _priorities.add(priority);
    _states.add(state);
    var k = _states.length - 1;
    while (k > 0) {
      final parent = (k - 1) ~/ 2;
      if (_priorities[parent] <= _priorities[k]) break;
      _swap(k, parent);
      k = parent;
    }
  }

  (double, int) pop() {
    final top = (_priorities.first, _states.first);
    final lastP = _priorities.removeLast(), lastS = _states.removeLast();
    if (_states.isNotEmpty) {
      _priorities[0] = lastP;
      _states[0] = lastS;
      var k = 0;
      while (true) {
        final l = 2 * k + 1, r = l + 1;
        var m = k;
        if (l < _states.length && _priorities[l] < _priorities[m]) m = l;
        if (r < _states.length && _priorities[r] < _priorities[m]) m = r;
        if (m == k) break;
        _swap(k, m);
        k = m;
      }
    }
    return top;
  }

  void _swap(int a, int b) {
    final p = _priorities[a];
    _priorities[a] = _priorities[b];
    _priorities[b] = p;
    final s = _states[a];
    _states[a] = _states[b];
    _states[b] = s;
  }
}
