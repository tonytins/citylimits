import CityLimitsCore
import Foundation
import NIOCore
import NIOPosix

/// What happens on a connection, in order, told on one of the network's own threads. `Inbox`
/// brings it to the thread that acts on it.
public enum LineEvent: Sendable {
    /// Someone connected, or a connection asked for is there. Nothing is read from it until
    /// `readMore`.
    case opened(LinePipe)
    case line(Int, String)
    /// Every line that had come in has been told. `readMore` asks for what comes next, so a side
    /// that sends faster than it's answered waits, and fills no memory.
    case readAll(Int)
    case closed(Int)
    /// A connection asked for couldn't be made.
    case failed(String)
}

/// A connection that carries lines. It says nothing of what they mean or whether they're sealed.
public final class LinePipe: Sendable {
    /// What may wait to be sent before the other side counts as not keeping up.
    static let maxWaitingBytes = 32 * 1024 * 1024
    private static let closingSeconds: Int64 = 5

    public let id: Int
    /// The other side's address, for the host to see.
    public let address: String
    private let channel: any Channel
    private let handler: NIOLoopBound<LineHandler>

    fileprivate init(id: Int, channel: any Channel, handler: NIOLoopBound<LineHandler>) {
        (self.id, self.channel, self.handler) = (id, channel, handler)
        address = channel.remoteAddress?.ipAddress ?? "unknown"
    }

    /// Sends a line, or closes a connection whose other side has stopped taking them.
    public func send(_ line: String) {
        guard channel.isWritable else {
            channel.close(promise: nil)
            return
        }
        channel.writeAndFlush(channel.allocator.buffer(string: line + "\n"), promise: nil)
    }

    public func readMore() { channel.read() }

    /// Closes once what was sent has arrived, or after a few seconds if it won't. Nothing the
    /// other side still says is heard, but it's read: a connection closed with something unread
    /// in it takes what was sent last down with it.
    public func close() {
        let (channel, handler) = (channel, handler)
        channel.eventLoop.execute {
            handler.value.isClosing = true
            channel.writeAndFlush(channel.allocator.buffer(capacity: 0)).whenComplete { _ in
                // The other side closes when it reads the end, and this side with it.
                channel.close(mode: .output, promise: nil)
                channel.setOption(.autoRead, value: true).whenFailure { _ in channel.close(promise: nil) }
            }
        }
        channel.eventLoop.scheduleTask(in: .seconds(Self.closingSeconds)) { channel.close(promise: nil) }
    }
}

/// Takes connections on a port, over IPv6 and IPv4 alike.
public final class LineListener: Sendable {
    private let channel: any Channel
    /// The port it listens on, which is one the system chose if 0 was asked for.
    public let port: Int

    /// Listens for the whole network.
    public init(port: Int, onEvent: @escaping @Sendable (LineEvent) -> Void) throws(FormatError) {
        let ids = ManagedCounter()
        let bootstrap = ServerBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .serverChannelOption(.socketOption(.so_reuseaddr), value: 1)
            .childChannelOption(.autoRead, value: false)
            .childChannelOption(.tcpOption(.tcp_nodelay), value: 1)
            .childChannelOption(.writeBufferWaterMark, value: .init(low: LinePipe.maxWaitingBytes / 2, high: LinePipe.maxWaitingBytes))
            .childChannelInitializer { channel in channel.addLineHandlers(id: ids.next(), onEvent) }
        do {
            do {
                channel = try bootstrap.bind(host: "::", port: port).wait()
            } catch where (error as? IOError)?.errnoCode != EADDRINUSE {
                // A system without IPv6.
                channel = try bootstrap.bind(host: "0.0.0.0", port: port).wait()
            }
        } catch {
            throw FormatError((error as? IOError)?.errnoCode == EADDRINUSE ? "Port \(port) is already in use." : "Port \(port) can't be listened on: \(error)")
        }
        self.port = channel.localAddress?.port ?? port
    }

    /// Stops taking connections, and has let go of the port once it returns. Those it has stay
    /// until they're closed.
    public func stop() { try? channel.close().wait() }
}

/// Makes a connection, and tells how it went as its first event.
public enum LineDialer {
    /// Makes a connection whose events the closure is told.
    public typealias Dial = (_ onEvent: @escaping @Sendable (LineEvent) -> Void) -> Void

    private static let seconds: Int64 = 10

    /// `id` is what the events call the connection.
    public static func connect(to address: String, port: Int, id: Int = 0, onEvent: @escaping @Sendable (LineEvent) -> Void) {
        ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .connectTimeout(.seconds(seconds))
            .channelOption(.autoRead, value: false)
            .channelOption(.tcpOption(.tcp_nodelay), value: 1)
            .channelOption(.writeBufferWaterMark, value: .init(low: LinePipe.maxWaitingBytes / 2, high: LinePipe.maxWaitingBytes))
            .channelInitializer { channel in channel.addLineHandlers(id: id, onEvent) }
            .connect(host: address, port: port)
            .whenFailure { _ in onEvent(.failed("\(address) couldn't be reached on port \(port).")) }
    }
}

/// Makes a connection between two parts of this program. It opens no port, and nothing outside can
/// reach it.
public enum LinePair {
    /// `id` is what the host's events call the connection. Each side hears that it's opened, or the
    /// player's hears that it couldn't be.
    public static func connect(id: Int, host: @escaping @Sendable (LineEvent) -> Void, player: @escaping @Sendable (LineEvent) -> Void) {
        #if canImport(Glibc)
            let stream = Int32(SOCK_STREAM.rawValue)
        #else
            let stream = SOCK_STREAM
        #endif
        var ends: [Int32] = [-1, -1]
        guard socketpair(AF_UNIX, stream, 0, &ends) == 0 else {
            return player(.failed("No connection could be made inside CityLimits: \(String(cString: strerror(errno)))"))
        }
        adopt(ends[0], id: id, host)
        adopt(ends[1], id: 0, player)
    }

    // Takes over one end, which is closed if it can't be.
    private static func adopt(_ end: Int32, id: Int, _ onEvent: @escaping @Sendable (LineEvent) -> Void) {
        ClientBootstrap(group: MultiThreadedEventLoopGroup.singleton)
            .channelOption(.autoRead, value: false)
            .channelOption(.writeBufferWaterMark, value: .init(low: LinePipe.maxWaitingBytes / 2, high: LinePipe.maxWaitingBytes))
            .channelInitializer { channel in channel.addLineHandlers(id: id, onEvent) }
            .withConnectedSocket(end)
            .whenFailure { error in onEvent(.failed("No connection could be made inside CityLimits: \(error)")) }
    }
}

extension Channel {
    fileprivate func addLineHandlers(id: Int, _ onEvent: @escaping @Sendable (LineEvent) -> Void) -> EventLoopFuture<Void> {
        eventLoop.makeCompletedFuture {
            try pipeline.syncOperations.addHandlers([ByteToMessageHandler(LineDecoder()), LineHandler(id: id, onEvent)])
        }
    }
}

/// Cuts what comes in into lines, and gives up on one that's too long or isn't text, since
/// there's no telling where the next would start.
private struct LineDecoder: ByteToMessageDecoder {
    typealias InboundOut = String
    struct BadLine: Error {}

    mutating func decode(context: ChannelHandlerContext, buffer: inout ByteBuffer) throws -> DecodingState {
        guard let length = buffer.readableBytesView.prefix(SealedLines.maxSealedBytes + 2).firstIndex(of: UInt8(ascii: "\n")).map({ $0 - buffer.readerIndex }) else {
            guard buffer.readableBytes <= SealedLines.maxSealedBytes + 1 else { throw BadLine() }
            return .needMoreData
        }
        var bytes = buffer.readSlice(length: length)!.readableBytesView[...]
        buffer.moveReaderIndex(forwardBy: 1)
        if bytes.last == UInt8(ascii: "\r") { bytes.removeLast() }
        guard let line = String(validating: bytes, as: UTF8.self) else { throw BadLine() }
        context.fireChannelRead(wrapInboundOut(line))
        return .continue
    }

    // A line without its end isn't one.
    mutating func decodeLast(context: ChannelHandlerContext, buffer: inout ByteBuffer, seenEOF: Bool) throws -> DecodingState {
        while case .continue = try decode(context: context, buffer: &buffer) {}
        buffer.clear()
        return .needMoreData
    }
}

private final class LineHandler: ChannelInboundHandler {
    typealias InboundIn = String

    private let id: Int
    private let onEvent: @Sendable (LineEvent) -> Void
    /// Whether this side has said all it will, and hears no more.
    var isClosing = false

    init(id: Int, _ onEvent: @escaping @Sendable (LineEvent) -> Void) {
        (self.id, self.onEvent) = (id, onEvent)
    }

    func channelActive(context: ChannelHandlerContext) {
        onEvent(.opened(LinePipe(id: id, channel: context.channel, handler: NIOLoopBound(self, eventLoop: context.eventLoop))))
    }
    func channelRead(context: ChannelHandlerContext, data: NIOAny) { if !isClosing { onEvent(.line(id, unwrapInboundIn(data))) } }
    func channelReadComplete(context: ChannelHandlerContext) { if !isClosing { onEvent(.readAll(id)) } }
    func channelInactive(context: ChannelHandlerContext) { onEvent(.closed(id)) }
    func errorCaught(context: ChannelHandlerContext, error: any Error) { context.close(promise: nil) }
}
