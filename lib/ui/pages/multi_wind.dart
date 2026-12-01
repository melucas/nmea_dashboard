// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_element.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/formatting.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/state/settings/ui.dart';
import 'package:nmea_dashboard/state/settings/page.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/ui/cells/creation.dart';
import 'package:nmea_dashboard/ui/forms/edit_cell.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/ui/instruments/speed_depth.dart';
import 'package:nmea_dashboard/ui/pages/wind.dart';
import 'package:nmea_dashboard/ui/theme.dart';
import 'package:provider/provider.dart';

/// Preserves the enclosing page's settings, swiping and alarm notifications.
class MultiWindPageContents extends StatelessWidget {
  const MultiWindPageContents({super.key});

  @override
  Widget build(BuildContext context) {
    final dataSet = context.watch<DataSet>();
    final uiSettings = context.watch<UiSettings>();
    final page = context.watch<DataPageSpec>();
    final options = page.multiWind ?? const MultiWindSpec();
    final standard = context.select<NetworkSettings, NetworkStandard>((s) => s.protocol.standard);

    void editReading(int index) {
      final spec = page.defaultMultiCells[index];
      final settings = context.read<PageSettings>();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => EditCellPage(
            spec: spec,
            onSave: (updated) => settings.updateMultiCell(page.key, index, updated),
            onSwap: () => settings.swapMultiCells(page.key),
          ),
        ),
      );
    }

    final speed = dataSet.find(Source.network, Property.speedThroughWater.name);
    final depth = dataSet.find(
      Source.network,
      (options.depthWithOffset ? Property.depthWithOffset : Property.depthUncalibrated).name,
    );
    final speedFormatter =
        formattersFor(Dimension.speed)[options.speedFormat] ??
        formattersFor(Dimension.speed)['knots']!;
    final depthFormatter =
        formattersFor(Dimension.depth)[options.depthFormat] ??
        formattersFor(Dimension.depth)['meters']!;

    return LayoutBuilder(
      builder: (context, constraints) {
        // In landscape each panel owns half the viewport. Portrait stacks the
        // panels without scrolling; the top reading within Multi remains dominant.
        final horizontal = constraints.maxWidth >= constraints.maxHeight;
        return Padding(
          padding: const EdgeInsets.all(8),
          child: Flex(
            direction: horizontal ? Axis.horizontal : Axis.vertical,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: page.multiCells != null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          for (final index in options.depthOnTop ? [1, 0] : [0, 1])
                            Expanded(
                              flex: index == (options.depthOnTop ? 1 : 0) ? 7 : 3,
                              child: Column(
                                children: [createCell(dataSet, page.multiCells![index], standard)],
                              ),
                            ),
                        ],
                      )
                    : ListenableBuilder(
                        listenable: Listenable.merge([
                          speed,
                          depth,
                          if (speed is WithAlarms) speed.alarmState,
                          if (depth is WithAlarms) depth.alarmState,
                        ]),
                        builder: (context, _) {
                          double? value(DataElement? element) {
                            final value = element?.value;
                            return value is SingleValue<double> ? value.data : null;
                          }

                          ThemeData? alarmTheme(DataElement? element) {
                            final level = element is WithAlarms ? element.alarmState.level : null;
                            return level == null ? null : createThemeData(uiSettings, alarm: level);
                          }

                          final speedTheme = alarmTheme(speed);
                          final depthTheme = alarmTheme(depth);
                          return StackedSpeedDepthInstrument(
                            onSpeedLongPress: () => editReading(0),
                            onDepthLongPress: () => editReading(1),
                            speed: value(speed),
                            depth: value(depth),
                            depthOnTop: options.depthOnTop,
                            depthWithOffset: options.depthWithOffset,
                            speedFormatter: speedFormatter,
                            depthFormatter: depthFormatter,
                            speedBackground: speedTheme?.colorScheme.surface,
                            speedForeground: speedTheme?.colorScheme.primary,
                            depthBackground: depthTheme?.colorScheme.surface,
                            depthForeground: depthTheme?.colorScheme.primary,
                          );
                        },
                      ),
              ),
              const SizedBox(width: 8, height: 8),
              const Expanded(child: WindPageContents()),
            ],
          ),
        );
      },
    );
  }
}
