/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** Client for com.canonical.dbusmenu. */
public class SNI.DBusMenu : Object {
    public signal void layout_changed ();

    public string bus_name { get; construct; }
    public string object_path { get; construct; }

    private DBusProxy? proxy = null;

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
                layout_changed ();
            }
        });
    }

    public async MenuNode? get_layout () throws Error {
        if (proxy == null) {
            yield connect_proxy ();
        }

        // Let the app prepare dynamic menus, then fetch the full tree.
        try {
            yield proxy.call ("AboutToShow", new Variant ("(i)", 0), DBusCallFlags.NONE, 1000);
        } catch (Error e) {
            debug ("AboutToShow failed: %s", e.message);
        }

        // Not new Variant ("(iias)", ..., new string[0]): empty arrays are not valid varargs and abort.
        var args = new Variant.tuple ({
            new Variant.int32 (0),
            new Variant.int32 (-1),
            new Variant.strv ({})
        });
        var reply = yield proxy.call ("GetLayout", args, DBusCallFlags.NONE, 3000);
        return MenuNode.parse (reply.get_child_value (1));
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
