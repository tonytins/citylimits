import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The photos of each city, one at a time, in a modal window. The folder is looked through and the
/// photos are opened, captioned, and deleted on threads of their own, since any may take longer than
/// a frame.
@MainActor
final class AlbumWindow {
    /// What the window opens on.
    private struct Start {
        var photo: URL?
        var cityID: UUID?
    }

    let frame: WindowFrame
    private let view = Interface.view("album", fallbackSize: Vector2(x: 716, y: 428))
    private let folder: URL
    private var albums: [PhotoAlbum] = []
    private var looking: (found: InBackground<[PhotoAlbum]>, start: Start)?
    // The photo that's open, by its album's place in the list and its own in the album.
    private var shown: (album: Int, photo: Int)?
    private var opening: (file: URL, pixels: InBackground<Result<[UInt8], FormatError>>)?
    private var picture: Texture2D?
    // The photo in the picture, or nil for an empty one.
    private var pictured: URL?
    /// A caption being saved, or a photo being deleted, and what went wrong with it, if anything.
    private struct Change {
        let file: URL
        let isDeletion: Bool
        /// The caption it had before.
        let caption: String?
        let problem: InBackground<FormatError?>
    }
    // Made one after another, in order, so that two never write to one file.
    private var changes: [Change] = []
    // How long closing the game waits for them.
    private static let changeSeconds = 3.0
    // Whether the window was open at the last look, since it may be closed from outside.
    private var isShown = false
    private let question = WindowFrame(view: Interface.view("deletephoto", fallbackSize: Vector2(x: 340, y: 104)))
    /// Told what went wrong with a change once the window is closed.
    var onProblem: ((String) -> Void)?
    /// Whether there was any photo at the last look.
    private(set) var hasPhotos = false

    init(folder: URL) {
        self.folder = folder
        frame = WindowFrame(view: view, title: gameText.string(PhotoText.album))
    }

    /// Looks at whether there's any photo to open the window for.
    func lookForPhotos() { hasPhotos = CityPhotos.hasPhotos(in: folder) }

    /// Opens on `photo`, or on the last one of a city, or on the first album when neither is there.
    func open(at photo: URL? = nil, of cityID: UUID? = nil, in windows: WindowManager) {
        keepCaption()
        let (folder, last) = (folder, changes.last?.problem)
        looking = (InBackground {
            Self.wait(for: last)
            return CityPhotos.albums(in: folder)
        }, Start(photo: photo, cityID: cityID))
        isShown = true
        view.setText("", named: "warning")
        (albums, shown, opening, pictured) = ([], nil, nil, nil)
        view.list(named: "albums")?.items = []
        showPicture(nil)
        showDetails()
        view.setHidden(true, named: "none")
        windows.open(frame, modal: true, dimsBehind: true) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "close")): windows.close(frame)
            case .view(.selected(control: "albums", let index, item: _)): show(album: index)
            case .view(.pressed(control: "previous")): turn(by: -1)
            case .view(.pressed(control: "next")): turn(by: 1)
            case .view(.pressed(control: "delete")): askToDelete(in: windows)
            default: break
            }
        }
    }

    /// Takes the arrow keys, and picks up what the threads have done. Call before `BeginDrawing`.
    func refresh(in windows: WindowManager) {
        hearOfChanges()
        guard windows.isOpen(frame) else {
            // Nothing says a caption was typed, so it's kept once there's no more typing it.
            if isShown { keepCaption() }
            isShown = false
            return
        }
        if let looking, let found = looking.found.value {
            self.looking = nil
            list(found, from: looking.start)
        }
        if windows.frontWindow === frame, view.textArea(named: "caption")?.isFocused != true {
            if IsKeyPressed(.left) { turn(by: -1) }
            if IsKeyPressed(.right) { turn(by: 1) }
        }
        openPicture()
    }

    private func list(_ found: [PhotoAlbum], from start: Start) {
        albums = found
        fillList()
        guard !albums.isEmpty else { return }
        if let (album, photo) = start.photo.flatMap(place) {
            show(album: album, photo: photo)
        } else {
            show(album: albums.firstIndex { $0.cityID != nil && $0.cityID == start.cityID } ?? 0)
        }
    }

    private func fillList() {
        view.list(named: "albums")?.items = albums.map { $0.name ?? gameText.string(PhotoText.others) }
        view.setHidden(!albums.isEmpty, named: "none")
        hasPhotos = !albums.isEmpty
    }

    private func turn(by step: Int) {
        guard let shown, albums[shown.album].photos.indices.contains(shown.photo + step) else { return }
        show(album: shown.album, photo: shown.photo + step)
    }

    // Shows a photo, or an album's last.
    private func show(album: Int, photo: Int? = nil) {
        guard albums.indices.contains(album) else { return }
        keepCaption()
        shown = (album, photo ?? albums[album].photos.count - 1)
        view.list(named: "albums")?.selectedIndex = album
        showDetails()
    }

    private var photo: PhotoAlbum.Photo? { shown.map { albums[$0.album].photos[$0.photo] } }

    private func showDetails() {
        let count = shown.map { albums[$0.album].photos.count } ?? 0
        view.setText(shown.map { gameText.string(PhotoText.place, $0.photo + 1, count) } ?? "", named: "place")
        view.setDisabled((shown?.photo ?? 0) == 0, named: "previous")
        view.setDisabled((shown?.photo ?? 0) + 1 >= count, named: "next")
        view.setText(photo?.file.lastPathComponent ?? "", named: "file")
        let details = photo?.details
        view.setText(details?.city ?? "", named: "city")
        view.setText(details.map(Self.lines) ?? "", named: "details")
        view.setText(details?.caption ?? "", named: "caption")
        // A picture with no details has nowhere to keep a caption.
        for name in ["captionLabel", "caption"] { view.setHidden(details == nil, named: name) }
        view.setDisabled(photo == nil, named: "delete")
    }

    // MARK: Changing them

    // Saves what was typed about the photo that's open, if it says anything new.
    private func keepCaption() {
        guard let shown, let photo, let details = photo.details, let typed = view.text(named: "caption") else { return }
        let caption = Self.plain(typed)
        guard caption != details.caption ?? "" else { return }
        albums[shown.album].photos[shown.photo].details?.caption = caption.isEmpty ? nil : caption
        view.setText("", named: "warning")
        change(photo.file, isDeletion: false, caption: details.caption) { () throws(FormatError) in try CityPhotos.caption(photo.file, caption) }
    }

    // Pasted text may have tabs and such, which a caption can't.
    private static func plain(_ typed: String) -> String {
        let scalars = typed.unicodeScalars.map { $0.properties.generalCategory == .control && $0 != "\n" ? " " : $0 }
        return String(String.UnicodeScalarView(scalars)).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func askToDelete(in windows: WindowManager) {
        guard let file = photo?.file else { return }
        question.title = file.lastPathComponent
        windows.open(question, over: frame) { [unowned self, unowned windows] event in
            switch event {
            case .view(.pressed(control: "cancel")), .closeRequested: windows.close(question)
            case .view(.pressed(control: "delete")):
                windows.close(question)
                view.setText("", named: "warning")
                let folder = folder
                change(file, isDeletion: true, caption: nil) { () throws(FormatError) in try CityPhotos.delete(file, in: folder) }
            default: break
            }
        }
    }

    private func change(_ file: URL, isDeletion: Bool, caption: String?, _ work: @escaping @Sendable () throws(FormatError) -> Void) {
        let last = changes.last?.problem
        changes.append(Change(file: file, isDeletion: isDeletion, caption: caption, problem: InBackground {
            Self.wait(for: last)
            do throws(FormatError) {
                try work()
                return nil
            } catch {
                return error
            }
        }))
    }

    private nonisolated static func wait(for change: InBackground<FormatError?>?) {
        while let change, change.value == nil { Thread.sleep(forTimeInterval: 0.005) }
    }

    private func hearOfChanges() {
        while let change = changes.first, let problem = change.problem.value {
            changes.removeFirst()
            if let problem {
                warn("\(change.file.path): \(problem.message)")
                if !change.isDeletion { restoreCaption(change.caption, of: change.file) }
                let text = gameText.string(change.isDeletion ? PhotoText.notDeleted : .captionNotSaved, problem.message)
                if isShown { view.setText(text, named: "warning") } else { onProblem?(text) }
            } else if change.isDeletion {
                gameLog.info("Deleted the photo \(change.file.path)")
                drop(change.file)
            }
        }
    }

    // Puts back the caption a photo still has in its file, so what was typed is saved the next time
    // it's left, if it's still there.
    private func restoreCaption(_ caption: String?, of file: URL) {
        guard let (album, photo) = place(of: file) else { return }
        albums[album].photos[photo].details?.caption = caption
    }

    // Takes a deleted photo off the list, and its album once that's empty. If it was open, the one
    // after it takes its place, or the one before when it was the last.
    private func drop(_ file: URL) {
        guard let (album, place) = place(of: file) else { return }
        let open = photo?.file
        if open != file { keepCaption() }
        shown = nil
        albums[album].photos.remove(at: place)
        if albums[album].photos.isEmpty { albums.remove(at: album) }
        fillList()
        if let open, let (album, photo) = self.place(of: open) {
            show(album: album, photo: photo)
        } else if albums.isEmpty {
            pictured = nil
            showPicture(nil)
            showDetails()
        } else {
            let next = min(album, albums.count - 1)
            show(album: next, photo: min(place, albums[next].photos.count - 1))
        }
    }

    // A photo's album and its place in it.
    private func place(of file: URL) -> (album: Int, photo: Int)? {
        let path = file.standardizedFileURL.path
        for (index, album) in albums.enumerated() {
            if let photo = album.photos.firstIndex(where: { $0.file.standardizedFileURL.path == path }) { return (index, photo) }
        }
        return nil
    }

    private static func lines(_ details: PhotoDetails) -> String {
        let mayor = details.mayor.map { [MayorTitle.of($0)] } ?? []
        return (mayor + [
            gameText.string(SharedText.month, details.month, details.year),
            gameText.string(SharedText.population, Figures.count(details.people)),
            gameText.string(PhotoText.funds, Figures.money(details.funds)),
        ]).joined(separator: "\n")
    }

    // MARK: The picture

    // One is opened at a time. The one before stays up until the next is ready, so going through them
    // doesn't flicker, and those gone past meanwhile are never opened.
    private func openPicture() {
        if let opening, let pixels = opening.pixels.value {
            self.opening = nil
            if opening.file == photo?.file {
                pictured = opening.file
                switch pixels {
                case .success(let pixels): showPicture(pixels)
                case .failure(let error):
                    warn("\(opening.file.path) can't be shown: \(error.message)")
                    showPicture(nil, problem: gameText.string(PhotoText.cannotOpen, error.message))
                }
            }
        }
        guard opening == nil, let file = photo?.file, file != pictured else { return }
        let (width, height) = pictureSize
        opening = (file, InBackground { Result { () throws(FormatError) in try CityPhoto.framed(CityPhotos.read(file), width: width, height: height) } })
    }

    private var pictureSize: (width: Int, height: Int) {
        let bounds = view.bounds(named: "photo", at: .zero)
        return (max(1, Int(bounds?.width ?? 1)), max(1, Int(bounds?.height ?? 1)))
    }

    // Puts pixels as big as the frame in it, or nothing.
    private func showPicture(_ pixels: [UInt8]?, problem: String = "") {
        view.setText(problem, named: "problem")
        let (width, height) = pictureSize
        var pixels = pixels ?? CityPhoto.blank(width: width, height: height)
        guard pixels.count == width * height * 4 else { return }
        if picture == nil {
            picture = pixels.withUnsafeMutableBytes { bytes in
                LoadTextureFromImage(Image(data: bytes.baseAddress, width: width, height: height, mipmaps: 1, format: .uncompressedR8g8b8a8))
            }
            view.setImage(picture, named: "photo")
        } else if let picture, IsTextureValid(picture) {
            pixels.withUnsafeBytes { bytes in
                if let start = bytes.baseAddress { UpdateTexture(picture, start) }
            }
        }
    }

    func unload() {
        // The game may be closing, which would end a thread partway through a file.
        keepCaption()
        let deadline = Date(timeIntervalSinceNow: Self.changeSeconds)
        while let last = changes.last, last.problem.value == nil, Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        hearOfChanges()
        view.setImage(nil, named: "photo")
        if let picture { UnloadTexture(picture) }
        picture = nil
    }
}
