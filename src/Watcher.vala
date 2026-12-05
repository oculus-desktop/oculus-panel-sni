/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

[DBus (name = "org.kde.StatusNotifierWatcher")]
public class SNI.WatcherService : Object {
    public signal void status_notifier_item_registered (string service);
    public signal void status_notifier_item_unregistered (string service);
    public signal void status_notifier_host_registered ();
    public signal void status_notifier_host_unregistered ();

    public signal void item_added (string bus_name, string object_path);
    public signal void item_removed (string bus_name, string object_path);

    [DBus (visible = false)]
    public Gee.ArrayList<string> items = new Gee.ArrayList<string> ();
    private HashTable<string, uint> name_watches = new HashTable<string, uint> (str_hash, str_equal);

    [CCode (array_length = false, array_null_terminated = true)]
    public string[] registered_status_notifier_items {
        owned get {
            // Must be NULL-terminated: the D-Bus property marshaller reads it as a GStrv.
            var result = new string[items.size + 1];
            for (int i = 0; i < items.size; i++) {
                result[i] = items[i];
            }
            return result;
        }
    }

    // The tray itself is the host, so one is always registered while we own the name.
    public bool is_status_notifier_host_registered { get { return true; } }
    public int protocol_version { get { return 0; } }

    public void register_status_notifier_item (string service, GLib.BusName sender) throws Error {
        string bus_name, path;
        split_service (service, sender, out bus_name, out path);
        add (bus_name, path);
    }

    public void register_status_notifier_host (string service) throws Error {
        // Our own indicator is the only host.
    }

    [DBus (visible = false)]
    public static void split_service (string service, string sender, out string bus_name, out string path) {
        if (service.has_prefix ("/")) {
            bus_name = sender;
            path = service;
            return;
        }

        int slash = service.index_of_char ('/');
        if (slash > 0) {
            bus_name = service.substring (0, slash);
            path = service.substring (slash);
        } else {
            bus_name = service;
            path = "/StatusNotifierItem";
        }
    }

    [DBus (visible = false)]
    public void add (string bus_name, string path) {
        var key = bus_name + path;
        if (items.contains (key)) {
            return;
        }

        items.add (key);

        if (!name_watches.contains (bus_name)) {
            name_watches[bus_name] = Bus.watch_name (
                BusType.SESSION, bus_name, BusNameWatcherFlags.NONE, null,
                (conn, name) => remove_bus_name (name)
            );
        }

        notify_property ("registered-status-notifier-items");
        status_notifier_item_registered (key);
        item_added (bus_name, path);
    }

    [DBus (visible = false)]
    public void remove_bus_name (string bus_name) {
        foreach (var key in items.to_array ()) {
            if (key.has_prefix (bus_name + "/")) {
                items.remove (key);
                status_notifier_item_unregistered (key);
                item_removed (bus_name, key.substring (bus_name.length));
            }
        }

        uint id;
        if (name_watches.lookup_extended (bus_name, null, out id)) {
            Bus.unwatch_name (id);
            name_watches.remove (bus_name);
        }

        notify_property ("registered-status-notifier-items");
    }
}

/** Client side of an already running StatusNotifierWatcher (used if another tray owns the name). */
[DBus (name = "org.kde.StatusNotifierWatcher")]
public interface SNI.WatcherProxy : Object {
    public signal void status_notifier_item_registered (string service);
    public signal void status_notifier_item_unregistered (string service);
    public abstract string[] registered_status_notifier_items { owned get; }
}

/**
 * Owns org.kde.StatusNotifierWatcher when possible; otherwise follows the existing one.
 * Emits item_added / item_removed either way.
 */
public class SNI.Manager : Object {
    public signal void item_added (string bus_name, string object_path);
    public signal void item_removed (string bus_name, string object_path);

    private WatcherService service = new WatcherService ();
    private WatcherProxy? remote = null;
    private uint own_id = 0;

    construct {
        service.item_added.connect ((b, p) => item_added (b, p));
        service.item_removed.connect ((b, p) => item_removed (b, p));

        own_id = Bus.own_name (
            BusType.SESSION, "org.kde.StatusNotifierWatcher", BusNameOwnerFlags.NONE,
            (conn) => {
                try {
                    conn.register_object ("/StatusNotifierWatcher", service);
                } catch (Error e) {
                    critical ("Could not register StatusNotifierWatcher: %s", e.message);
                }
            },
            () => debug ("Owning org.kde.StatusNotifierWatcher"),
            () => {
                warning ("org.kde.StatusNotifierWatcher is owned by another process, following it instead");
                follow_remote.begin ();
            }
        );
    }

    private async void follow_remote () {
        try {
            remote = yield Bus.get_proxy<WatcherProxy> (
                BusType.SESSION, "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher"
            );
            remote.status_notifier_item_registered.connect ((s) => remote_change (s, true));
            remote.status_notifier_item_unregistered.connect ((s) => remote_change (s, false));
            foreach (var s in remote.registered_status_notifier_items) {
                remote_change (s, true);
            }
        } catch (Error e) {
            warning ("Could not follow existing StatusNotifierWatcher: %s", e.message);
        }
    }

    private void remote_change (string s, bool added) {
        string bus_name, path;
        WatcherService.split_service (s, "", out bus_name, out path);
        if (bus_name == "") {
            return;
        }

        if (added) {
            item_added (bus_name, path);
        } else {
            item_removed (bus_name, path);
        }
    }

    ~Manager () {
        if (own_id != 0) {
            Bus.unown_name (own_id);
        }
    }
}
