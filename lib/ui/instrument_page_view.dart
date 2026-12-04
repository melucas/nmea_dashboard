// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';

/// Retains normal page navigation with a shorter deliberate drag threshold.
class InstrumentPageView extends StatefulWidget {
  final PageController controller;
  final List<Widget> children;
  const InstrumentPageView({required this.controller, required this.children, super.key});

  @override
  State<InstrumentPageView> createState() => _InstrumentPageViewState();
}

class _InstrumentPageViewState extends State<InstrumentPageView> {
  late int _dragStartPage = widget.controller.initialPage;

  @override
  Widget build(BuildContext context) => NotificationListener<ScrollStartNotification>(
    onNotification: (notification) {
      if (notification.depth == 0 && notification.dragDetails != null) {
        _dragStartPage = widget.controller.page!.round();
      }
      return false;
    },
    child: PageView(
      controller: widget.controller,
      pageSnapping: false,
      physics: _InstrumentPagePhysics(dragStartPage: () => _dragStartPage),
      children: widget.children,
    ),
  );
}

class _InstrumentPagePhysics extends PageScrollPhysics {
  final int Function() dragStartPage;
  const _InstrumentPagePhysics({required this.dragStartPage, super.parent});

  @override
  _InstrumentPagePhysics applyTo(ScrollPhysics? ancestor) =>
      _InstrumentPagePhysics(dragStartPage: dragStartPage, parent: buildParent(ancestor));

  @override
  Simulation? createBallisticSimulation(ScrollMetrics position, double velocity) {
    if ((velocity <= 0 && position.pixels <= position.minScrollExtent) ||
        (velocity >= 0 && position.pixels >= position.maxScrollExtent)) {
      return super.createBallisticSimulation(position, velocity);
    }
    final page = position.pixels / position.viewportDimension;
    final tolerance = toleranceFor(position);
    // Programmatic navigation and completed spring animations already land on a page.
    if ((page - page.round()).abs() * position.viewportDimension < tolerance.distance &&
        velocity.abs() < minFlingVelocity) {
      return null;
    }
    final start = dragStartPage();
    final delta = page - start;
    final int direction;
    if (velocity.abs() >= minFlingVelocity) {
      direction = velocity.sign.toInt();
    } else if (delta.abs() >= 0.25) {
      direction = delta.sign.toInt();
    } else {
      direction = 0;
    }
    final target = ((start + direction) * position.viewportDimension).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    if ((target - position.pixels).abs() < tolerance.distance) {
      return null;
    }
    return ScrollSpringSimulation(
      spring,
      position.pixels,
      target.toDouble(),
      velocity,
      tolerance: tolerance,
    );
  }
}
