//@ pragma UseQApplication
import Quickshell
import "colorpicker"
import "overview"
import "launcher"
import "screenshot"
import "dock"
import "display"
import "sounds"

ShellRoot {
    VolumeOsd {}
    ScreenshotOsd {}
    SettingsWindow {}
    PowerMenu {}
    Bar { id: topBar; sidePanel: sidePanel; connPopup: connPopup; screenshot: screenshot }
    SidePanel { id: sidePanel; screenshot: screenshot }
    QuickConnPopup { id: connPopup }
    Todo {}
    ColorPicker {}
    DisplayGuard {}
    Lock {}
    WorkspaceOverview {}
    Launcher {}
    Screenshot { id: screenshot }
    DockSuite { bar: topBar }
    DisplaySwitcher {}
    OpacitySwitcher {}
    SoundEvents {}
}
