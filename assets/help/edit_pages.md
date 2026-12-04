This form lets you define pages of data for display.

# Controls

The middle of the form lists the pages that are currently defined:

* Tap a page to edit it
* Long hold a page then drag to change its position
* Tap the trash can next to a page to delete it.
* Tap "Add new page" to add a new page.

**Close**: This button closes the form.

# Toolbar

At the top right there are four buttons:

1.  **Copy to clipboard**. Tapping this copies the definition of all
    pages and their data to text in the clipboard. You could then paste into a
    text file or an email to synchronize your settings across devices, back them
    up, or share them with others.
2.  **Paste from clipboard**. Tapping this replaces the current pages and their
    data with those in the clipboard. The contents of the clipboard must have
    been created using the "copy to clipboard" button.
3.  **Reset to default**. Tapping this replaces the current pages and their data
    with the default settings.
4.  **Help**. Displays this text.

# Ready-to-use pages

Choose **Add from template**, then Wind, Speed/depth + Wind, Sailing,
Navigation or Route Navigation. The page opens in the editor; change its name/options and Save
to add it. Back cancels without adding anything. Each saved template is an
independent, editable copy and does not replace existing pages. You can add
the same template more than once and customize each copy.

Templates are bundled with the application and work offline. Updates do not
overwrite your saved pages. Reset to defaults still replaces the complete
page list with the original defaults; use Add from template to add one page.

The Navigation template includes blue COG/waypoint overlays; its page editor
has a Show COG marker switch. Overlays require compatible true heading and
fresh input. The waypoint marker is hidden when waypoint data is inactive
or unavailable. Existing original Navigation template pages are recognized
without deleting/recreating them.

# Page visibility and startup

Use the eye button below a page name to show/hide it in the swipe sequence.
At least one page remains visible. Use the star to choose the startup page;
choosing a hidden page also shows it. The choice survives restarts and reordering.
Editing a page retains these options. Hidden pages remain available for editing
and export. Instrument titles show the current visible page number and count.

# JSON files for another tablet

Open **Page files** (folder icon) and choose **Export pages to JSON**. Android's
save picker lets you choose Downloads or another document location. Transfer
the JSON file to the other tablet, choose **Import pages from JSON**, and review
the page names before choosing **Add pages** or **Replace all pages**. Cancel
leaves the current setup unchanged. Replacement requires that explicit choice.
Files are human-readable, versioned, limited to 2 MB and 100 pages, and fully
validated before application. Unsupported file versions leave existing pages intact.
Existing clipboard JSON and unwrapped page arrays can also be imported.

The file includes page order, visibility/startup, data selections, custom labels,
formats/units, stacked readings, wind damping/centre and navigation options.
Adding pages preserves the existing startup choice. Network settings, fonts,
theme, alarm definitions and user-defined derived-data definitions are separate;
configure those on each tablet where needed. Imports create fresh local page/cell
identities. Existing pages are never changed just because bundled templates change.


# Pilot status page

Add **Pilot** from the template list, or choose **Pilot status** as a page layout.
It displays received steering mode, target heading with its original true/magnetic
reference, vessel heading, rudder, waypoint distance and navigation flags. Long-press
opens the existing page editor. The page participates in swiping, visibility/startup
selection and JSON file sharing without replacing your other pages.

The received-status view sends no steering commands. It supports standard
NMEA 2000 heading/track status (PGN 127237); manufacturer-specific B&G modes and turn
requests remain pending recorded-data validation. Main steering/Heading control/Track
control are received standard descriptions, not inferred Auto/Wind/Standby states.
Pilot mode/target may be unavailable on an NMEA 0183 feed; RMB can still supply arrival
status. Missing/stale data shows --; it does not enable demonstration values.

For PC/tablet testing, the separate project Data/Generated folder includes
Pilot_Status_Synthetic_YD_RAW.txt and its scenario manifest. Replay it with the UDP
simulator's NMEA 2000 RAW tab at 1x, matching the app's protocol and port. This is
synthetic receive-status data and does not establish compatibility with a real pilot.
Arrival circle entry, passing a waypoint, navigation termination and permission to
turn are distinct; received arrival does not trigger a turn dialog or advance a route.


## Pilot panel and simulation

Tap the ship’s wheel in the instrument toolbar to open the Pilot panel. The normal
pull-out blocks the page behind it; tap outside, use Android Back or Close to dismiss.
Tap the push pin to keep the panel over the right-hand boxes without resizing the
page. An upright yellow pin means pinned; a tilted grey pin means unpinned. While
pinned, the uncovered page remains interactive and can be swiped to another page;
the panel stays in place. Unpin restores the modal pull-out. Close clears the pin.
Panel visibility and pinning are session-only and start closed after an app restart.

The optional **Simulate pilot controls** switch starts a local test session. Unlock,
select Auto, then test Wind/Track and port/starboard increments. Confirmed state
changes only after the simulated reply. Simulation settings move into the collapsed
**Simulation scenarios** section while active; expand it to switch simulation off,
change reply behavior, test connection loss or inject a turn request in Track mode.
Turn dialogs remain modal even when the panel is pinned. These controls send no
hardware commands and do not modify received instrument readings.
