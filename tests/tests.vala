Variant bytes_variant (uint8[] raw) {
    var builder = new VariantBuilder (new VariantType ("ay"));
    foreach (var b in raw) {
        builder.add_value (new Variant.byte (b));
    }
    return builder.end ();
}

void test_pixmap_decode () {
    // 2x1 ARGB32 pixmap: opaque red, transparent
    uint8[] raw = { 0xff, 0xff, 0x00, 0x00, 0x00, 0x00, 0x00, 0x00 };
    var data = bytes_variant (raw);
    var entry = new Variant ("(ii@ay)", 2, 1, data);
    var pixmaps = new Variant.array (new VariantType ("(iiay)"), { entry });

    var texture = SNI.IconPixmap.to_texture (pixmaps, 16);
    assert_nonnull (texture);
    assert_cmpint (texture.width, CompareOperator.EQ, 2);
    assert_cmpint (texture.height, CompareOperator.EQ, 1);

    assert_null (SNI.IconPixmap.to_texture (null, 16));
}

void test_pixmap_rejects_short_data () {
    uint8[] raw = { 0xff, 0xff };
    var data = bytes_variant (raw);
    var entry = new Variant ("(ii@ay)", 4, 4, data);
    var pixmaps = new Variant.array (new VariantType ("(iiay)"), { entry });
    assert_null (SNI.IconPixmap.to_texture (pixmaps, 16));
}

void test_mnemonics () {
    assert_cmpstr (SNI.MenuNode.strip_mnemonic ("_Quit"), CompareOperator.EQ, "Quit");
    assert_cmpstr (SNI.MenuNode.strip_mnemonic ("Save__As"), CompareOperator.EQ, "Save_As");
}

void test_layout_parse () {
    var props_label = new Variant ("{sv}", "label", new Variant.string ("_Open"));
    var props = new Variant.array (new VariantType ("{sv}"), { props_label });
    var child = new Variant ("(i@a{sv}@av)", 1, props, new Variant.array (VariantType.VARIANT, {}));
    var kids = new Variant.array (VariantType.VARIANT, { new Variant.variant (child) });
    var root = new Variant ("(i@a{sv}@av)", 0,
        new Variant.array (new VariantType ("{sv}"), {}), kids);

    var node = SNI.MenuNode.parse (root);
    assert_nonnull (node);
    assert_cmpint (node.children.size, CompareOperator.EQ, 1);
    assert_cmpstr (node.children[0].label, CompareOperator.EQ, "Open");
    assert_true (node.has_submenu);
}

// Two apps use the same icon name in different IconThemePath directories.
void test_icon_path_is_per_item () {
    if (!Gtk.init_check ()) {
        Test.skip ("GTK needs a display to load icon themes");
        return;
    }

    try {
        string[] dirs = {};
        foreach (var app in new string[] { "one", "two" }) {
            var dir = DirUtils.make_tmp ("sni-" + app + "-XXXXXX");
            FileUtils.set_contents (Path.build_filename (dir, "status_icon_0.png"), app);
            dirs += dir;
        }

        foreach (var dir in dirs) {
            var icon = SNI.IconLookup.in_path (dir, "status_icon_0", 16, 1);
            assert_nonnull (icon);
            assert_cmpstr (icon.file.get_path (), CompareOperator.EQ, Path.build_filename (dir, "status_icon_0.png"));
        }

        assert_null (SNI.IconLookup.in_path (dirs[0], "not-there", 16, 1));
        assert_null (SNI.IconLookup.in_path (dirs[0], "image-missing", 16, 1));
        assert_null (SNI.IconLookup.in_path ("", "status_icon_0", 16, 1));

        foreach (var dir in dirs) {
            FileUtils.remove (Path.build_filename (dir, "status_icon_0.png"));
            DirUtils.remove (dir);
        }
    } catch (Error e) {
        error (e.message);
    }
}

public int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/sni/pixmap/decode", test_pixmap_decode);
    Test.add_func ("/sni/pixmap/short", test_pixmap_rejects_short_data);
    Test.add_func ("/sni/menu/mnemonics", test_mnemonics);
    Test.add_func ("/sni/menu/parse", test_layout_parse);
    Test.add_func ("/sni/icon/per-item-path", test_icon_path_is_per_item);
    return Test.run ();
}
