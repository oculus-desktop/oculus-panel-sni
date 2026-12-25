/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** The panel icon for one tray item: handles clicks, middle click and scroll. */
public class SNI.ItemButton : Gtk.Box {
    class construct {
        // Wingpanel's stylesheet pads and highlights "indicator > revealer": the same cell as a native indicator
        set_css_name ("indicator");
    }

    private const int ICON_SIZE = 16;

    public Item item { get; construct; }

    private Gtk.Image image;
    private MenuPopover? popover = null;

    public ItemButton (Item item) {
        Object (item: item);
    }

    construct {
        image = new Gtk.Image () { pixel_size = ICON_SIZE };
        var cell = new Gtk.Revealer () { child = image, reveal_child = true, transition_type = Gtk.RevealerTransitionType.NONE };
        append (cell);

        var click = new Gtk.GestureClick () { button = 0 };
        click.pressed.connect ((n, x, y) => {
            click.set_state (Gtk.EventSequenceState.CLAIMED); // keep Wingpanel from opening its own popover
            press (click.get_current_button ());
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

    /** What a press of one mouse button does. */
    public void press (uint button) {
        switch (button) {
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
        set_state_flags (Gtk.StateFlags.CHECKED, false); // the highlight a native indicator has while its popover is open
        p.closed.connect (() => {
            unset_state_flags (Gtk.StateFlags.CHECKED);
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

        // The item's own directory wins over the system theme: names like "status_icon_0" clash.
        var own = IconLookup.in_path (item.icon_theme_path, name, ICON_SIZE, scale_factor);
        if (own != null) {
            image.paintable = own;
            return;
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
