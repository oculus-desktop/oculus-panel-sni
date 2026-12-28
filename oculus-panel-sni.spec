# Oculus-original component (no upstream elementary repo): StatusNotifierItem tray for Wingpanel.

Name:           oculus-panel-sni
Version:        27.0
Release:        %autorelease -b 8
Summary:        System tray indicator for the panel
License:        GPL-3.0-or-later
URL:            https://github.com/oculus-desktop/oculus-panel-sni
# This spec lives in the source repository; the archive is "git archive" of the released commit
Source0:        %{name}-%{version}.tar.gz

BuildRequires:  dbus-daemon
BuildRequires:  meson
BuildRequires:  gcc
BuildRequires:  vala
BuildRequires:  gettext
BuildRequires:  desktop-file-utils
BuildRequires:  libappstream-glib
BuildRequires:  pkgconfig(gee-0.8)
BuildRequires:  pkgconfig(gio-2.0)
BuildRequires:  pkgconfig(glib-2.0)
BuildRequires:  pkgconfig(gobject-2.0)
BuildRequires:  pkgconfig(granite-7)
BuildRequires:  pkgconfig(gtk4)
BuildRequires:  pkgconfig(wingpanel-9)
Requires:       oculus-wingpanel >= 27.0-12

%description
The panel indicator that shows the tray icons of apps that use
StatusNotifierItem.

%prep
%autosetup

%build
%meson
%meson_build

%check
%meson_test

%install
%meson_install
for f in COPYING* LICENSE* COPYRIGHT*; do
    if [ -f "$f" ]; then install -Dpm0644 "$f" "%{buildroot}%{_licensedir}/%{name}/$f"; fi
done

%files
%license COPYING
%{_libdir}/wingpanel-9/
%{_metainfodir}/com.oculusdesktop.wingpanel.sni.metainfo.xml

%changelog
%autochangelog
