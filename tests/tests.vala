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
    assert (texture != null);
    assert (texture.width == 2);
    assert (texture.height == 1);

    assert (SNI.IconPixmap.to_texture (null, 16) == null);
}

void test_pixmap_rejects_short_data () {
    uint8[] raw = { 0xff, 0xff };
    var data = bytes_variant (raw);
    var entry = new Variant ("(ii@ay)", 4, 4, data);
    var pixmaps = new Variant.array (new VariantType ("(iiay)"), { entry });
    assert (SNI.IconPixmap.to_texture (pixmaps, 16) == null);
}

void test_mnemonics () {
    assert (SNI.MenuNode.strip_mnemonic ("_Quit") == "Quit");
    assert (SNI.MenuNode.strip_mnemonic ("Save__As") == "Save_As");
}

void test_layout_parse () {
    var props_label = new Variant ("{sv}", "label", new Variant.string ("_Open"));
    var props = new Variant.array (new VariantType ("{sv}"), { props_label });
    var child = new Variant ("(i@a{sv}@av)", 1, props, new Variant.array (VariantType.VARIANT, {}));
    var kids = new Variant.array (VariantType.VARIANT, { new Variant.variant (child) });
    var root = new Variant ("(i@a{sv}@av)", 0,
        new Variant.array (new VariantType ("{sv}"), {}), kids);

    var node = SNI.MenuNode.parse (root);
    assert (node != null);
    assert (node.children.size == 1);
    assert (node.children[0].label == "Open");
    assert (node.has_submenu);
}

public int main (string[] args) {
    Test.init (ref args);
    Test.add_func ("/sni/pixmap/decode", test_pixmap_decode);
    Test.add_func ("/sni/pixmap/short", test_pixmap_rejects_short_data);
    Test.add_func ("/sni/menu/mnemonics", test_mnemonics);
    Test.add_func ("/sni/menu/parse", test_layout_parse);
    return Test.run ();
}
