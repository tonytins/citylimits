import Foundation

/// Has the desktop open a site or a folder, with whatever it opens such things with.
///
/// raylib's OpenURL waits for the desktop's launcher, and the game with it.
struct Launcher {
    private let launcher = Process()

    init(opening target: String) throws {
        launcher.executableURL = URL(fileURLWithPath: "/usr/bin/env")
        #if os(macOS)
        launcher.arguments = ["open", target]
        #else
        launcher.arguments = ["xdg-open", target]
        #endif
        try launcher.run()
    }

    /// Whether it's done, and couldn't open it. Ask each frame, since the game's loop has no turns to give a callback.
    var hasFailed: Bool { !launcher.isRunning && launcher.terminationStatus != 0 }
}
