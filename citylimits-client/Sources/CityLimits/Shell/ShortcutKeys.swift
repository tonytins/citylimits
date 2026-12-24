import CityLimitsCore
import Raylib

/// The keys held with a letter for a shortcut, such as Ctrl+S. Command does what Control does, for
/// a Mac, where both work.
@MainActor
enum ShortcutKeys {
    static var areHeld: Bool {
        [KeyboardKey.leftControl, .rightControl, .leftSuper, .rightSuper].contains { IsKeyDown($0) }
    }

    /// Undo or redo, when its keys were just pressed: Ctrl+Z, and Ctrl+Y or Shift+Ctrl+Z. Held
    /// down, they go on.
    static var undoOrRedo: CityCommand? {
        guard areHeld else { return nil }
        func pressed(_ key: KeyboardKey) -> Bool { IsKeyPressed(key) || IsKeyPressedRepeat(key) }
        if pressed(.y) { return .redo }
        guard pressed(.z) else { return nil }
        return IsKeyDown(.leftShift) || IsKeyDown(.rightShift) ? .redo : .undo
    }
}
