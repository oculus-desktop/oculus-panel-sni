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
