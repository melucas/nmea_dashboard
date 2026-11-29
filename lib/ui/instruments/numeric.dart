// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';

/// A scalable numeric reading shared by instrument layouts. Values are already
/// formatted; units and the measurement's reference remain visible separately.
class InstrumentReadout extends StatelessWidget {
  final String label;
  final String value;
  final String units;
  final String? reference;
  final Color? backgroundColor;
  final Color? foregroundColor;

  const InstrumentReadout({
    required this.label,
    required this.value,
    required this.units,
    this.reference,
    this.backgroundColor,
    this.foregroundColor,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      label: '$label $value $units${reference == null ? '' : ', $reference'}',
      child: ExcludeSemantics(
        child: ColoredBox(
          color: backgroundColor ?? theme.colorScheme.surface,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final verticalPadding = constraints.maxHeight < 100 ? 4.0 : 8.0;
              final contentHeight = (constraints.maxHeight - verticalPadding * 2).clamp(
                0.0,
                double.infinity,
              );
              return Padding(
                padding: EdgeInsets.symmetric(horizontal: 12, vertical: verticalPadding),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      height: (contentHeight * 0.18).clamp(0.0, 24.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 20,
                            color: foregroundColor,
                          ),
                        ),
                      ),
                    ),
                    Expanded(
                      child: FittedBox(
                        fit: BoxFit.contain,
                        child: Text(
                          value,
                          style: theme.textTheme.headlineLarge?.copyWith(
                            fontSize: 120,
                            color: foregroundColor,
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      height: (contentHeight * 0.16).clamp(0.0, 22.0),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          reference == null ? units : '$units · $reference',
                          style: theme.textTheme.headlineMedium?.copyWith(
                            fontSize: 16,
                            color: foregroundColor,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

/// Consistent indicator for locally calculated replacement readings.
class CalculatedValueIndicator extends StatelessWidget {
  final double size;
  final String description;

  const CalculatedValueIndicator({
    this.size = 14,
    this.description = 'Calculated value',
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final color =
        DefaultTextStyle.of(context).style.color ?? Theme.of(context).colorScheme.onSurface;
    return Tooltip(
      message: description,
      excludeFromSemantics: true,
      child: Icon(
        Icons.calculate_outlined,
        size: size,
        color: color.withValues(alpha: 0.8),
        semanticLabel: description,
      ),
    );
  }
}
