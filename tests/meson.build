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

# Needs a display (exits 77 without one) and a session bus of its own
dbus_run_session = find_program('dbus-run-session', required: false)

widget_tests = executable(
    'sni-widget-tests',
    'widgets.vala',
    core_sources,
    ui_sources,
    config_file,
    dependencies: dependencies,
    build_by_default: false
)

if dbus_run_session.found()
    test('tray', dbus_run_session, args: ['--', widget_tests], depends: widget_tests)
    test('tray-follows-another-watcher', dbus_run_session, args: ['--', widget_tests, 'follow'], depends: widget_tests)
endif
