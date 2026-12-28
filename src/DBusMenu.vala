/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** Client for com.canonical.dbusmenu. */
public class SNI.DBusMenu : Object {
    /** Emitted whenever a fresh layout replaced the cached one. */
    public signal void updated ();

    public string bus_name { get; construct; }
    public string object_path { get; construct; }

    /** The last layout that was fetched successfully; shown immediately when the menu opens. */
    public MenuNode? cached { get; private set; default = null; }
    public string? last_error { get; private set; default = null; }

    private DBusProxy? proxy = null;
    private bool fetching = false;
    private bool fetch_again = false;
    private uint refresh_timeout = 0;
    private Variant? cached_data = null;

    public DBusMenu (string bus_name, string object_path) {
        Object (bus_name: bus_name, object_path: object_path);
    }

    public async void connect_proxy () throws Error {
        proxy = yield new DBusProxy.for_bus (
            BusType.SESSION, DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, null,
            bus_name, object_path, "com.canonical.dbusmenu"
        );

        proxy.g_signal.connect ((sender, signal_name, parameters) => {
            if (signal_name == "LayoutUpdated" || signal_name == "ItemsPropertiesUpdated") {
                schedule_refresh ();
            }
        });
    }

    /** Apps rebuild their menus in bursts (Electron does it on every state change): fetch once afterwards. */
    private void schedule_refresh () {
        if (refresh_timeout != 0) {
            return;
        }

        refresh_timeout = Timeout.add (150, () => {
            refresh_timeout = 0;
            refresh.begin ();
            return Source.REMOVE;
        });
    }

    /** Fetches the layout in the background and updates the cache. Concurrent calls coalesce. */
    public async void refresh () {
        if (fetching) {
            fetch_again = true;
            return;
        }

        fetching = true;
        do {
            fetch_again = false;
            try {
                var data = yield get_layout ();
                var layout = MenuNode.parse (data);
                // An app that is in the middle of rebuilding its menu can answer with an empty root: ask again
                // once before believing it, and never replace a good menu with an empty one on a failure.
                if (layout != null && !layout.has_visible_children ()) {
                    yield sleep_ms (300);
                    data = yield get_layout ();
                    layout = MenuNode.parse (data);
                }

                if (layout != null && (layout.has_visible_children () || cached == null)) {
                    // The same menu again is not worth rebuilding an open one for
                    var same = cached != null && last_error == null && data.equal (cached_data);
                    cached = layout;
                    cached_data = data;
                    last_error = null;
                    if (!same) {
                        updated ();
                    }
                }
            } catch (Error e) {
                last_error = e.message;
                warning ("Could not load tray menu of %s: %s", bus_name, e.message);
                updated ();
            }
        } while (fetch_again);
        fetching = false;
    }

    private async void sleep_ms (uint ms) {
        Timeout.add (ms, () => {
            sleep_ms.callback ();
            return Source.REMOVE;
        });
        yield;
    }

    private async Variant get_layout () throws Error {
        if (proxy == null) {
            yield connect_proxy ();
        }

        // Let the app prepare dynamic menus, then fetch the full tree.
        try {
            yield proxy.call ("AboutToShow", new Variant ("(i)", 0), DBusCallFlags.NONE, 2000);
        } catch (Error e) {
            debug ("AboutToShow failed: %s", e.message);
        }

        // Not new Variant ("(iias)", ..., new string[0]): empty arrays are not valid varargs and abort.
        var args = new Variant.tuple ({
            new Variant.int32 (0),
            new Variant.int32 (-1),
            new Variant.strv ({})
        });
        var reply = yield proxy.call ("GetLayout", args, DBusCallFlags.NONE, 8000);
        return reply.get_child_value (1);
    }

    public async void send_event (int id, string event_id = "clicked") {
        if (proxy == null) {
            return;
        }

        try {
            yield proxy.call (
                "Event",
                new Variant ("(isvu)", id, event_id, new Variant.int32 (0), (uint32) (get_real_time () / 1000)),
                DBusCallFlags.NONE, 3000
            );
        } catch (Error e) {
            warning ("dbusmenu Event failed: %s", e.message);
        }
    }

    public async void about_to_show (int id) {
        if (proxy == null) {
            return;
        }

        try {
            yield proxy.call ("AboutToShow", new Variant ("(i)", id), DBusCallFlags.NONE, 1000);
        } catch (Error e) {
            debug ("AboutToShow(%d) failed: %s", id, e.message);
        }
    }
}
