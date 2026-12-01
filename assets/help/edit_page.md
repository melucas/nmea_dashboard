This form lets you change the basic properties of a data page.

For Grid pages, long hold a cell while the page is displayed to choose its data.
For instrument layouts, use the controls below.

# Controls

* **Layout**: Choose the existing numeric **Grid**, a circular **Wind** instrument,
  **Speed/depth + Wind** for two instruments side by side in landscape,
  or **Wind + side readouts** for a wind dial between two columns of editable cells.
  Wind shows one large speed in the centre and apparent/true bow-relative pointers
  labelled A/T.
  Missing or stale readings show `--`; unavailable angles have no pointer.
  It uses existing network wind properties; geographic true wind direction is not
  used as a bow-relative angle. True wind reference/source selection still needs
  validation against the boat's instruments. Wind speed initially uses knots.
  Grid cells and their count are retained when switching layouts, so changing
  back to Grid restores the configured cells. Existing pages remain Grid unless
  you change their layout. To add a wind screen, create a page in the Pages menu,
  give it a name, choose Wind, and save; swipe to it as with any other page.

* **Wind centre value** (all wind layouts): Choose apparent wind
  speed (AWS) or true wind speed (TWS). The centre shows its label, value and
  units. This is saved per page and included in clipboard copies. Choosing a
  centre value does not change either pointer. Missing selected data shows
  `--` even when the other wind speed is available.

* **Top value** (Speed/depth + Wind): Choose boat speed or depth as the larger
  top reading. The other reading appears below it. Boat speed is speed through
  water (STW), not speed over ground (SOG).

* **Boat speed units / Depth units**: Choose each numeric field's units
  independently. Wind readouts continue to use knots.

* **Depth reference**: **Below transducer** displays the raw network depth.
  **Network offset** displays the depth-plus-offset property already decoded
  from the network, without applying the offset a second time. Confirm whether
  the instrument's offset represents keel or waterline before using it.
  Missing or stale values show `--`.

The dual layout retains the menu, swipe navigation and alarm notifications.
It stacks its panels in portrait. Page layout, order, units and depth reference
are saved locally and included when copying a page to the clipboard. Switching
back to Grid restores its cells. A wind-only replay cannot supply boat speed or
depth: use a recording containing PGNs 128259 and 128267 as well as 130306, such
as the project `Data/log.txt`, to test all readings.

*  **Page Name**: The name of the page. This name is displayed at the top of the
   screen whenever the page is displayed.

*  **Cell count**: The number of cells to display on the page. All the cells on
   a page are the same size and are arranged in a grid to fit the screen; increasing
   the cell count will make each cell smaller and reducing it will make each
   cell larger.

* **Save**: Save the changes and close the form. Alternatively tap the back
  arrow (at the top left) to close the form without saving changes.

# Toolbar

At the top right there are three buttons:

1.  **Copy to clipboard**. Tapping this copies the page name, cell count, and
    the definition of every cell on the page to text in the clipboard.
2.  **Paste from clipboard**. Tapping this replaces the contents of the form
    with a page from the clipboard. The contents of the clipboard must have
    been created using the "copy to clipboard" button on this form.
3.  **Help**. Displays this text.

# Wind side readouts

Wind + side readouts has four cells on the right and a choice of four or six on the left. Reducing to four retains the extra two cell definitions.
Long press any cell to choose its data and units, just like a Grid cell.
Its cell selections are saved separately from Grid cells and retained when
switching layouts. In portrait, both columns appear below the wind dial.
The side cells retain the existing Grid formatting and alarm colours.

To start with configured readings, open Pages and choose Add from template.
Sailing includes STW, depth below transducer, magnetic heading, SOG, TWS,
AWA, TWA and wind VMG. Navigation includes SOG, true COG, magnetic heading,
depth below transducer, waypoint range, true waypoint bearing, waypoint
name and GPS position. These are live fields; availability depends on the
received data. Navigation uses a wind dial, not a heading compass.

# Navigation markers

Navigation template pages show blue C (course over ground) and W (bearing to
waypoint) markers on the bow-at-top wind dial. Edit page > Show COG marker
turns C on or off independently of waypoint navigation. These overlays are
not enabled on the Sailing, Wind-only or Speed/depth + Wind layouts.

The W marker requires fresh active-waypoint state, distance and true bearing.
Valid populated RMB/BWR or NMEA 2000 navigation-data reports establish that
state. An invalid/navigation-invalid or empty RMB clears it; missing/stale
fields hide the marker. An arrival indication alone is not a cancellation.
Existing Navigation pages matching the original template readout sequence
are recognized automatically, including after renaming the page.

Both markers require valid true heading to convert their true bearings into
angles relative to the bow. If true heading is unavailable, the status below
the dial explains this. Do not substitute magnetic heading or COG for true
heading. Rausch lacks variation needed by the current heading conversion;
Calvi is a better recording for testing these overlays.

These are COG and waypoint markers, not tide/current or cross-track pointers.
XTE remains a separate side readout. No autopilot commands are sent.

# Automatic true-wind fallback

Fresh received true-wind fields take priority. If TWS or bow-relative TWA is
missing or stale, the app calculates that field from fresh apparent wind speed,
apparent wind angle and speed through water (STW). It assumes boat motion along
the bow, with no heel/leeway or instrument-specific wind corrections. GPS SOG
is not substituted for STW: this is water-referenced true wind.

True wind direction relative to north can also be calculated from available
bow-relative TWA and true heading. Without heading, TWS/TWA still work but
calculated geographic direction remains unavailable.

Calculated current-value boxes show a small calculator icon beside the units.
The same icon beside the wind dial units marks a calculated TWS centre;
otherwise T with a calculator beside the units identifies a calculated true-angle pointer. Hold the
icon to see its explanation. No calculations are written into the recording
or transmitted onto the network. Fields automatically return to received data
when valid measurements arrive, and calculations disappear if inputs expire.
At effectively zero calculated wind speed, speed is zero and angle/direction
are unavailable rather than invented. Existing formatters, units and alarms
continue to apply to the selected values.

# Time to waypoint

Long press a numeric box and select the Network / Navigation field
Time to waypoint. Choose hours:minutes for a time-to-go display.

A fresh received time takes priority. When it is missing or stale, the app
estimates seconds as distance divided by velocity made good toward the active
waypoint. VMG uses SOG and the difference between true COG and true waypoint
bearing; it does not require vessel heading.

The estimate requires fresh active-waypoint state, range, bearing, COG and SOG.
Stopped, abeam, moving away, invalid or stale inputs show the selected
formatter's unavailable placeholder. Explicit navigation cancellation also
clears cached received time so it cannot reappear for the next waypoint.
Calculated time carries the calculator icon.

This assumes the current course and speed continue. It is not a prediction of
planned sailing tacks, future speed or the complete remaining route, and is
not an estimated clock time of arrival. Existing page fields are not replaced
automatically; choose this field in whichever box you prefer.

# Wind damping

Long press the wind dial, or tap the page settings icon, to open this editor.
Wind damping is saved separately for each wind page: Off (the default),
Light (2 s), Medium (5 s), or Heavy (10 s). Save to apply changes; going back
leaves the page unchanged. Copied pages include their damping setting.

Damping smooths the dial's wind speeds and apparent/true wind pointers.
Longer exponential response times reduce movement but follow changes more slowly;
these are not averaging windows. Missing/stale readings disappear immediately,
and the first valid reading appears immediately. Incoming data, calculations,
alarms, navigation markers and numeric boxes' averaging remain unchanged.

# Editing the stacked readings

Long press speed or depth on the split speed/depth and wind page to open the
standard cell editor. Each reading can display another data field, with its
own units, averaging and alarms. The top reading remains larger. The page
editor's Top value setting swaps the two saved readings. Before any reading
is edited, existing speed/depth units and depth reference settings still apply.
Edited readings are saved separately from grid and side-readout cells, and
are retained when switching layouts or copying a page. Back without Save
keeps the existing readings.

In either stacked reading's editor, scroll below the name field to the outlined
**Swap top and bottom** button. It saves your current
edits, exchanges the two complete reading configurations, and returns to the
page. Labels, units, data selection and formatting move with their reading;
the top slot remains larger. The order is saved on that page. Ordinary grid
and side-readout editors do not show this action.

# Waypoint name and bottom bar

Long press the wind dial to open the page editor. **Show waypoint name** adds
an active-waypoint caption below the dial. You can also long press a numeric
box and choose Network / Navigation / Waypoint name, using the text format.
Names scale to fit their boxes, including longer names.
NMEA 0183 RMB and BWR provide the transmitted destination name or identifier;
blank, cancelled or stale name data shows an unavailable placeholder. This
release does not resolve NMEA 2000 waypoint names from route-database PGNs.

**Bottom bar** is saved independently for each page: Off, Rudder angle, or
Cross-track error. New Sailing templates choose rudder; new Navigation templates
choose XTE and a waypoint-name box in place of the numeric XTE box. Existing pages retain their previous settings.

Rudder mode shows received rudder position on a +/-50-degree scale, with 10-degree
ticks. It works without active navigation. Negative/port grows red to the left;
positive/starboard grows green to the right. Missing/stale data leaves the bar
neutral, rather than implying a centred rudder.

XTE mode shows the boat's drift from the desired track, in distance units rather
than degrees. Choose a full scale of 50 m, 100 m or 0.1 nautical mile per side.
Port drift grows red left; starboard drift grows green right. This is opposite
the direction-to-steer correction in NMEA 0183. The display accounts for that
without changing stored values or existing numeric XTE formatting. Active,
fresh waypoint/range and XTE data are required; cancellation clears the fill.
At the scale limit the colour fills that side; the numeric reading retains the
actual distance beyond the limit. Colour is accompanied by Port/Starboard text.

The generated NamesAndRudder approach recordings include readable waypoint
names and synthetic RSA rudder movement for testing these options. These
rudder angles are a test fixture, not an autopilot/steering model.

# Route Navigation template

**Route Navigation** is an additional template; the original Navigation template
and saved pages retain their existing readouts. It starts with six left boxes:
route name, route time, route distance, waypoint name, waypoint time and waypoint
distance. Four right boxes show SOG, COG, heading and depth at sensor. All boxes
remain editable by long press. Page editing offers four or six left readouts.

Choose **Computed / Navigation** for Route name, Route and waypoint name (two
lines), Remaining route distance or Time to route destination. Long names scale
to fit, like other text values. Route name needs a complete NMEA 0183 RTE list
that uniquely matches the fresh active waypoint. Remaining distance also needs
WPL coordinates for the remaining legs. Ambiguous routes show unavailable.
Complete RTE lists do not prove autopilot engagement. Matching uses the unique
waypoint and transmitted route order. A complete identical ordered route from
the same sender replaces its older name, so switching from SIM to a named copy
does not create two competing paths. Different paths remain ambiguous;
reverse-route and pilot-mode validation
still require boat data. NMEA 2000 route metadata is not decoded yet.

Route distance adds the current waypoint range to the remaining great-circle
legs. Route time divides that distance by current SOG; the calculator icon
identifies these estimates. It cannot predict future sailing speed, tacks,
currents or stops. Stale navigation, missing geometry or near-zero SOG makes the
time unavailable. Receiving only waypoint RMB data cannot supply route totals.

The Wingfield RouteInfo recording includes the actual route name in RTE. Select
it explicitly in the UDP simulator and restart playback to load the refreshed file. Route definitions now repeat at a
paced rate during playback, so late joiners can recover within about one minute
at normal speed. Identical repeats retain the last complete definition.
