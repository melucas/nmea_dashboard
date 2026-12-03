This form lets you view the log of debugging messages. Including a copy of the
log when filing a bug report is very valuable!

# Controls

* **Copy**: This button copies the error log to the clipboard. You could then
  paste into an email or a bug report.

* **Close**: This button closes the form.
# Capture original NMEA traffic

Enable **Capture NMEA data** to record received packet bytes before splitting or
parsing. Disable it to stop and flush the recording. Recording is off after an app
restart. A red recording icon on instrument pages opens this screen.

The status shows elapsed time, file size and packet count. Each file is limited
to 50 MB, with a bounded 2 MB write buffer. A limit or storage error stops capture
and reports the reason; live reception/decoding continues. Changing network
settings stops the current capture rather than mixing protocols. Reconnects
within a session are marked and retain the intervening timing gap.

When stopped, choose **Export recording**, select a recording, then save it through
the Android document picker (for example to Downloads). Export copies the file;
the original stays in app-private storage. The recording list also offers Delete
with confirmation. Export important files before uninstalling or clearing app data.
These files can contain position and other boat data. Capture normally needs to
run on only one of the two cockpit tablets. Background capture is subject to
Android lifecycle/power restrictions; verify it before relying on unattended use.

The portable `.nmeacap` format is UTF-8 JSON lines: a versioned protocol/session
header followed by monotonic microsecond offsets, UTC receipt times and original
base64 packet bytes. It preserves fragmented and malformed input for diagnosis.
Files are not mixed into the bounded diagnostic log and are retained across
ordinary app restarts/updates. On an abrupt exit, queued tail data may be lost;
complete records already written remain useful.

The updated UDP simulator accepts `.nmeacap` on its matching NMEA 0183 or Yacht
Devices RAW tab via Add files. Captured bytes/timing are preserved; its timestamp
rewrite option is disabled for these files. The first packet is replayed immediately,
with later gaps retained. The replay reader reports/ignores an incomplete final JSON
record after interruption and rejects malformed earlier records. NGT binary captures
can be retained for diagnosis but are not supported by the simulator's RAW tab.
