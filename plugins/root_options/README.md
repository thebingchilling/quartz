# root_options

Quartz's half of the root features. The other half, the only one that touches Android itself, is the
separate Quartz Bridge module for Vector (`root/quartz-bridge` in `thebingchilling/apps`).

This add-on is self-contained: this package, `lib/features/root_options/` and
`test/features/root_options/`. Outside them it has one dependency in `pubspec.yaml` and one line,
with its import, in `lib/views/tools.dart`. Its text lives with the feature instead of in `arb/`.
To remove it, delete those.

The channel's `status` asks the module's provider, which pings the module's code inside Android's
own processes. No answer means no menu, whether the module is missing, off or loaded too late.

The module must never be able to hurt Quartz: the call goes through an unstable provider client (with
a stable one Android kills the caller, VPN included, when the provider's process dies), only the
module's own package is asked, only plain values cross the channel, and Dart gives up after 10 s.
