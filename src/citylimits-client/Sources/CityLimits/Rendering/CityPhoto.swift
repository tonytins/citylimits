import CityLimitsCore
import CityLimitsFiles
import Raylib

/// A picture of the city as the player is looking at it, with no windows, tools, or bar. Drawing it
/// needs the main thread; making a PNG of it takes long enough to hold up a frame, so that's
/// done on any other.
struct CityPhoto: Sendable {
    let width: Int
    let height: Int
    // Red, green, blue, and alpha for each pixel, from the bottom row up, as a render texture has them.
    private let pixels: [UInt8]

    init(width: Int, height: Int, pixels: [UInt8]) throws(FormatError) {
        guard width > 0, height > 0, pixels.count == width * height * 4 else { throw FormatError("The photo came out empty.") }
        (self.width, self.height, self.pixels) = (width, height, pixels)
    }

    /// Takes a picture of the view from the top of the screen down to `bottom`. Call outside
    /// `BeginDrawing`, once the view is refreshed.
    @MainActor
    init(of view: CityView, bottom: Float) throws(FormatError) {
        let (width, height) = (GetScreenWidth(), Int(bottom))
        guard width > 0, height > 0 else { throw FormatError("The window is too small for a photo.") }
        let film = LoadRenderTexture(width, height)
        guard IsRenderTextureValid(film) else { throw FormatError("There's no room to draw the photo in.") }
        defer { UnloadRenderTexture(film) }
        BeginTextureMode(film)
        ClearBackground(Palette.background)
        view.drawCity()
        EndTextureMode()

        let image = LoadImageFromTexture(film.texture)
        guard IsImageValid(image), let data = image.data else { throw FormatError("The photo couldn't be read back.") }
        defer { UnloadImage(image) }
        guard image.width == width, image.height == height, image.format == .uncompressedR8g8b8a8 else {
            throw FormatError("The photo couldn't be read back.")
        }
        try self.init(width: width, height: height, pixels: Array(UnsafeRawBufferPointer(start: data, count: width * height * 4)))
    }

    /// The picture as a PNG, the right way up.
    func png() throws(FormatError) -> [UInt8] {
        var solid = solid()
        var size: Int32 = 0
        let file = solid.withUnsafeMutableBytes { bytes in
            Self.exportImage(
                Image(data: bytes.baseAddress, width: width, height: height, mipmaps: 1, format: .uncompressedR8g8b8),
                ".png", &size)
        }
        guard let file else { throw FormatError("The photo couldn't be made a PNG.") }
        defer { Self.free(file) }
        guard size > 0 else { throw FormatError("The photo couldn't be made a PNG.") }
        return Array(UnsafeBufferPointer(start: file, count: Int(size)))
    }

    // The top row first, and with no alpha, which is left over from whatever was drawn see-through.
    func solid() -> [UInt8] {
        [UInt8](unsafeUninitializedCapacity: width * height * 3) { out, count in
            pixels.withUnsafeBufferPointer { pixels in
                for row in 0..<height {
                    var from = (height - 1 - row) * width * 4
                    for _ in 0..<width {
                        out[count] = pixels[from]
                        out[count + 1] = pixels[from + 1]
                        out[count + 2] = pixels[from + 2]
                        (from, count) = (from + 4, count + 3)
                    }
                }
            }
        }
    }

    // raylib-swift keeps every raylib function to the main thread, since most need the window. These
    // don't: they read the pixels they're given and nothing else, and free what that made. A
    // function is the same whether or not it's kept to an actor, so only the compiler's check is lost.
    private typealias Export = @Sendable (Image, UnsafePointer<CChar>?, UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>?
    private typealias Load = @Sendable (UnsafePointer<CChar>, UnsafePointer<UInt8>, Int) -> Image
    private typealias Resize = @Sendable (UnsafeMutablePointer<Image>, Int, Int) -> Void
    private typealias Free = @Sendable (UnsafeMutableRawPointer?) -> Void
    private static let exportImage: Export = unsafeBitCast(
        ExportImageToMemory as @MainActor (Image, UnsafePointer<CChar>?, UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>?, to: Export.self)
    private static let loadImage: Load = unsafeBitCast(
        LoadImageFromMemory as @MainActor (UnsafePointer<CChar>, UnsafePointer<UInt8>, Int) -> Image, to: Load.self)
    private static let resizeImage: Resize = unsafeBitCast(ImageResize as @MainActor (UnsafeMutablePointer<Image>, Int, Int) -> Void, to: Resize.self)
    private static let free: Free = unsafeBitCast(MemFree as @MainActor (UnsafeMutableRawPointer?) -> Void, to: Free.self)

    // MARK: Looking at one

    /// The most pixels a photo is opened with, which is more than an 8K screen has.
    static let mostPixels = 64_000_000

    /// A photo's pixels, ready to show: red, green, blue, and alpha for each, from the top row down,
    /// in the middle of a frame `width` by `height`, made smaller if it has to be. Not for the main
    /// thread, as opening a big one takes a while.
    static func framed(_ png: [UInt8], width: Int, height: Int) throws(FormatError) -> [UInt8] {
        let size = try PhotoFile.size(of: png)
        guard size.width > 0, size.height > 0, size.width <= mostPixels, size.height <= mostPixels, size.width * size.height <= mostPixels else {
            throw FormatError("It's \(size.width) by \(size.height) pixels, which is too big to show.")
        }
        var image = png.withUnsafeBufferPointer { bytes in bytes.baseAddress.map { loadImage(".png", $0, bytes.count) } } ?? Image()
        defer { free(image.data) }
        guard image.data != nil, image.width > 0, image.height > 0 else { throw FormatError("The picture is damaged.") }
        let scale = min(Double(width) / Double(image.width), Double(height) / Double(image.height))
        if scale < 1 {
            resizeImage(&image, max(1, Int(Double(image.width) * scale)), max(1, Int(Double(image.height) * scale)))
        }
        // How a PNG may come: greys or colours, each with or without alpha, which is left out.
        let step: Int
        switch image.format {
        case .uncompressedGrayscale: step = 1
        case .uncompressedGrayAlpha: step = 2
        case .uncompressedR8g8b8: step = 3
        case .uncompressedR8g8b8a8: step = 4
        default: throw FormatError("The picture's colours aren't of a kind the game reads.")
        }
        guard let data = image.data, image.width <= width, image.height <= height else { throw FormatError("The picture couldn't be made to fit.") }
        let from = UnsafeRawBufferPointer(start: data, count: image.width * image.height * step)
        var frame = blank(width: width, height: height)
        let (left, top) = ((width - image.width) / 2, (height - image.height) / 2)
        for y in 0..<image.height {
            for x in 0..<image.width {
                let (source, target) = ((y * image.width + x) * step, ((y + top) * width + x + left) * 4)
                for channel in 0..<3 { frame[target + channel] = from[source + (step < 3 ? 0 : channel)] }
            }
        }
        return frame
    }

    /// A frame with nothing in it.
    static func blank(width: Int, height: Int) -> [UInt8] {
        var frame = [UInt8](repeating: 255, count: width * height * 4)
        let color = Palette.background
        for pixel in stride(from: 0, to: frame.count, by: 4) { (frame[pixel], frame[pixel + 1], frame[pixel + 2]) = (color.r, color.g, color.b) }
        return frame
    }
}
