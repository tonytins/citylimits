import CityLimitsCore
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
    // two don't: they read the pixels they're given and nothing else, and free what that made. A
    // function is the same whether or not it's kept to an actor, so only the compiler's check is lost.
    private typealias Export = @Sendable (Image, UnsafePointer<CChar>?, UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>?
    private typealias Free = @Sendable (UnsafeMutableRawPointer?) -> Void
    private static let exportImage: Export = unsafeBitCast(
        ExportImageToMemory as @MainActor (Image, UnsafePointer<CChar>?, UnsafeMutablePointer<Int32>?) -> UnsafeMutablePointer<UInt8>?, to: Export.self)
    private static let free: Free = unsafeBitCast(MemFree as @MainActor (UnsafeMutableRawPointer?) -> Void, to: Free.self)
}
