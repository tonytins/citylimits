import CityLimitsCore
import Raylib

/// The keys held with a letter for a shortcut, such as Ctrl+S. Command does what Control does, for
/// a Mac, where both work.
@MainActor
enum ShortcutKeys {
    static var areHeld: Bool {
        [KeyboardKey.leftControl, .rightControl, .leftSuper, .rightSuper].contains { IsKeyDown($0) }
    }

    /// Whether the console's keys were just pressed: Shift+Ctrl+C.
    static var opensConsole: Bool { areHeld && isShiftHeld && IsKeyPressed(.c) }

    private static var isShiftHeld: Bool { IsKeyDown(.leftShift) || IsKeyDown(.rightShift) }

    /// Undo or redo, when its keys were just pressed: Ctrl+Z, and Ctrl+Y or Shift+Ctrl+Z. Held
    /// down, they go on.
    static var undoOrRedo: CityCommand? {
        guard areHeld else { return nil }
        func pressed(_ key: KeyboardKey) -> Bool { IsKeyPressed(key) || IsKeyPressedRepeat(key) }
        if pressed(.y) { return .redo }
        guard pressed(.z) else { return nil }
        return isShiftHeld ? .redo : .undo
    }
}
