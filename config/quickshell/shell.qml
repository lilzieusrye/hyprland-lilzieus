//@ pragma UseQApplication
import Quickshell
import "colorpicker"
import "overview"
import "launcher"
import "lucidshot"
import "dock"
import "display"
import "sounds"

ShellRoot {
    VolumeOsd {}
    ScreenshotOsd {}
    SettingsWindow {}
    PowerMenu {}
    Bar { id: topBar; sidePanel: sidePanel; connPopup: connPopup }
    SidePanel { id: sidePanel }
    QuickConnPopup { id: connPopup }
    Todo {}
    ColorPicker {}
    DisplayGuard {}
    Lock {}
    WorkspaceOverview {}
    Launcher {}
    LucidShot {}
    DockSuite { bar: topBar }
    DisplaySwitcher {}
    OpacitySwitcher {}
    SoundEvents {}
}
