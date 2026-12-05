# oculus-panel-sni

StatusNotifierItem (system tray) indicator for Wingpanel on Oculus Desktop.

- Owns `org.kde.StatusNotifierWatcher` on the session bus (follows an existing watcher if one is already running).
- Shows one panel icon per tray item. Left click = `Activate`, middle click = `SecondaryActivate`, right click = the item's `com.canonical.dbusmenu` rendered as a `Gtk.Popover` (or `ContextMenu` for items without a menu), scroll = `Scroll`.
- Decodes `IconPixmap` (ARGB32) into `Gdk.MemoryTexture`.

Downstream only: elementary does not accept AI-assisted contributions, so this is never sent upstream. See Oculus ADR 0007.

Known gaps: not compiled yet; no host-registration name (`org.kde.StatusNotifierHost-*`); menus open at the item, not at pointer coordinates; keyboard navigation inside menus is plain Gtk focus.
