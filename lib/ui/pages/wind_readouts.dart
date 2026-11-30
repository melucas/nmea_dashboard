// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/settings/network.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/ui/cells/creation.dart';
import 'package:nmea_dashboard/ui/cells/abstract.dart';
import 'package:nmea_dashboard/ui/pages/wind.dart';
import 'package:provider/provider.dart';

/// Uses the same editable, alarm-aware cells as grid pages.
class WindReadoutsPageContents extends StatelessWidget {
  const WindReadoutsPageContents({super.key});

  @override
  Widget build(BuildContext context) {
    final spec = context.watch<DataPageSpec>();
    final dataSet = context.watch<DataSet>();
    final standard = context.watch<NetworkSettings>().protocol.standard;
    final cells = spec.windCells ?? [];
    Widget column(List<int> indices, {bool compact = false}) {
      final content = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final index in indices)
            if (index < cells.length)
              createCell(dataSet, cells[index], standard)
            else
              const Expanded(child: SizedBox()),
        ],
      );
      return compact
          ? Provider<CellAppearance>.value(value: CellAppearance.compact, child: content)
          : content;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= constraints.maxHeight) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: column([
                  0,
                  1,
                  2,
                  3,
                  if (spec.windLeftRows == 6) ...[8, 9],
                ], compact: spec.windLeftRows == 6),
              ),
              const Expanded(flex: 5, child: WindPageContents()),
              Expanded(flex: 3, child: column([4, 5, 6, 7])),
            ],
          );
        }
        return Column(
          children: [
            const Expanded(child: WindPageContents()),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: column([
                      0,
                      1,
                      2,
                      3,
                      if (spec.windLeftRows == 6) ...[8, 9],
                    ], compact: spec.windLeftRows == 6),
                  ),
                  Expanded(child: column([4, 5, 6, 7])),
                ],
              ),
            ),
          ],
        );
      },
    );
  }
}
