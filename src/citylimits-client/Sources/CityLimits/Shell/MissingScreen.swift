import Raylib

/// What the window shows when the game's text or its windows are missing, so there's no menu to say it on.
/// It needs none of the game's files, so its words are here, in the font raylib brings.
@MainActor
enum MissingScreen {
    /// What's missing that the game can't be shown without, or nil when it's all there.
    static var missing: String? {
        if gameText.isMissing { return "Its text is missing." }
        return Interface.isMissing ? "Its windows are missing." : nil
    }

    /// Shows what's `missing` until the player closes the window.
    static func run(_ missing: String) {
        let lines = [
            (30, "City Limits can't be shown"), (20, missing), (20, "Installing the game again puts it back."),
            (20, "Your cities and settings are untouched."), (20, "Press Escape to close."),
        ]
        while !WindowShouldClose() {
            BeginDrawing()
            ClearBackground(.black)
            var y = 40
            for (size, line) in lines {
                DrawText(line, 40, y, size, .white)
                y += size * 2
            }
            EndDrawing()
        }
    }
}
