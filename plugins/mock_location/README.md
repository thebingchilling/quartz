# mock_location

Quartz's Mock location page and the service behind it. It needs no root: Android lets one app,
picked by the user under Developer options, stand in for the phone's location.

- **Match the VPN**: the location of the connected tunnel's exit, from the lookup the Network card
  already makes. Without a tunnel the phone gives its real location.
- **Custom location**: a point pasted as coordinates or a Google Maps link. A short link is followed to
  the full one, through Google's addresses only. A named place shared from Google's app often has no
  coordinates in its link and is refused. It runs whether or not a VPN is connected.

The service repeats the location every second. It gives the real one back when turned off and for the
length of a phone call, so an emergency call isn't answered with a made-up place. Android can only show
apps that a location is mocked; it can't hide that without root.

If Android kills Quartz, the last location stays in place until the service or Quartz starts again, or
the phone restarts. After a restart, Quartz has to be opened once for the mock to go on.

Match the VPN learns a new exit only while Quartz's screens are alive. If the VPN changes servers without
them, the last known exit stays until Quartz is opened.

What connects the add-on to the rest of Quartz, and so what to remove with it:

- `lib/features/mock_location` and `test/features/mock_location`
- one item in `lib/views/tools.dart` and one listener in `lib/manager/android_manager.dart`
- the `mock_location` dependency in `pubspec.yaml`
- the Mock location mentions in `QUARTZ.md`
