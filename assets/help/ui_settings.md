This form lets you change the basic properties of the user interface.

# Controls

* **Value font**: The font to use for displaying the data. Select from one of
  the standard fonts included with the app.

* **Heading font**: The font to use for displaying the cell names and units.
  Select from one of the standard fonts included with the app.

* **Max heading**: The largest size that cell names and units may grow to in
  large cells. This usually only has an effect when displaying a small number
  of cells on a large screen.

* **Dark theme**: When enabled (the default), day mode is light text on a dark
  background. When disabled, day mode is dark text on a light background. Night
  mode is always red text on a dark background.

* **Keep screen on**: When enabled, the app will prevent the screen from
  turning off automatically. This will use more battery unless your device is
  plugged in.

* **Save**: Save the changes and close the form. Alternatively tap the back
  arrow (at the top left) to close the form without saving changes.
# Android system bars

**Show top status bar** controls Android's clock/battery/Wi-Fi bar.
**Show bottom navigation bar** independently controls Android navigation.
Both default to visible. Save applies and remembers your choices; Back cancels.
Swipe inward from an edge to reveal hidden system bars temporarily. Hidden bars
are restored appropriately after returning to the app or closing the keyboard.
The app remains escapable; this is not kiosk locking.

Samsung's separate row of app icons is a taskbar. Its visibility can depend on
Samsung/Android settings and is not guaranteed by the navigation-bar switch.
The current native implementation is Android-specific; verify behavior on your tablet.


# Export and import configuration

Open **Configuration files** (folder icon at the top right) to choose **Export
configuration** or **Import configuration**. Select all sections to mirror the
supported setup to another tablet, or choose only the sections you need. Available
sections are Pages, User interface, Network, Alarms and Calculated values.

Export uses saved settings; save any pending edits before exporting. Import previews
the selected sections and asks for confirmation before applying them. Imported UI
values refresh this form. Other selected sections replace their current settings;
for Pages, choose Add pages or Replace all pages. Unselected settings stay unchanged.
Existing page-export files remain supported as Pages-only imports. Page clipboard
copy/paste remains in Edit pages.

Save the JSON file in Downloads or another document location, transfer it to the
second tablet, then use Import configuration there. Each tablet remains independent.
Recordings, measurement history and temporary Pilot state are not copied.
