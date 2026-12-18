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
    Bar { sidePanel: sidePanel }
    SidePanel { id: sidePanel }
    Todo {}
    ColorPicker {}
    DisplayGuard {}
    Lock {}
    WorkspaceOverview {}
    Launcher {}
    LucidShot {}
    DockSuite {}
    DisplaySwitcher {}
    OpacitySwitcher {}
    SoundEvents {}
}
