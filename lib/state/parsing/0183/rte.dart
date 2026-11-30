// This software may be modified and distributed under the terms
// of the MIT license. See the LICENCE.md file for details.

part of 'common.dart';

class RteParser extends SentenceParser {
  @override
  final type = 'RTE';

  (int, int, bool, String, List<String>) decode(List<String> fields) {
    _validateMinFieldCount(fields, 5);
    final count = int.parse(fields[0]);
    final index = int.parse(fields[1]);
    final mode = fields[2].toLowerCase();
    final name = fields[3].trim();
    final names = fields.skip(4).map((name) => name.trim()).toList();
    if (count < 1 ||
        count > 256 ||
        index < 1 ||
        index > count ||
        !['c', 'w'].contains(mode) ||
        name.isEmpty ||
        names.any((name) => name.isEmpty)) {
      throw const FormatException('Invalid route fragment');
    }
    return (count, index, mode == 'w', name, names);
  }

  @override
  List<BoundValue> parse(List<String> fields) {
    decode(fields);
    return [];
  }
}

/// Per-connection metadata assembly. Never publishes partial route lists.
class _RouteCatalog {
  final void Function(RouteDefinition)? onDefinition;
  final _positions = <String, Map<String, DoubleValue<double>>>{};
  final _pending = <String, _RouteFragments>{};
  final _complete = <String, (String, String, bool, List<String>)>{};

  _RouteCatalog(this.onDefinition);

  void clear() {
    for (final route in _complete.values) {
      onDefinition?.call(RouteDefinition(route.$1, route.$2, []));
    }
    _positions.clear();
    _pending.clear();
    _complete.clear();
  }

  void addRoute(String source, (int, int, bool, String, List<String>) fragment) {
    final (count, index, working, name, names) = fragment;
    final key = '$source/$name';
    var pending = _pending[key];
    if (pending == null ||
        pending.count != count ||
        pending.working != working ||
        pending.age.elapsed > const Duration(seconds: 30) ||
        (index == 1 && pending.parts.containsKey(1))) {
      if (_pending.length >= 32) {
        _pending.remove(_pending.keys.first);
      }
      final baseline = pending != null && pending.count == count && pending.working == working
          ? (pending.parts.length == count
                ? Map<int, List<String>>.of(pending.parts)
                : pending.baseline)
          : null;
      pending = _RouteFragments(count, working, baseline);
      _pending[key] = pending;
      if (baseline == null) {
        _complete.remove(key);
        onDefinition?.call(RouteDefinition(source, name, []));
      }
    }
    final oldPart = pending.baseline?[index];
    if (oldPart != null && oldPart.join('\u0000') != names.join('\u0000')) {
      _complete.remove(key);
      onDefinition?.call(RouteDefinition(source, name, []));
    }
    final previous = pending.parts[index];
    if (previous != null && previous.join('\u0000') != names.join('\u0000')) {
      _pending.remove(key);
      _complete.remove(key);
      onDefinition?.call(RouteDefinition(source, name, []));
      throw const FormatException('Conflicting route fragment');
    }
    pending.parts[index] = names;
    if (pending.parts.length != count) {
      return;
    }
    final ordered = [for (int i = 1; i <= count; i++) ...pending.parts[i]!];
    if (ordered.length > 4096) {
      throw const FormatException('Route contains too many waypoints');
    }
    // A renamed copy of the same ordered path is one route, not two competing
    // candidates. Retire its old alias only after the replacement is complete.
    final aliases = _complete.entries.where((entry) {
      final old = entry.value;
      return entry.key != key &&
          old.$1 == source &&
          old.$3 == working &&
          old.$4.length == ordered.length &&
          Iterable<int>.generate(ordered.length).every((i) => old.$4[i] == ordered[i]);
    }).toList();
    for (final alias in aliases) {
      _complete.remove(alias.key);
      _pending.remove(alias.key);
      onDefinition?.call(RouteDefinition(alias.value.$1, alias.value.$2, []));
    }
    if (!_complete.containsKey(key) && _complete.length >= 32) {
      final removed = _complete.remove(_complete.keys.first)!;
      onDefinition?.call(RouteDefinition(removed.$1, removed.$2, []));
    }
    _complete[key] = (source, name, working, ordered);
    _publish(_complete[key]!);
  }

  void addPosition(String source, String name, DoubleValue<double> position) {
    if (!_positions.containsKey(source) && _positions.length >= 16) {
      _positions.remove(_positions.keys.first);
    }
    final positions = _positions.putIfAbsent(source, () => {});
    if (!positions.containsKey(name) && positions.length >= 4096) {
      positions.remove(positions.keys.first);
    }
    positions[name] = position;
    for (final route in _complete.values.where(
      (route) => route.$1 == source && route.$4.contains(name),
    )) {
      _publish(route);
    }
  }

  void _publish((String, String, bool, List<String>) route) {
    final (source, name, working, names) = route;
    onDefinition?.call(
      RouteDefinition(source, name, [
        for (final id in names) RouteWaypoint(id, _positions[source]?[id]),
      ], working: working),
    );
  }
}

class _RouteFragments {
  final int count;
  final bool working;
  final Map<int, List<String>> parts = {};
  final Stopwatch age = Stopwatch()..start();
  final Map<int, List<String>>? baseline;
  _RouteFragments(this.count, this.working, this.baseline);
}
