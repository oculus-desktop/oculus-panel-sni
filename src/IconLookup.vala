/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

namespace SNI.IconLookup {
    /**
     * Looks an icon name up in one item's IconThemePath and nowhere else, or returns null.
     * Apps reuse names (every Chromium app uses "status_icon_N"), so item directories must
     * never share a theme. A new theme each time also picks up files written since.
     */
    public Gtk.IconPaintable? in_path (string theme_path, string name, int size, int scale) {
        if (theme_path == "" || name == "" || name.has_prefix ("/")) {
            return null;
        }

        var theme = new Gtk.IconTheme ();
        theme.search_path = { theme_path };
        if (!theme.has_icon (name)) {
            return null;
        }

        // GTK's built-in icons are always searched too; those belong to the system theme lookup.
        var icon = theme.lookup_icon (name, null, size, scale, Gtk.TextDirection.NONE, 0);
        var path = icon.file != null ? icon.file.get_path () : null;
        return (path != null && path.has_prefix (theme_path)) ? icon : null;
    }
}
