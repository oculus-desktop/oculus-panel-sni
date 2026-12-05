/*
 * SPDX-License-Identifier: GPL-3.0-or-later
 * Oculus Desktop: StatusNotifierItem tray indicator. Downstream only.
 */

namespace SNI.IconPixmap {
    /**
     * Picks the best pixmap from an IconPixmap property value (type a(iiay)) for
     * the wanted pixel size and returns it as a texture, or null if none is usable.
     * Pixel data is ARGB32 in network byte order (bytes A, R, G, B), non-premultiplied.
     */
    public Gdk.Texture? to_texture (Variant? pixmaps, int wanted_size) {
        if (pixmaps == null || !pixmaps.is_of_type (new VariantType ("a(iiay)"))) {
            return null;
        }

        int best_w = 0, best_h = 0;
        Bytes? best_bytes = null;

        var iter = pixmaps.iterator ();
        Variant? entry;
        while ((entry = iter.next_value ()) != null) {
            int w = entry.get_child_value (0).get_int32 ();
            int h = entry.get_child_value (1).get_int32 ();
            var data = entry.get_child_value (2);
            if (w <= 0 || h <= 0 || w > 4096 || h > 4096 || data.get_size () < (size_t) w * h * 4) {
                continue;
            }

            bool better;
            if (best_bytes == null) {
                better = true;
            } else if (best_w < wanted_size) {
                better = w > best_w;                    // still too small: any larger is better
            } else {
                better = w >= wanted_size && w < best_w; // big enough: prefer the smallest such
            }

            if (better) {
                best_w = w;
                best_h = h;
                best_bytes = data.get_data_as_bytes ();
            }
        }

        if (best_bytes == null) {
            return null;
        }

        return new Gdk.MemoryTexture (best_w, best_h, Gdk.MemoryFormat.A8R8G8B8, best_bytes, (size_t) best_w * 4);
    }
}
