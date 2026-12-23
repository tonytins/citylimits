import CityLimitsCore
import CityLimitsText
import Foundation
import Hudini
import Raylib

/// The photos of each city, one at a time, in a modal window. The folder is looked through and the
/// photos are opened on threads of their own, since either may take longer than a frame.
@MainActor
final class AlbumWindow {
    /// What the window opens on.
    private struct Start {
        var photo: URL?
        var cityID: UUID?
    }

    let frame: WindowFrame
    private let view = Interface.view("album", fallbackSize: Vector2(x: 716, y: 352))
    private let folder: URL
    private var albums: [PhotoAlbum] = []
    private var looking: (found: InBackground<[PhotoAlbum]>, start: Start)?
    // The photo that's open, by its album's place in the list and its own in the album.
    private var shown: (album: Int, photo: Int)?
    private var opening: (file: URL, pixels: InBackground<Result<[UInt8], FormatError>>)?
    private var picture: Texture2D?
    // The photo in the picture, or nil for an empty one.
    private var pictured: URL?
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
        let folder = folder
        looking = (InBackground { CityPhotos.albums(in: folder) }, Start(photo: photo, cityID: cityID))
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
            default: break
            }
        }
    }

    /// Takes the arrow keys, and picks up what the threads have done. Call before `BeginDrawing`.
    func refresh(in windows: WindowManager) {
        guard windows.isOpen(frame) else { return }
        if let looking, let found = looking.found.value {
            self.looking = nil
            list(found, from: looking.start)
        }
        if windows.frontWindow === frame {
            if IsKeyPressed(.left) { turn(by: -1) }
            if IsKeyPressed(.right) { turn(by: 1) }
        }
        openPicture()
    }

    private func list(_ found: [PhotoAlbum], from start: Start) {
        albums = found
        view.list(named: "albums")?.items = found.map { $0.name ?? gameText.string(PhotoText.others) }
        view.setHidden(!found.isEmpty, named: "none")
        guard !found.isEmpty else { return }
        if let path = start.photo?.standardizedFileURL.path {
            for (album, photos) in found.map(\.photos).enumerated() {
                guard let photo = photos.firstIndex(where: { $0.file.standardizedFileURL.path == path }) else { continue }
                return show(album: album, photo: photo)
            }
        }
        show(album: found.firstIndex { $0.cityID != nil && $0.cityID == start.cityID } ?? 0)
    }

    private func turn(by step: Int) {
        guard let shown, albums[shown.album].photos.indices.contains(shown.photo + step) else { return }
        show(album: shown.album, photo: shown.photo + step)
    }

    // Shows a photo, or an album's last.
    private func show(album: Int, photo: Int? = nil) {
        guard albums.indices.contains(album) else { return }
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
        view.setImage(nil, named: "photo")
        if let picture { UnloadTexture(picture) }
        picture = nil
    }
}
