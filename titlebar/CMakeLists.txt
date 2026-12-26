cmake_minimum_required(VERSION 3.27)
project(sea-glass-titlebar VERSION 1.0 LANGUAGES CXX)
set(CMAKE_CXX_STANDARD 23)

add_library(titlebar SHARED main.cpp barDeco.cpp BarPassElement.cpp glass.cpp appName.cpp)
set_target_properties(titlebar PROPERTIES PREFIX "")
# Omarchy's titlebars come from the same source and are loaded next to these; unique
# symbols would be shared between the two.
target_compile_options(titlebar PRIVATE -fno-gnu-unique)

find_package(PkgConfig REQUIRED)
pkg_check_modules(deps REQUIRED IMPORTED_TARGET
  fontconfig hyprland hyprgraphics libdrm libinput libudev pangocairo pixman-1 wayland-server xkbcommon)
target_link_libraries(titlebar PRIVATE PkgConfig::deps)
