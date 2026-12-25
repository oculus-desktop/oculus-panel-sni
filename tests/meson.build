test_exe = executable(
    'sni-tests',
    'tests.vala',
    core_sources,
    dependencies: [
        dependency('glib-2.0'),
        dependency('gobject-2.0'),
        dependency('gee-0.8'),
        dependency('gtk4')
    ]
)

test('sni-tests', test_exe)

# Needs a display (exits 77 without one) and starts a session bus of its own

widget_tests = executable(
    'sni-widget-tests',
    'widgets.vala',
    core_sources,
    ui_sources,
    config_file,
    dependencies: dependencies,
    build_by_default: false
)

if find_program('dbus-daemon', required: false).found()
    test('tray', widget_tests, timeout: 90)
endif
