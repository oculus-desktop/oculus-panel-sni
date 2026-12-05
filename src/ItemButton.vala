/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** The panel icon for one tray item: handles clicks, middle click and scroll. */
public class SNI.ItemButton : Gtk.Box {
    private const int ICON_SIZE = 16;

    public Item item { get; construct; }

    private Gtk.Image image;
    private MenuPopover? popover = null;
    private Gtk.IconTheme? extra_theme = null;

    public ItemButton (Item item) {
        Object (item: item);
    }

    construct {
        image = new Gtk.Image () { pixel_size = ICON_SIZE };
        append (image);
        margin_start = 3;
        margin_end = 3;

        var click = new Gtk.GestureClick () { button = 0 };
        click.pressed.connect ((n, x, y) => {
            click.set_state (Gtk.EventSequenceState.CLAIMED); // keep Wingpanel from opening its own popover
        });
        click.released.connect ((n, x, y) => {
            switch (click.get_current_button ()) {
                case Gdk.BUTTON_PRIMARY:
                    primary ();
                    break;
                case Gdk.BUTTON_MIDDLE:
                    item.secondary_activate.begin ();
                    break;
                case Gdk.BUTTON_SECONDARY:
                    secondary ();
                    break;
            }
        });
        add_controller (click);

        var scroll = new Gtk.EventControllerScroll (
            Gtk.EventControllerScrollFlags.BOTH_AXES | Gtk.EventControllerScrollFlags.DISCRETE
        );
        scroll.scroll.connect ((dx, dy) => {
            if (dy != 0) {
                item.scroll.begin ((int) dy, "vertical");
            } else if (dx != 0) {
                item.scroll.begin ((int) dx, "horizontal");
            }
            return true;
        });
        add_controller (scroll);

        item.changed.connect (update);
        item.throw_failed.connect ((method) => {
            // Items that do not implement Activate (menu-only items) fall back to their menu.
            if (method == "Activate") {
                show_menu ();
            }
        });
        update ();
    }

    ~ItemButton () {
        if (popover != null) {
            popover.unparent ();
        }
    }

    private void primary () {
        if (item.item_is_menu && item.menu != null) {
            show_menu ();
        } else {
            item.activate.begin ();
        }
    }

    private void secondary () {
        if (item.menu != null) {
            show_menu ();
        } else {
            item.context_menu.begin ();
        }
    }

    private void show_menu () {
        if (item.menu == null) {
            return;
        }

        if (popover != null) {
            return;
        }

        // A fresh popover per opening: a long-lived one left a ghost surface under the panel after closing.
        var p = new MenuPopover (item.menu);
        popover = p;
        p.set_parent (this);
        p.closed.connect (() => {
            Idle.add (() => {
                if (popover == p) {
                    popover = null;
                }
                p.unparent ();
                return Source.REMOVE;
            });
        });
        p.open ();
    }

    private void update () {
        visible = item.status != "Passive";
        tooltip_text = item.title != "" ? item.title : null;

        var name = (item.status == "NeedsAttention" && item.attention_icon_name != "")
            ? item.attention_icon_name : item.icon_name;
        var pixmap = (item.status == "NeedsAttention" && item.attention_icon_pixmap != null)
            ? item.attention_icon_pixmap : item.icon_pixmap;

        if (item.icon_theme_path != "") {
            var theme = Gtk.IconTheme.get_for_display (get_display ());
            var paths = theme.get_search_path ();
            if (!(item.icon_theme_path in paths)) {
                theme.add_search_path (item.icon_theme_path);
            }
        }

        if (name != "" && has_icon (name)) {
            image.icon_name = name;
            return;
        }

        var texture = IconPixmap.to_texture (pixmap, ICON_SIZE * scale_factor);
        if (texture != null) {
            image.paintable = texture;
        } else if (name != "") {
            image.icon_name = name; // theme will substitute its missing-icon
        } else {
            image.icon_name = "image-missing";
        }
    }

    private bool has_icon (string name) {
        if (name.has_prefix ("/")) {
            return false; // absolute paths are not supported by Gtk.Image.icon_name
        }
        return Gtk.IconTheme.get_for_display (get_display ()).has_icon (name);
    }
}
