// Dead Signal login screen, for greetd. Not part of the desktop shell: it runs before you log in.
//   qs -p ~/.config/quickshell/deadsignal/greeter.qml
// Try it from a normal session (no greetd, nothing is started; password `signal`, Ctrl+Q quits):
//   DEADSIGNAL_GREETER_DEMO=1 qs -p ~/.config/quickshell/deadsignal/greeter.qml
// To use it for real see "Login screen" in the README and scripts/greeter.sh.

import Quickshell
import qs.greeter

ShellRoot {
    Variants {
        model: Quickshell.screens
        GreeterWindow {}
    }
}
