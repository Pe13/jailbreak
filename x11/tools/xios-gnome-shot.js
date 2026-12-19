#!/var/jb/usr/bin/gjs
// Run on the iPad, as mobile, with DBUS_SESSION_BUS_ADDRESS set to a GNOME session's bus
// (/var/jb/tmp/gnome-session-bus-<slot>). Screenshot of the whole GNOME desktop through the
// Shell's org.gnome.Shell.Screenshot, which only serves a few well-known callers: this claims
// one of them, org.gnome.Screenshot, on that bus first. grim can't be used: Mutter has no
// wlr-screencopy. The Shell writes the file as its own user (mobile).
// usage: gjs xios-gnome-shot.js <absolute path.png>
const {Gio, GLib} = imports.gi;
const bus = Gio.DBus.session;
bus.call_sync('org.freedesktop.DBus', '/org/freedesktop/DBus', 'org.freedesktop.DBus', 'RequestName',
    new GLib.Variant('(su)', ['org.gnome.Screenshot', 4]), null, 0, -1, null);
const r = bus.call_sync('org.gnome.Shell.Screenshot', '/org/gnome/Shell/Screenshot', 'org.gnome.Shell.Screenshot',
    'Screenshot', new GLib.Variant('(bbs)', [false, false, ARGV[0]]), null, 0, 10000, null);
print(r.print(true));
