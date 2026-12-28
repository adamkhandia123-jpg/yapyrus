# The download window, for dmgbuild (https://pypi.org/project/dmgbuild). build.sh passes in where the app is.
files = [defines["app"]]
symlinks = {"Applications": "/Applications"}
background = "Resources/disk.tiff"  # drawn by make-disk-picture.py
icon_locations = {"Yapyrus.app": (170, 178), "Applications": (510, 178)}
icon_size = 104
text_size = 13
window_rect = ((300, 240), (680, 592))
default_view = "icon-view"
show_status_bar = show_tab_view = show_toolbar = show_pathbar = show_sidebar = False
