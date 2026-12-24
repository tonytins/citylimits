import Raylib

/// The keys held with a letter for a shortcut, such as Ctrl+S. Command does what Control does, for
/// a Mac, where both work.
@MainActor
enum ShortcutKeys {
    static var areHeld: Bool {
        [KeyboardKey.leftControl, .rightControl, .leftSuper, .rightSuper].contains { IsKeyDown($0) }
    }
}
