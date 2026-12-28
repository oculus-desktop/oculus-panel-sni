/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** One org.kde.StatusNotifierItem (a tray icon). Properties are read with Properties.GetAll. */
public class SNI.Item : Object {
    // An animated icon signals far more often than is worth reading
    private const uint READ_INTERVAL_MS = 100;

    public signal void changed ();

    public string bus_name { get; construct; }
    public string object_path { get; construct; }

    public string title { get; private set; default = ""; }
    public string status { get; private set; default = "Active"; }
    public string icon_name { get; private set; default = ""; }
    public string attention_icon_name { get; private set; default = ""; }
    public string icon_theme_path { get; private set; default = ""; }
    public bool item_is_menu { get; private set; default = false; }
    public string menu_path { get; private set; default = ""; }
    public Variant? icon_pixmap { get; private set; default = null; }
    public Variant? attention_icon_pixmap { get; private set; default = null; }

    public DBusMenu? menu { get; private set; default = null; }
    // Goes up when the item says an icon is new, which it may be under the same name
    public uint icon_serial { get; private set; default = 0; }

    private DBusProxy? proxy = null;
    private bool reading = false;
    private bool read_again = false;
    private bool icon_renewed = false;
    private Variant? last_read = null;

    public Item (string bus_name, string object_path) {
        Object (bus_name: bus_name, object_path: object_path);
    }

    public async bool init () {
        try {
            proxy = yield new DBusProxy.for_bus (
                BusType.SESSION, DBusProxyFlags.DO_NOT_LOAD_PROPERTIES, null,
                bus_name, object_path, "org.kde.StatusNotifierItem"
            );
            proxy.g_signal.connect ((sender, signal_name, parameters) => {
                if (signal_name.has_prefix ("New")) {
                    if (signal_name.has_suffix ("Icon") || signal_name == "NewIconThemePath") {
                        icon_renewed = true;
                    }
                    refresh_soon.begin ();
                }
            });
            yield refresh ();
            return true;
        } catch (Error e) {
            warning ("Could not connect to tray item %s%s: %s", bus_name, object_path, e.message);
            return false;
        }
    }

    /**
     * Reading everything again, icon pixmaps included, for each signal of an animated icon adds up: signals that
     * arrive while a read is on its way, or just after one, are answered by one more read.
     */
    private async void refresh_soon () {
        if (reading) {
            read_again = true;
            return;
        }

        reading = true;
        do {
            read_again = false;
            yield refresh ();
            Timeout.add (READ_INTERVAL_MS, () => {
                refresh_soon.callback ();
                return Source.REMOVE;
            });
            yield;
        } while (read_again);
        reading = false;
    }

    public async void refresh () {
        // Taken before asking: a signal that arrives meanwhile belongs to the next read
        var renewed = icon_renewed;
        icon_renewed = false;
        try {
            var reply = yield proxy.get_connection ().call (
                bus_name, object_path, "org.freedesktop.DBus.Properties", "GetAll",
                new Variant ("(s)", "org.kde.StatusNotifierItem"), new VariantType ("(a{sv})"),
                DBusCallFlags.NONE, 3000
            );
            var props = reply.get_child_value (0);
            if (!renewed && last_read != null && props.equal (last_read)) {
                return;
            }

            last_read = props;
            if (renewed) {
                icon_serial++;
            }

            title = str (props, "Title");
            if (title == "") {
                title = str (props, "Id");
            }
            status = str (props, "Status", "Active");
            icon_name = str (props, "IconName");
            attention_icon_name = str (props, "AttentionIconName");
            icon_theme_path = str (props, "IconThemePath");
            item_is_menu = props.lookup_value ("ItemIsMenu", VariantType.BOOLEAN) != null
                && props.lookup_value ("ItemIsMenu", VariantType.BOOLEAN).get_boolean ();
            icon_pixmap = props.lookup_value ("IconPixmap", new VariantType ("a(iiay)"));
            attention_icon_pixmap = props.lookup_value ("AttentionIconPixmap", new VariantType ("a(iiay)"));

            var path = props.lookup_value ("Menu", VariantType.OBJECT_PATH);
            var new_menu_path = path != null ? path.get_string () : "";
            if (new_menu_path != menu_path) {
                menu_path = new_menu_path;
                menu = (menu_path != "" && menu_path != "/NO_DBUSMENU") ? new DBusMenu (bus_name, menu_path) : null;
                if (menu != null) {
                    menu.refresh.begin (); // so the first click already has a layout
                }
            }

            changed ();
        } catch (Error e) {
            // The icon is still to be read
            icon_renewed = icon_renewed || renewed;
            warning ("Could not read tray item %s: %s", bus_name, e.message);
        }
    }

    public async void call_method (string method, Variant? params = null) {
        try {
            yield proxy.call (method, params, DBusCallFlags.NONE, 3000);
        } catch (Error e) {
            debug ("%s on %s failed: %s", method, bus_name, e.message);
            throw_failed (method);
        }
    }

    public signal void throw_failed (string method);

    public async void activate () {
        yield call_method ("Activate", new Variant ("(ii)", 0, 0));
    }

    public async void secondary_activate () {
        yield call_method ("SecondaryActivate", new Variant ("(ii)", 0, 0));
    }

    public async void context_menu () {
        yield call_method ("ContextMenu", new Variant ("(ii)", 0, 0));
    }

    public async void scroll (int delta, string orientation) {
        yield call_method ("Scroll", new Variant ("(is)", delta, orientation));
    }

    private static string str (Variant props, string key, string fallback = "") {
        var v = props.lookup_value (key, VariantType.STRING);
        return v != null ? v.get_string () : fallback;
    }
}
