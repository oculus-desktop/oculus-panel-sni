project(
    'sni',
    'vala', 'c',
    version: '0.1.0',
    meson_version: '>= 0.58'
)

gettext_name = 'com.oculusdesktop.panel.' + meson.project_name()
i18n = import('i18n')

prefix = get_option('prefix')
datadir = prefix / get_option('datadir')
libdir = prefix / get_option('libdir')

add_global_arguments('-DGETTEXT_PACKAGE="@0@"'.format(gettext_name), language: 'c')
add_project_arguments('-DG_LOG_DOMAIN="com.oculusdesktop.panel.sni"', language: 'c')

wingpanel_dep = dependency('wingpanel-9')
wingpanel_indicatorsdir = wingpanel_dep.get_variable('indicatorsdir', pkgconfig_define: ['libdir', libdir])

config_data = configuration_data()
config_data.set_quoted('LOCALEDIR', prefix / get_option('localedir'))
config_data.set_quoted('GETTEXT_PACKAGE', gettext_name)
config_file = configure_file(
    input: 'src/Config.vala.in',
    output: '@BASENAME@',
    configuration: config_data
)

# Pure helpers shared by the indicator and the tests
core_sources = files(
    'src/IconPixmap.vala',
    'src/IconLookup.vala',
    'src/DBusMenuModel.vala'
)

dependencies = [
    dependency('glib-2.0'),
    dependency('gobject-2.0'),
    dependency('gio-2.0'),
    dependency('gee-0.8'),
    dependency('gtk4', version: '>=4.10'),
    dependency('granite-7'),
    wingpanel_dep
]

shared_module(
    meson.project_name(),
    core_sources,
    files(
        'src/Indicator.vala',
        'src/Watcher.vala',
        'src/Item.vala',
        'src/DBusMenu.vala',
        'src/MenuPopover.vala',
        'src/ItemButton.vala'
    ),
    config_file,
    dependencies: dependencies,
    install: true,
    install_dir: wingpanel_indicatorsdir
)

subdir('data')
subdir('po')
subdir('tests')
