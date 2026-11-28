// This software may be modified and distributed under the terms
// of the MIT license. See the LICENSE.md file for details.

import 'package:flutter/material.dart';
import 'package:nmea_dashboard/state/common.dart';
import 'package:nmea_dashboard/state/data_set.dart';
import 'package:nmea_dashboard/state/values.dart';
import 'package:nmea_dashboard/state/settings/specs.dart';
import 'package:nmea_dashboard/ui/instruments/wind.dart';
import 'package:provider/provider.dart';

/// Binds the reusable instrument to the existing per-element notifications.
/// The enclosing DataTablePage retains navigation, settings, and alarm handling.
class WindPageContents extends StatelessWidget {
  const WindPageContents({super.key});

  @override
  Widget build(BuildContext context) {
    final dataSet = context.watch<DataSet>();
    final showTrueSpeed = context.watch<DataPageSpec>().windCenter == 'trueWindSpeed';
    final properties = [
      Property.apparentWindSpeed,
      Property.apparentWindAngle,
      Property.trueWindSpeed,
      Property.trueWindAngle,
    ];
    final elements = properties.map((p) => dataSet.find(Source.network, p.name)).toList();
    return ListenableBuilder(
      listenable: Listenable.merge(elements),
      builder: (context, _) {
        double? value(int index) {
          final value = elements[index]?.value;
          return value is SingleValue<double> ? value.data : null;
        }

        return Padding(
          padding: const EdgeInsets.all(8),
          child: WindInstrument(
            showTrueSpeed: showTrueSpeed,
            apparentSpeed: value(0),
            apparentAngle: value(1),
            trueSpeed: value(2),
            trueAngle: value(3),
          ),
        );
      },
    );
  }
}
