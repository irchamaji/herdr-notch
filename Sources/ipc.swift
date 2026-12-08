// How a later launch hands its message to the resident one: a Unix socket in the user's temp folder.
// The resident one listens before it starts the app, so early messages wait instead of being lost.
import Foundation

enum IPC {
    static let path = NSTemporaryDirectory() + "herdr-notch.sock"

    private static func withAddress<T>(_ body: (UnsafePointer<sockaddr>, socklen_t) -> T) -> T {
        var address = sockaddr_un()
        address.sun_family = sa_family_t(AF_UNIX)
        withUnsafeMutableBytes(of: &address.sun_path) { buffer in
            buffer.copyBytes(from: path.utf8.prefix(buffer.count - 1))
        }
        return withUnsafePointer(to: &address) {
            $0.withMemoryRebound(to: sockaddr.self, capacity: 1) { body($0, socklen_t(MemoryLayout<sockaddr_un>.size)) }
        }
    }

    // Only the holder of the lock may call this: it replaces whatever socket was left behind.
    static func listen() -> Int32? {
        unlink(path)
        let server = socket(AF_UNIX, SOCK_STREAM, 0)
        guard server >= 0 else { return nil }
        guard withAddress({ bind(server, $0, $1) }) == 0, Darwin.listen(server, 64) == 0 else {
            close(server)
            return nil
        }
        return server
    }

    static func send(_ message: Message) -> Bool {
        guard let data = try? JSONEncoder().encode(message) else { return false }
        let client = socket(AF_UNIX, SOCK_STREAM, 0)
        guard client >= 0 else { return false }
        defer { close(client) }
        var on: Int32 = 1
        setsockopt(client, SOL_SOCKET, SO_NOSIGPIPE, &on, socklen_t(MemoryLayout<Int32>.size))
        guard withAddress({ connect(client, $0, $1) }) == 0 else { return false }
        return data.withUnsafeBytes { write(client, $0.baseAddress, $0.count) } == data.count
    }

    static func receive(_ server: Int32) -> Message? {
        let connection = accept(server, nil, nil)
        guard connection >= 0 else { return nil }
        defer { close(connection) }
        // A sender that stalls must not stall the panel.
        var timeout = timeval(tv_sec: 0, tv_usec: 500_000)
        setsockopt(connection, SOL_SOCKET, SO_RCVTIMEO, &timeout, socklen_t(MemoryLayout<timeval>.size))
        var data = Data()
        var buffer = [UInt8](repeating: 0, count: 4096)
        while data.count < 65_536 {
            let count = read(connection, &buffer, buffer.count)
            if count <= 0 { break }
            data.append(contentsOf: buffer[0..<count])
        }
        return try? JSONDecoder().decode(Message.self, from: data)
    }
}
