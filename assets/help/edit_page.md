This form lets you change the basic properties of a data page.

Note that you can't change which data the page displays using this form. To
change the data, long hold a cell while the page is being displayed.

# Controls

* **Layout**: Choose the existing numeric **Grid** or a circular **Wind** instrument.
  Wind shows apparent wind speed in the centre, apparent/true bow-relative pointers
  labelled A/T, and numeric wind readings. P means port and S means starboard.
  Missing or stale readings show `--`; unavailable angles have no pointer.
  It uses existing network wind properties; geographic true wind direction is not
  used as a bow-relative angle. True wind reference/source selection still needs
  validation against the boat's instruments. Wind speed initially uses knots.
  Grid cells and their count are retained when switching layouts, so changing
  back to Grid restores the configured cells. Existing pages remain Grid unless
  you change their layout. To add a wind screen, create a page in the Pages menu,
  give it a name, choose Wind, and save; swipe to it as with any other page.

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
