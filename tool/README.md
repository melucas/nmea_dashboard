# Live UDP diagnostic

Run from the application directory, with the Yacht Devices RAW transmitter active:

```powershell
flutter test tool/check_udp_test.dart --reporter expanded
```

This listens on UDP 2001 for 20 seconds through the application's actual network
transport and RAW decoder, prints decoded readings, then releases the port. It
does not build an APK or require the Android SDK. It does not change saved app
settings. Last samples in the summary are capture results, not live/stale state.
The check passes when at least one supported property is decoded; it separately
reports missing apparent/true wind fields. It does not establish complete wind
coverage, data accuracy, or correct pointer appearance.

For another port or capture length:

```powershell
flutter test tool/check_udp_test.dart --reporter expanded --dart-define=UDP_PORT=2002 --dart-define=UDP_SECONDS=30
```

The receiver binds all IPv4 interfaces. A transmitter on the same PC can send to
`255.255.255.255`, but must not exclusively bind the receiver's local port itself.
Prefer an automatic/ephemeral transmitter source port and the chosen destination
port. If the tool reports a bind failure, resolve that conflict before looking at
firewall/broadcast delivery. No decoded values can also indicate an unsupported
PGN or incompatible line format, rather than absence of UDP packets.

This is an explicit live diagnostic under `tool/`, excluded from the ordinary
`flutter test` suite so automated tests do not depend on an external transmitter.
