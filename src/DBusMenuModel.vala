/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

/** One node of a com.canonical.dbusmenu layout. */
public class SNI.MenuNode : Object {
    public int id { get; set; }
    public string label { get; set; default = ""; }
    public bool enabled { get; set; default = true; }
    public bool visible { get; set; default = true; }
    public bool is_separator { get; set; default = false; }
    public string toggle_type { get; set; default = ""; } // "", "checkmark", "radio"
    public int toggle_state { get; set; default = -1; }    // 0 off, 1 on, -1 unknown
    public string icon_name { get; set; default = ""; }
    public bool has_submenu { get; set; default = false; }
    public Gee.ArrayList<MenuNode> children { get; default = new Gee.ArrayList<MenuNode> (); }

    public bool has_visible_children () {
        foreach (var child in children) {
            if (child.visible) {
                return true;
            }
        }
        return false;
    }

    /** Parses a layout variant of type (ia{sv}av). */
    public static MenuNode? parse (Variant layout, int depth = 0) {
        if (depth > 16 || !layout.is_of_type (new VariantType ("(ia{sv}av)"))) {
            return null;
        }

        var node = new MenuNode ();
        node.id = layout.get_child_value (0).get_int32 ();

        var props = layout.get_child_value (1);
        node.label = strip_mnemonic (string_prop (props, "label"));
        node.enabled = bool_prop (props, "enabled", true);
        node.visible = bool_prop (props, "visible", true);
        node.is_separator = string_prop (props, "type") == "separator";
        node.toggle_type = string_prop (props, "toggle-type");
        node.icon_name = string_prop (props, "icon-name");
        var state = props.lookup_value ("toggle-state", VariantType.INT32);
        node.toggle_state = state != null ? state.get_int32 () : -1;
        node.has_submenu = string_prop (props, "children-display") == "submenu";

        var kids = layout.get_child_value (2);
        for (size_t i = 0; i < kids.n_children (); i++) {
            var child_variant = kids.get_child_value (i).get_variant ();
            var child = parse (child_variant, depth + 1);
            if (child != null) {
                node.children.add (child);
            }
        }

        if (node.children.size > 0) {
            node.has_submenu = true;
        }

        return node;
    }

    /** dbusmenu labels use "_" as mnemonic prefix; "__" is a literal underscore. */
    public static string strip_mnemonic (string label) {
        var sb = new StringBuilder ();
        for (int i = 0; i < label.length; i++) {
            if (label[i] == '_') {
                if (i + 1 < label.length && label[i + 1] == '_') {
                    sb.append_c ('_');
                    i++;
                }
                continue;
            }
            sb.append_c (label[i]);
        }
        return sb.str;
    }

    private static string string_prop (Variant props, string key) {
        var v = props.lookup_value (key, VariantType.STRING);
        return v != null ? v.get_string () : "";
    }

    private static bool bool_prop (Variant props, string key, bool fallback) {
        var v = props.lookup_value (key, VariantType.BOOLEAN);
        return v != null ? v.get_boolean () : fallback;
    }
}
