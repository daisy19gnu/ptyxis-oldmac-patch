# A tiny project for tests/test_cxx_cross.sh: checks that the cross file
# builds C++20 with libc++ and finds GLib from the 10.11 build.
project('meson-cross', ['c', 'cpp'], default_options: ['cpp_std=c++20'])
executable('cxx20-hello', '../../cxx20-hello.cc')
executable('glib-hello', 'glib-hello.c', dependencies: dependency('glib-2.0'))
