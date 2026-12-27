/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** Renders a com.canonical.dbusmenu tree as a native Gtk.Popover. */
public class SNI.MenuPopover : Gtk.Popover {
    public DBusMenu menu { get; construct; }

    private static Gtk.CssProvider? css_provider = null;

    private Gtk.Box content;
    private ulong updated_id = 0;

    public MenuPopover (DBusMenu menu) {
        Object (menu: menu, has_arrow: false, position: Gtk.PositionType.BOTTOM);
    }

    construct {
        content = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        child = content;
        // "indicator" gives the same margin, corner radius and padding as every other Wingpanel popover
        add_css_class ("indicator");
        add_css_class ("sni-menu");
        ensure_css ();

        updated_id = menu.updated.connect (show_current);
    }

    ~MenuPopover () {
        release ();
    }

    /** Stops following the menu and drops the rows, whose handlers hold on to the popover. */
    public void release () {
        if (updated_id != 0) {
            menu.disconnect (updated_id);
            updated_id = 0;
        }

        clear (content);
    }

    /**
     * The popover is parented to a panel icon, which carries Wingpanel's ".composited-indicator"
     * style (bold, white, drop shadow). Reset it so menu text looks like a normal menu.
     */
    private static void ensure_css () {
        if (css_provider != null) {
            return;
        }

        css_provider = new Gtk.CssProvider ();
        css_provider.load_from_string ("""
            popover.sni-menu.indicator > contents {
                min-width: 12rem;
            }

            popover.sni-menu contents,
            popover.sni-menu contents * {
                color: @theme_fg_color;
                font-weight: normal;
                text-shadow: none;
                -gtk-icon-shadow: none;
            }

            popover.sni-menu contents modelbutton:disabled * {
                opacity: 0.5;
            }
        """);
        Gtk.StyleContext.add_provider_for_display (
            Gdk.Display.get_default (), css_provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 1
        );
    }

    /** Rebuilds the rows from the cached layout, or shows why there are none. */
    private void show_current () {
        if (menu.cached != null && menu.cached.has_visible_children ()) {
            populate (content, menu.cached);
            return;
        }

        clear (content);
        content.append (new Gtk.Label (menu.last_error != null ? _("Menu unavailable") : _("Loading…")) {
            margin_top = 6,
            margin_bottom = 6,
            margin_start = 12,
            margin_end = 12,
            sensitive = false
        });
    }

    public void open () {
        show_current ();
        popup ();
        menu.refresh.begin (); // also covers apps that build their menu lazily; the rows update in place
    }

    private static void clear (Gtk.Box box) {
        for (var c = box.get_first_child (); c != null; c = box.get_first_child ()) {
            box.remove (c);
        }
    }

    private void populate (Gtk.Box box, MenuNode? parent) {
        clear (box);

        if (parent == null) {
            return;
        }

        foreach (var node in parent.children) {
            if (!node.visible) {
                continue;
            }

            if (node.is_separator) {
                box.append (new Gtk.Separator (Gtk.Orientation.HORIZONTAL) {
                    margin_top = 3,
                    margin_bottom = 3
                });
            } else {
                box.append (build_row (node));
            }
        }
    }

    /** A menu row styled like Wingpanel.PopoverMenuItem, but it never closes the popover by itself. */
    private class MenuRow : Gtk.Button {
        class construct {
            set_css_name ("modelbutton");
        }

        construct {
            accessible_role = MENU_ITEM;
        }
    }

    private Gtk.Widget build_row (MenuNode node) {
        // Fixed-width slot so labels line up whether or not a row has a check mark or icon
        var mark = new Gtk.Image () { pixel_size = 16 };
        if (node.toggle_type != "" && node.toggle_state == 1) {
            mark.icon_name = node.toggle_type == "radio" ? "radio-checked-symbolic" : "object-select-symbolic";
        } else if (node.icon_name != "") {
            mark.icon_name = node.icon_name;
        }

        var label = new Gtk.Label (node.label) {
            halign = Gtk.Align.START,
            hexpand = true,
            ellipsize = Pango.EllipsizeMode.END,
            max_width_chars = 40
        };

        var row = new Gtk.Box (Gtk.Orientation.HORIZONTAL, 6);
        row.append (mark);
        row.append (label);

        Gtk.Image? arrow = null;
        if (node.has_submenu) {
            arrow = new Gtk.Image.from_icon_name ("pan-end-symbolic");
            row.append (arrow);
        }

        var button = new MenuRow () {
            child = row,
            sensitive = node.enabled
        };
        button.update_property (Gtk.AccessibleProperty.LABEL, node.label, -1);

        if (!node.has_submenu) {
            button.clicked.connect (() => {
                popdown ();
                menu.send_event.begin (node.id);
            });
            return button;
        }

        // Submenus expand inline below their row.
        var sub_box = new Gtk.Box (Gtk.Orientation.VERTICAL, 0) { margin_start = 22 };
        var revealer = new Gtk.Revealer () { child = sub_box };
        populate (sub_box, node);

        button.clicked.connect (() => {
            var opening = !revealer.reveal_child;
            if (opening) {
                menu.about_to_show.begin (node.id);
            }
            revealer.reveal_child = opening;
            arrow.icon_name = opening ? "pan-down-symbolic" : "pan-end-symbolic";
        });

        var wrapper = new Gtk.Box (Gtk.Orientation.VERTICAL, 0);
        wrapper.append (button);
        wrapper.append (revealer);
        return wrapper;
    }
}
