/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * The tray against fake StatusNotifierItem and dbusmenu services on a session bus of the test's own.
 */

struct Pixmap {
    int width;
    int height;
    uint8[] data;
}

[DBus (name = "org.kde.StatusNotifierItem")]
class FakeItem : Object {
    public string id { get; set; default = "fake-id"; }
    public string title { get; set; default = ""; }
    public string status { get; set; default = "Active"; }
    public string icon_name { get; set; default = ""; }
    public string attention_icon_name { get; set; default = ""; }
    public string icon_theme_path { get; set; default = ""; }
    public bool item_is_menu { get; set; default = false; }
    public ObjectPath menu { owned get; set; default = new ObjectPath ("/NO_DBUSMENU"); }
    public Pixmap[] icon_pixmap { owned get; set; default = new Pixmap[0]; }

    [DBus (visible = false)]
    public string[] calls = {};

    public signal void new_status ();
    public signal void new_icon ();

    public void secondary_activate (int x, int y) throws Error {
        calls += "SecondaryActivate";
    }

    public void context_menu (int x, int y) throws Error {
        calls += "ContextMenu";
    }

    public void scroll (int delta, string orientation) throws Error {
        calls += "Scroll %d %s".printf (delta, orientation);
    }
}

/* Separate because an item without Activate is a case of its own */
[DBus (name = "org.kde.StatusNotifierItem")]
class ActivatableItem : Object {
    [DBus (visible = false)]
    public int activated = 0;

    public string title { owned get { return "Activatable"; } }
    public ObjectPath menu { owned get { return new ObjectPath ("/Menu"); } }

    public void activate (int x, int y) throws Error {
        activated++;
    }
}

[DBus (name = "com.canonical.dbusmenu")]
class FakeMenu : Object {
    [DBus (visible = false)]
    public Variant layout = empty_layout ();
    [DBus (visible = false)]
    public int fetches = 0;
    [DBus (visible = false)]
    public int[] clicked = {};
    [DBus (visible = false)]
    public int[] shown = {};
    [DBus (visible = false)]
    public bool fail = false;

    public signal void layout_updated (uint revision, int parent);

    public bool about_to_show (int id) throws Error {
        shown += id;
        return false;
    }

    public void get_layout (
        int parent, int depth, string[] names, out uint revision,
        [DBus (signature = "(ia{sv}av)")] out Variant tree
    ) throws Error {
        fetches++;
        if (fail) {
            throw new IOError.FAILED ("menu is broken");
        }

        revision = 1;
        tree = layout;
    }

    public void event (int id, string event_id, Variant data, uint timestamp) throws Error {
        if (event_id == "clicked") {
            clicked += id;
        }
    }
}

[DBus (name = "org.kde.StatusNotifierWatcher")]
class FakeWatcher : Object {
    [DBus (visible = false)]
    public string[] items = {};

    public string[] registered_status_notifier_items { owned get { return items; } }

    public signal void status_notifier_item_registered (string service);
    public signal void status_notifier_item_unregistered (string service);
}

Variant node (int id, string label, Variant[] children = {}, string key = "", Variant? value = null, int state = -1) {
    var props = new VariantDict ();
    if (label != "") {
        props.insert_value ("label", new Variant.string (label));
    }
    if (key != "") {
        props.insert_value (key, value);
    }
    if (state >= 0) {
        props.insert_value ("toggle-state", new Variant.int32 (state));
    }
    var kids = new VariantBuilder (new VariantType ("av"));
    foreach (var child in children) {
        kids.add ("v", child);
    }
    return new Variant ("(i@a{sv}@av)", id, props.end (), kids.end ());
}

Variant empty_layout () {
    return node (0, "");
}

Variant sample_layout () {
    return node (0, "", {
        node (1, "_Open"),
        node (2, "", {}, "type", new Variant.string ("separator")),
        node (3, "Hidden", {}, "visible", new Variant.boolean (false)),
        node (4, "Off", {}, "enabled", new Variant.boolean (false)),
        node (5, "More", { node (6, "Deep") }),
        node (7, "Checked", {}, "toggle-type", new Variant.string ("checkmark"), 1),
        node (10, "Chosen", {}, "toggle-type", new Variant.string ("radio"), 1),
        node (8, "Iconed", {}, "icon-name", new Variant.string ("folder"))
    });
}

delegate bool Check ();

void pump (uint ms) {
    bool done = false;
    Timeout.add (ms, () => {
        done = true;
        return Source.REMOVE;
    });
    while (!done) {
        MainContext.default ().iteration (true);
    }
}

void wait_for (Check check, string what) {
    var end = get_monotonic_time () + 10 * TimeSpan.SECOND;
    while (!check ()) {
        if (get_monotonic_time () > end) {
            error ("timed out waiting for %s", what);
        }
        pump (10);
    }
}

/** Widgets of one CSS name below @root, in order. */
void collect (Gtk.Widget root, string css_name, GenericArray<Gtk.Widget> found) {
    for (var child = root.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (child.get_css_name () == css_name) {
            found.add (child);
        }
        collect (child, css_name, found);
    }
}

GenericArray<Gtk.Widget> all (Gtk.Widget root, string css_name) {
    var found = new GenericArray<Gtk.Widget> ();
    collect (root, css_name, found);
    return found;
}

string row_text (Gtk.Widget row) {
    var labels = all (row, "label");
    return labels.length > 0 ? ((Gtk.Label) labels[0]).label : "";
}

Gtk.Button? find_row (Gtk.Widget root, string text) {
    var rows = all (root, "modelbutton");
    for (int i = 0; i < rows.length; i++) {
        if (row_text (rows[i]) == text) {
            return (Gtk.Button) rows[i];
        }
    }
    return null;
}

SNI.MenuPopover? popover_of (Gtk.Widget button) {
    for (var child = button.get_first_child (); child != null; child = child.get_next_sibling ()) {
        if (child is SNI.MenuPopover) {
            return (SNI.MenuPopover) child;
        }
    }
    return null;
}

Gtk.Image image_of (Gtk.Widget button) {
    return (Gtk.Image) ((Gtk.Revealer) button.get_first_child ()).child;
}

Gtk.Window window_with (Gtk.Widget child) {
    var window = new Gtk.Window () { child = child };
    window.present ();
    return window;
}

/* A client of the bus of its own, so that leaving it looks like an application quitting */
DBusConnection new_client () throws Error {
    var client = new DBusConnection.for_address_sync (
        BusType.SESSION.get_address_sync (),
        DBusConnectionFlags.AUTHENTICATION_CLIENT | DBusConnectionFlags.MESSAGE_BUS_CONNECTION
    );
    clients += client;
    return client;
}

SNI.Item load_item (string bus_name, string path) {
    var item = new SNI.Item (bus_name, path);
    bool done = false;
    item.init.begin ((o, res) => {
        assert_true (item.init.end (res));
        done = true;
    });
    wait_for (() => done, "item");
    return item;
}

/* Fixture of the cases that put stand-ins on the bus: the test's connection to export them on, taken off it again
 * afterwards together with the other applications' connections and every window */
DBusConnection bus;
uint[] exported;
DBusConnection[] clients;

void set_up (void* fixture) {
    exported = {};
    clients = {};
    try {
        bus = Bus.get_sync (BusType.SESSION);
    } catch (IOError e) {
        error (e.message);
    }
}

void tear_down (void* fixture) {
    foreach (unowned var window in Gtk.Window.list_toplevels ()) {
        ((Gtk.Window) window).destroy ();
    }
    foreach (var id in exported) {
        bus.unregister_object (id);
    }
    foreach (var client in clients) {
        if (!client.is_closed ()) {
            try {
                client.close_sync ();
            } catch (Error e) {
                error (e.message);
            }
        }
    }
}

void test_split_service () {
    string name, path;
    SNI.WatcherService.split_service ("/Some/Item", ":1.5", out name, out path);
    assert_cmpstr (name, CompareOperator.EQ, ":1.5");
    assert_cmpstr (path, CompareOperator.EQ, "/Some/Item");
    SNI.WatcherService.split_service (":1.9/Other", ":1.5", out name, out path);
    assert_cmpstr (name, CompareOperator.EQ, ":1.9");
    assert_cmpstr (path, CompareOperator.EQ, "/Other");
    SNI.WatcherService.split_service ("org.example.App", ":1.5", out name, out path);
    assert_cmpstr (name, CompareOperator.EQ, "org.example.App");
    assert_cmpstr (path, CompareOperator.EQ, "/StatusNotifierItem");
}

void test_item_and_button () throws Error {
    var fake = new FakeItem () { icon_name = "folder", menu = new ObjectPath ("/NO_DBUSMENU") };
    exported += bus.register_object ("/Plain", fake);
    var item = load_item (bus.unique_name, "/Plain");
    assert_cmpstr (item.title, CompareOperator.EQ, "fake-id"); // no Title: the Id stands in
    assert_cmpstr (item.status, CompareOperator.EQ, "Active");
    assert_null (item.menu);

    var button = new SNI.ItemButton (item);
    var window = window_with (button);
    assert_true (button.visible);
    assert_cmpstr (button.tooltip_text, CompareOperator.EQ, "fake-id");
    assert_cmpstr (image_of (button).icon_name, CompareOperator.EQ, "folder");

    // Without a menu the items' own methods are asked
    button.press (Gdk.BUTTON_MIDDLE);
    button.press (Gdk.BUTTON_SECONDARY);
    wait_for (() => fake.calls.length == 2, "clicks");
    assert_true ("SecondaryActivate" in fake.calls);
    assert_true ("ContextMenu" in fake.calls);

    var controllers = button.observe_controllers ();
    for (uint i = 0; i < controllers.get_n_items (); i++) {
        var scroll = controllers.get_item (i) as Gtk.EventControllerScroll;
        if (scroll != null) {
            bool handled;
            Signal.emit_by_name (scroll, "scroll", 0.0, -1.0, out handled);
            assert_true (handled);
            Signal.emit_by_name (scroll, "scroll", 1.0, 0.0, out handled);
        }
    }
    wait_for (() => fake.calls.length == 4, "scrolls");
    assert_true ("Scroll -1 vertical" in fake.calls);
    assert_true ("Scroll 1 horizontal" in fake.calls);

    // New* signals re-read the properties
    fake.status = "Passive";
    fake.new_status ();
    wait_for (() => !button.visible, "passive item to hide");

    fake.status = "NeedsAttention";
    fake.attention_icon_name = "dialog-warning";
    fake.title = "Look";
    fake.new_status ();
    wait_for (() => button.visible, "attention");
    assert_cmpstr (image_of (button).icon_name, CompareOperator.EQ, "dialog-warning");
    assert_cmpstr (button.tooltip_text, CompareOperator.EQ, "Look");

    // An unknown name with pixel data shows the pixels
    fake.status = "Active";
    fake.icon_name = "no-such-icon-anywhere";
    Pixmap pixmap = { 1, 1, { 0xff, 0x10, 0x20, 0x30 } };
    fake.icon_pixmap = { pixmap };
    fake.new_status ();
    wait_for (() => image_of (button).paintable is Gdk.Texture, "pixmap");

    fake.icon_pixmap = new Pixmap[0];
    fake.new_status ();
    wait_for (() => image_of (button).icon_name == "no-such-icon-anywhere", "missing name");

    fake.icon_name = "/absolute/path.png";
    fake.new_status ();
    wait_for (() => image_of (button).icon_name == "/absolute/path.png", "absolute path");

    fake.icon_name = "";
    fake.new_status ();
    wait_for (() => image_of (button).icon_name == "image-missing", "no icon at all");

    // The item's own icon folder wins
    var dir = DirUtils.make_tmp ("sni-own-XXXXXX");
    var file = Path.build_filename (dir, "folder.png");
    FileUtils.set_contents (file, "x");
    fake.icon_theme_path = dir;
    fake.icon_name = "folder";
    fake.new_status ();
    wait_for (() => {
        var own = image_of (button).paintable as Gtk.IconPaintable;
        return own != null && own.file != null && own.file.get_path () == file;
    }, "own icon");
    FileUtils.remove (file);
    DirUtils.remove (dir);
}

void test_menu_popover () throws Error {
    var fake_menu = new FakeMenu () { layout = sample_layout () };
    exported += bus.register_object ("/Menu", fake_menu);
    var fake = new ActivatableItem ();
    exported += bus.register_object ("/Act", fake);

    var item = load_item (bus.unique_name, "/Act");
    assert_nonnull (item.menu);
    wait_for (() => item.menu.cached != null, "layout");

    var button = new SNI.ItemButton (item);
    var window = window_with (button);

    // A primary click activates an item that is not only a menu
    button.press (Gdk.BUTTON_PRIMARY);
    wait_for (() => fake.activated == 1, "activate");
    assert_null (popover_of (button));

    button.press (Gdk.BUTTON_SECONDARY);
    var popover = popover_of (button);
    assert_nonnull (popover);
    assert_true (Gtk.StateFlags.CHECKED in button.get_state_flags ());
    button.press (Gdk.BUTTON_SECONDARY); // already open: no second popover
    assert_true (popover_of (button) == popover);

    assert_nonnull (find_row (popover, "Open"));
    assert_null (find_row (popover, "Hidden"));
    assert_false (find_row (popover, "Off").sensitive);
    assert_cmpint (all (popover, "separator").length, CompareOperator.EQ, 1);
    var checked = all (find_row (popover, "Checked"), "image");
    assert_cmpstr (((Gtk.Image) checked[0]).icon_name, CompareOperator.EQ, "object-select-symbolic");
    var chosen = all (find_row (popover, "Chosen"), "image");
    assert_cmpstr (((Gtk.Image) chosen[0]).icon_name, CompareOperator.EQ, "radio-checked-symbolic");
    var iconed = all (find_row (popover, "Iconed"), "image");
    assert_cmpstr (((Gtk.Image) iconed[0]).icon_name, CompareOperator.EQ, "folder");

    // A submenu opens inline and tells the application
    var more = find_row (popover, "More");
    var revealer = (Gtk.Revealer) more.get_next_sibling ();
    assert_false (revealer.reveal_child);
    more.clicked ();
    assert_true (revealer.reveal_child);
    wait_for (() => 5 in fake_menu.shown, "about to show submenu");
    var arrows = all (more, "image");
    assert_cmpstr (((Gtk.Image) arrows[arrows.length - 1]).icon_name, CompareOperator.EQ, "pan-down-symbolic");
    more.clicked ();
    assert_false (revealer.reveal_child);
    assert_cmpstr (((Gtk.Image) arrows[arrows.length - 1]).icon_name, CompareOperator.EQ, "pan-end-symbolic");

    // The application rebuilding its menu updates the open popover, in one fetch per burst
    var before = fake_menu.fetches;
    fake_menu.layout = node (0, "", { node (9, "Fresh") });
    fake_menu.layout_updated (2, 0);
    fake_menu.layout_updated (3, 0);
    wait_for (() => find_row (popover, "Fresh") != null, "new rows");
    pump (400);
    assert_cmpint (fake_menu.fetches, CompareOperator.EQ, before + 1);

    // An empty answer is asked for twice and does not replace a good menu
    before = fake_menu.fetches;
    fake_menu.layout = empty_layout ();
    bool done = false;
    item.menu.refresh.begin (() => done = true);
    wait_for (() => done, "empty refresh");
    assert_cmpint (fake_menu.fetches, CompareOperator.EQ, before + 2);
    assert_nonnull (find_row (popover, "Fresh"));

    // Choosing a row sends the event and closes the menu
    find_row (popover, "Fresh").clicked ();
    wait_for (() => 9 in fake_menu.clicked, "clicked event");
    wait_for (() => popover_of (button) == null, "popover to go");
    assert_false (Gtk.StateFlags.CHECKED in button.get_state_flags ());
}

/* A closed menu's popover, and a button that is taken away, are freed */
void test_freed () throws Error {
    exported += bus.register_object ("/Menu", new FakeMenu () { layout = sample_layout () });
    exported += bus.register_object ("/Act", new ActivatableItem ());

    var item = load_item (bus.unique_name, "/Act");
    wait_for (() => item.menu.cached != null, "layout");
    var button = new SNI.ItemButton (item);
    var window = window_with (button);

    button.press (Gdk.BUTTON_SECONDARY);
    var popover = popover_of (button);
    wait_for (() => find_row (popover, "Open") != null, "rows");
    var weak_popover = WeakRef (popover);
    popover.popdown ();
    popover = null;
    wait_for (() => weak_popover.get () == null, "the popover to be freed");

    var weak_button = WeakRef (button);
    window.child = null;
    button = null;
    wait_for (() => weak_button.get () == null, "the button to be freed");
}

/* A burst of signals is answered by one read on its way and one more, not one each */
void test_signal_burst () throws Error {
    var fake = new FakeItem () { icon_name = "folder" };
    exported += bus.register_object ("/Animated", fake);
    var item = load_item (bus.unique_name, "/Animated");

    int reads = 0;
    var filter = bus.add_filter ((connection, message, incoming) => {
        if (incoming && message.get_member () == "GetAll") {
            AtomicInt.inc (ref reads);
        }
        return message;
    });

    fake.icon_name = "edit-copy";
    for (int i = 0; i < 20; i++) {
        fake.new_status ();
    }

    wait_for (() => item.icon_name == "edit-copy", "the new icon");
    pump (500);
    assert_cmpint (AtomicInt.get (ref reads), CompareOperator.GE, 1);
    assert_cmpint (AtomicInt.get (ref reads), CompareOperator.LE, 3);
    bus.remove_filter (filter);
}

/* An icon that never stops signalling is read a few times a second, not back to back */
void test_signal_stream () throws Error {
    var fake = new FakeItem () { icon_name = "folder" };
    exported += bus.register_object ("/Spinner", fake);
    var item = load_item (bus.unique_name, "/Spinner");

    int reads = 0;
    var filter = bus.add_filter ((connection, message, incoming) => {
        if (incoming && message.get_member () == "GetAll") {
            AtomicInt.inc (ref reads);
        }
        return message;
    });

    var until = get_monotonic_time () + 600 * TimeSpan.MILLISECOND;
    while (get_monotonic_time () < until) {
        fake.new_status ();
        pump (5);
    }

    assert_cmpint (AtomicInt.get (ref reads), CompareOperator.GE, 2);
    assert_cmpint (AtomicInt.get (ref reads), CompareOperator.LE, 8);
    fake.icon_name = "edit-copy";
    fake.new_status ();
    wait_for (() => item.icon_name == "edit-copy", "the last state");
    bus.remove_filter (filter);
}

/* Reading the same again changes nothing */
void test_unchanged_item () throws Error {
    var fake = new FakeItem () { icon_name = "folder" };
    exported += bus.register_object ("/Same", fake);
    var item = load_item (bus.unique_name, "/Same");

    int changes = 0;
    item.changed.connect (() => changes++);
    fake.new_status ();
    pump (300);
    assert_cmpint (changes, CompareOperator.EQ, 0);

    fake.title = "Other";
    fake.new_status ();
    wait_for (() => changes == 1, "the new title");
}

/* The item's own icon folder is searched again only for another icon, or when the item says the icon is new */
void test_own_icon_kept () throws Error {
    var dir = DirUtils.make_tmp ("sni-kept-XXXXXX");
    var file = Path.build_filename (dir, "spin.png");
    FileUtils.set_contents (file, "x");

    var fake = new FakeItem () { icon_name = "spin", icon_theme_path = dir };
    exported += bus.register_object ("/Kept", fake);
    var item = load_item (bus.unique_name, "/Kept");
    var button = new SNI.ItemButton (item);
    var window = window_with (button);
    var first = image_of (button).paintable;
    assert_true (first is Gtk.IconPaintable);

    fake.title = "Renamed";
    fake.new_status ();
    wait_for (() => button.tooltip_text == "Renamed", "title");
    assert_true (image_of (button).paintable == first);

    // The file was written again under the same name
    fake.new_icon ();
    wait_for (() => image_of (button).paintable != first, "the icon to be read again");
    assert_true (image_of (button).paintable is Gtk.IconPaintable);

    FileUtils.remove (file);
    DirUtils.remove (dir);
}

/* A new icon signalled just before a read that fails is still taken as new by the next read */
void test_new_icon_read_fails () throws Error {
    var dir = DirUtils.make_tmp ("sni-retry-XXXXXX");
    var file = Path.build_filename (dir, "spin.png");
    FileUtils.set_contents (file, "x");

    var fake = new FakeItem () { icon_name = "spin", icon_theme_path = dir };
    exported += bus.register_object ("/Retry", fake);
    var item = load_item (bus.unique_name, "/Retry");
    var button = new SNI.ItemButton (item);
    var window = window_with (button);
    var first = image_of (button).paintable;
    assert_true (first is Gtk.IconPaintable);

    int refused = 0;
    var filter = bus.add_filter ((connection, message, incoming) => {
        if (incoming && message.get_member () == "GetAll" && AtomicInt.compare_and_exchange (ref refused, 0, 1)) {
            try {
                connection.send_message (new DBusMessage.method_error_literal (
                    message, "org.freedesktop.DBus.Error.Failed", "busy"), DBusSendMessageFlags.NONE, null);
            } catch (Error e) {
                error (e.message);
            }
            return null;
        }
        return message;
    });

    // The file was written again under the same name, and asking about it fails
    fake.new_icon ();
    wait_for (() => AtomicInt.get (ref refused) == 1, "the refused read");
    pump (300);
    assert_true (image_of (button).paintable == first);

    // The next read finds the same properties, and the icon is still to be read again
    fake.new_status ();
    wait_for (() => image_of (button).paintable != first, "the icon to be read again");
    assert_true (image_of (button).paintable is Gtk.IconPaintable);

    bus.remove_filter (filter);
    FileUtils.remove (file);
    DirUtils.remove (dir);
}

/* A tray item that is dropped is freed with its menu, and stops listening */
void test_item_freed () throws Error {
    var fake_menu = new FakeMenu () { layout = sample_layout () };
    exported += bus.register_object ("/Menu", fake_menu);
    exported += bus.register_object ("/Act", new ActivatableItem ());

    var item = load_item (bus.unique_name, "/Act");
    wait_for (() => item.menu.cached != null, "layout");
    var weak_item = WeakRef (item);
    var weak_menu = WeakRef (item.menu);
    item = null;
    wait_for (() => weak_item.get () == null, "the item to be freed");
    wait_for (() => weak_menu.get () == null, "the menu to be freed");
}

/* A tray button taken away while its menu is open goes, and so does the popover */
void test_freed_while_open () throws Error {
    exported += bus.register_object ("/Menu", new FakeMenu () { layout = sample_layout () });
    exported += bus.register_object ("/Act", new ActivatableItem ());

    var item = load_item (bus.unique_name, "/Act");
    wait_for (() => item.menu.cached != null, "layout");
    var button = new SNI.ItemButton (item);
    var window = window_with (button);

    button.press (Gdk.BUTTON_SECONDARY);
    var popover = popover_of (button);
    wait_for (() => find_row (popover, "Open") != null, "rows");
    var weak_popover = WeakRef (popover);
    var weak_button = WeakRef (button);
    popover = null;
    window.child = null;
    button = null;
    wait_for (() => weak_button.get () == null, "the button to be freed");
    wait_for (() => weak_popover.get () == null, "the popover to be freed");
}

/* The same layout sent again leaves the open menu's rows alone */
void test_same_layout () throws Error {
    var fake_menu = new FakeMenu () { layout = sample_layout () };
    exported += bus.register_object ("/Menu", fake_menu);

    var menu = new SNI.DBusMenu (bus.unique_name, "/Menu");
    var popover = new SNI.MenuPopover (menu);
    var button = new Gtk.Button ();
    var window = window_with (button);
    popover.set_parent (button);
    popover.open ();
    wait_for (() => find_row (popover, "Open") != null, "rows");
    var row = find_row (popover, "Open");

    bool done = false;
    menu.refresh.begin (() => done = true);
    wait_for (() => done, "refresh");
    assert_true (find_row (popover, "Open") == row);

    popover.unparent ();
}

void test_menu_states () throws Error {
    var fake_menu = new FakeMenu () { fail = true };
    exported += bus.register_object ("/Broken", fake_menu);

    var menu = new SNI.DBusMenu (bus.unique_name, "/Broken");
    var popover = new SNI.MenuPopover (menu);
    var button = new Gtk.Button ();
    var window = window_with (button);
    popover.set_parent (button);
    popover.open ();
    assert_cmpstr (((Gtk.Label) all (popover, "label")[0]).label, CompareOperator.EQ, "Loading…");
    wait_for (() => menu.last_error != null, "error");
    assert_true ("menu is broken" in menu.last_error);
    assert_cmpstr (((Gtk.Label) all (popover, "label")[0]).label, CompareOperator.EQ, "Menu unavailable");

    // It recovers once the application answers again
    fake_menu.fail = false;
    fake_menu.layout = sample_layout ();
    bool done = false;
    menu.refresh.begin (() => done = true);
    wait_for (() => done, "recovery");
    assert_null (menu.last_error);
    assert_nonnull (find_row (popover, "Open"));

    popover.unparent ();
}

/* Items that only have a menu show it on primary click, also when Activate turns out to be missing */
void test_menu_only_items () throws Error {
    var fake_menu = new FakeMenu () { layout = sample_layout () };
    exported += bus.register_object ("/OnlyMenu", fake_menu);

    foreach (var is_menu in new bool[] { true, false }) {
        var fake = new FakeItem () { item_is_menu = is_menu, menu = new ObjectPath ("/OnlyMenu") };
        var path = is_menu ? "/IsMenu" : "/NoActivate";
        var id = bus.register_object (path, fake);
        var item = load_item (bus.unique_name, path);
        assert_true (item.item_is_menu == is_menu);

        var button = new SNI.ItemButton (item);
        var window = window_with (button);
        button.press (Gdk.BUTTON_PRIMARY);
        wait_for (() => popover_of (button) != null, "menu");
        popover_of (button).popdown ();
        wait_for (() => popover_of (button) == null, "closed");
        window.destroy ();
        bus.unregister_object (id);
    }
}

void register_item (DBusConnection client, string service) throws Error {
    bool done = false;
    client.call.begin (
        "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.kde.StatusNotifierWatcher",
        "RegisterStatusNotifierItem", new Variant ("(s)", service), null, DBusCallFlags.NONE, -1, null,
        (o, res) => {
            try {
                client.call.end (res);
            } catch (Error e) {
                error (e.message);
            }
            done = true;
        }
    );
    wait_for (() => done, "registration");
}

string[] registered (DBusConnection client) throws Error {
    Variant? reply = null;
    client.call.begin (
        "org.kde.StatusNotifierWatcher", "/StatusNotifierWatcher", "org.freedesktop.DBus.Properties",
        "Get", new Variant ("(ss)", "org.kde.StatusNotifierWatcher", "RegisteredStatusNotifierItems"),
        null, DBusCallFlags.NONE, -1, null,
        (o, res) => {
            try {
                reply = client.call.end (res);
            } catch (Error e) {
                error (e.message);
            }
        }
    );
    wait_for (() => reply != null, "item list");
    return reply.get_child_value (0).get_variant ().dup_strv ();
}

/* The whole indicator: it is the watcher, and items come and go with their applications */
void test_indicator () throws Error {
    var module = Module.open (null, ModuleFlags.LAZY);
    assert_null (get_indicator (module, Wingpanel.ServerType.GREETER));

    var indicator = get_indicator (module, Wingpanel.ServerType.SESSION);
    assert_cmpstr (indicator.code_name, CompareOperator.EQ, "sni");
    assert_null (indicator.get_widget ());
    var box = (Gtk.Box) indicator.get_display_widget ();
    var window = window_with (box);

    var client = new_client ();
    var fake = new FakeItem () { icon_name = "folder" };
    client.register_object ("/StatusNotifierItem", fake);
    var owner = bus;
    wait_for (() => {
        try {
            var reply = owner.call_sync (
                "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "NameHasOwner",
                new Variant ("(s)", "org.kde.StatusNotifierWatcher"), null, DBusCallFlags.NONE, -1
            );
            return reply.get_child_value (0).get_boolean ();
        } catch (Error e) {
            return false;
        }
    }, "watcher name");

    register_item (client, "/StatusNotifierItem");
    register_item (client, "/StatusNotifierItem"); // twice is once
    wait_for (() => box.get_first_child () != null, "tray button");
    pump (200);
    assert_null (box.get_first_child ().get_next_sibling ());
    assert_true (indicator.visible);
    assert_cmpint (registered (client).length, CompareOperator.EQ, 1);
    assert_cmpstr (registered (client)[0], CompareOperator.EQ, client.unique_name + "/StatusNotifierItem");

    client.close_sync ();
    wait_for (() => box.get_first_child () == null, "button to go");
    assert_false (indicator.visible);
    assert_cmpint (registered (owner).length, CompareOperator.EQ, 0);

    // An application that quits before its item was read leaves nothing behind
    var brief = new_client ();
    register_item (brief, "/StatusNotifierItem");
    brief.close_sync ();
    pump (500);
    assert_null (box.get_first_child ());
    assert_false (indicator.visible);

    // Nor one that quits while still being asked about its item
    var silent = new_client ();
    var asked = 0;
    silent.add_filter ((connection, message, incoming) => {
        if (incoming && message.get_member () == "GetAll") {
            AtomicInt.inc (ref asked);
            return null; // never answered
        }
        return message;
    });
    register_item (silent, "/StatusNotifierItem");
    wait_for (() => AtomicInt.get (ref asked) > 0, "the question");
    silent.close_sync ();
    pump (500);
    assert_null (box.get_first_child ());
    assert_false (indicator.visible);
}

/* Another tray already owns the watcher name: follow its items */
void test_follow () throws Error {
    // In a process of its own: the indicator of another case would still own the watcher name
    if (!Test.subprocess ()) {
        Test.trap_subprocess (null, 60 * TimeSpan.SECOND, TestSubprocessFlags.DEFAULT);
        Test.trap_assert_passed ();
        return;
    }
    var other = new_client ();
    var watcher = new FakeWatcher ();
    watcher.items = { "org.example.First/Item" };
    other.register_object ("/StatusNotifierWatcher", watcher);
    var reply = other.call_sync (
        "org.freedesktop.DBus", "/org/freedesktop/DBus", "org.freedesktop.DBus", "RequestName",
        new Variant ("(su)", "org.kde.StatusNotifierWatcher", 0), null, DBusCallFlags.NONE, -1
    );
    assert_cmpuint (reply.get_child_value (0).get_uint32 (), CompareOperator.EQ, 1);

    var manager = new SNI.Manager ();
    string[] added = {};
    string[] removed = {};
    manager.item_added.connect ((name, path) => added += name + " " + path);
    manager.item_removed.connect ((name, path) => removed += name + " " + path);

    wait_for (() => added.length == 1, "existing item");
    assert_cmpstr (added[0], CompareOperator.EQ, "org.example.First /Item");

    watcher.status_notifier_item_registered ("org.example.Second");
    wait_for (() => added.length == 2, "new item");
    assert_cmpstr (added[1], CompareOperator.EQ, "org.example.Second /StatusNotifierItem");

    watcher.status_notifier_item_unregistered ("/no/owner"); // unusable without a sender
    watcher.status_notifier_item_unregistered ("org.example.First/Item");
    wait_for (() => removed.length > 0, "removal");
    assert_cmpint (removed.length, CompareOperator.EQ, 1);
    assert_cmpstr (removed[0], CompareOperator.EQ, "org.example.First /Item");
}

// Kept until the process ends, when its daemon is stopped with it
TestDBus test_bus;

int main (string[] args) {
    Test.init (ref args);
    Log.set_always_fatal (LogLevelFlags.LEVEL_ERROR | LogLevelFlags.LEVEL_CRITICAL);

    var x11 = Environment.get_variable ("DISPLAY");
    var wayland = Environment.get_variable ("WAYLAND_DISPLAY");
    test_bus = new TestDBus (TestDBusFlags.NONE);
    test_bus.up (); // which forgets the display
    // The system bus is the test's own too, so the real one is never used
    Environment.set_variable ("DBUS_SYSTEM_BUS_ADDRESS", test_bus.get_bus_address (), true);
    if (x11 != null) {
        Environment.set_variable ("DISPLAY", x11, true);
    }
    if (wayland != null) {
        Environment.set_variable ("WAYLAND_DISPLAY", wayland, true);
    }
    if (!Gtk.init_check ()) {
        return 77;
    }

    Test.add_func ("/tray/split-service", test_split_service);
    var suite = new TestSuite ("tray");
    suite.add (new TestCase ("item-and-button", set_up, (fixture) => {
        try {
            test_item_and_button ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("menu-popover", set_up, (fixture) => {
        try {
            test_menu_popover ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("freed", set_up, (fixture) => {
        try {
            test_freed ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("signal-burst", set_up, (fixture) => {
        try {
            test_signal_burst ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("menu-states", set_up, (fixture) => {
        try {
            test_menu_states ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("menu-only-items", set_up, (fixture) => {
        try {
            test_menu_only_items ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("indicator", set_up, (fixture) => {
        try {
            test_indicator ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("follow", set_up, (fixture) => {
        try {
            test_follow ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("signal-stream", set_up, (fixture) => {
        try {
            test_signal_stream ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("unchanged-item", set_up, (fixture) => {
        try {
            test_unchanged_item ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("own-icon-kept", set_up, (fixture) => {
        try {
            test_own_icon_kept ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("new-icon-read-fails", set_up, (fixture) => {
        try {
            test_new_icon_read_fails ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("item-freed", set_up, (fixture) => {
        try {
            test_item_freed ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("freed-while-open", set_up, (fixture) => {
        try {
            test_freed_while_open ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    suite.add (new TestCase ("same-layout", set_up, (fixture) => {
        try {
            test_same_layout ();
        } catch (Error e) {
            assert_no_error (e);
        }
    }, tear_down));
    TestSuite.get_root ().add_suite ((owned) suite);
    return Test.run ();
}
