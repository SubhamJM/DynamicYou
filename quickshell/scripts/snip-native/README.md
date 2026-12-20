The annotation canvas, document and shape sources are from [Caelestia Shell](https://github.com/caelestia-dots/shell/tree/435cc227/plugin/src/Caelestia/Components) at revision 435cc227, distributed under GPLv3 (see COPYING). The local bridge loads a frozen frame and writes its annotated composite. Build with `bash build.sh` using Qt 6 development files, pkg-config and a C++20 compiler. Only the source ships in the repository. Generated plugins live in the per-user cache.

Local change to annotationdocument.hpp on 2026-12-20 adds cancellation of a keyboard preview. The bridge and integration are maintained by Dynamic You.

The region controls in `modules/matusnip/SnipRegionSelection.qml` adapt Caelestia’s `modules/overlays/RegionSelection.qml` to bounded screen coordinates. `SnipColorWheel.qml` adapts `components/controls/ColourPicker.qml` and `Scheme/colours.cpp`. The unmodified `oklchwheel.frag` is shipped as `shaders/snip-oklch.frag`. These adaptations use the same upstream revision and GPLv3 license. The editor keeps Dynamic You’s top-only placement and keyboard workflow.

To rebuild the wheel shader, run `/usr/lib/qt6/bin/qsb --qt6 -o shaders/snip-oklch.frag.qsb shaders/snip-oklch.frag` from the Quickshell configuration directory.
