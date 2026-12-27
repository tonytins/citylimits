import Hudini
import Raylib

/// The keys Hudini leaves to the game. Tab does nothing else here, so its first press goes to the window in
/// front, or else the drawer, even while the city runs behind it, and Ctrl+Tab goes to that window's next tab or page. Shift
/// goes the other way.
@MainActor
enum WindowKeys {
    /// Call each frame, after the windows have had their input.
    static func update(_ windows: WindowManager) {
        guard !windows.tookInput, IsKeyPressed(.tab), let front = windows.frontWindow ?? windows.drawer, !front.isEditingTitle, let view = front.view,
            let controls = (windows.frontWindow == nil ? windows.drawerSnapshot() : windows.snapshot().last(where: \.isFront))?.controls
        else { return }
        func isHeld(_ keys: KeyboardKey...) -> Bool { keys.contains { IsKeyDown($0) } }
        let isBackward = isHeld(.leftShift, .rightShift)
        if isHeld(.leftControl, .rightControl) {
            if let page = page(after: controls, isBackward: isBackward) { view.setSelected(true, named: page) }
        } else if !isHeld(.leftAlt, .rightAlt, .leftSuper, .rightSuper), view.focusedControl == nil {
            let names = controls.map(\.name)
            _ = (isBackward ? names.reversed() : names).first { view.focus(named: $0) }
        }
    }

    /// The tab or sidebar page after the one shown, around the ends, passing over any that's greyed out,
    /// or nil without another.
    static func page(after controls: [ControlSnapshot], isBackward: Bool) -> String? {
        let pages = controls.filter { ($0.kind == .toolbarItem || $0.kind == .sidebarRow) && $0.isShown && !$0.isDisabled }
        guard pages.count > 1, let shown = pages.firstIndex(where: \.isSelected) else { return nil }
        return pages[(shown + (isBackward ? pages.count - 1 : 1)) % pages.count].name
    }
}
