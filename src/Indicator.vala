/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop downstream: StatusNotifierItem tray (oculus/initial). Not for elementary upstream.
 * Removal condition: elementary ships its own StatusNotifierItem host in Wingpanel.
 */

public class SNI.Indicator : Wingpanel.Indicator {
    private Manager manager;
    private Gtk.Box box;
    private HashTable<string, ItemButton> buttons = new HashTable<string, ItemButton> (str_hash, str_equal);

    public Indicator () {
        Object (code_name: "sni");
    }

    // Items still being read: one whose application quits meanwhile must not get a button
    private GenericSet<string> loading = new GenericSet<string> (str_hash, str_equal);

    construct {
        GLib.Intl.bindtextdomain (GETTEXT_PACKAGE, LOCALEDIR);
        GLib.Intl.bind_textdomain_codeset (GETTEXT_PACKAGE, "UTF-8");

        box = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 0); // each item brings its own padded cell

        manager = new Manager ();
        manager.item_added.connect ((b, p) => add_item.begin (b, p));
        manager.item_removed.connect ((b, p) => remove_item (b + p));
    }

    private async void add_item (string bus_name, string path) {
        var key = bus_name + path;
        if (buttons.contains (key) || loading.contains (key)) {
            return;
        }

        loading.add (key);
        var item = new Item (bus_name, path);
        var ok = yield item.init ();
        if (!loading.remove (key) || !ok) {
            return;
        }

        var button = new ItemButton (item);
        buttons[key] = button;
        box.append (button);
        visible = true;
    }

    private void remove_item (string key) {
        loading.remove (key);
        ItemButton? button = buttons[key];
        if (button == null) {
            return;
        }

        buttons.remove (key);
        box.remove (button);
        visible = buttons.size () > 0;
    }

    public override Gtk.Widget get_display_widget () {
        return box;
    }

    // No Wingpanel popover: every item opens its own menu popover.
    public override Gtk.Widget? get_widget () {
        return null;
    }

    public override void opened () {}
    public override void closed () {}
}

public Wingpanel.Indicator? get_indicator (Module module, Wingpanel.ServerType server_type) {
    if (server_type != Wingpanel.ServerType.SESSION) {
        return null; // no tray on the greeter
    }

    debug ("Activating StatusNotifierItem tray");
    return new SNI.Indicator ();
}
