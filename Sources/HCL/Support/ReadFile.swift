// Reads a file with the C library, so that the module needs no Foundation.

#if canImport(Darwin)
  import Darwin
#elseif canImport(Glibc)
  import Glibc
#elseif canImport(Musl)
  import Musl
#elseif canImport(Android)
  import Android
#elseif canImport(WASILibc)
  import WASILibc
#endif

/// A failure to read a file.
struct FileReadError: Error {
  /// The operation that failed: `open` or `read`.
  var op: String
  /// The path of the file.
  var path: String
  /// The error number of the system call.
  var errno: Int32

  /// Whether the file does not exist.
  var isNotExist: Bool { errno == ENOENT }

  /// The text of the error, `op path: message`, with the message of
  /// the C library.
  var description: String {
    var message = String(cString: strerror(errno))
    if let first = message.first {
      message = first.lowercased() + message.dropFirst()
    }
    return "\(op) \(path): \(message)"
  }
}

/// Reads the whole file. On a failure, the error has the operation that
/// failed.
func readFileBytes(_ path: String) -> Result<[UInt8], FileReadError> {
  var descriptor: Int32
  repeat {
    descriptor = open(path, O_RDONLY | O_CLOEXEC)
  } while descriptor < 0 && errno == EINTR
  guard descriptor >= 0 else {
    return .failure(FileReadError(op: "open", path: path, errno: errno))
  }
  defer { close(descriptor) }

  var bytes: [UInt8] = []
  var buffer = [UInt8](repeating: 0, count: 64 * 1024)
  while true {
    let count = buffer.withUnsafeMutableBytes { read(descriptor, $0.baseAddress, $0.count) }
    if count < 0 {
      if errno == EINTR { continue }
      return .failure(FileReadError(op: "read", path: path, errno: errno))
    }
    if count == 0 { return .success(bytes) }
    bytes.append(contentsOf: buffer[..<count])
  }
}

/// Reads the whole configuration file, or throws an error diagnostic with
/// no subject that says why it cannot. Each API that reads a file reads it
/// here, so a missing or unreadable file has the same diagnostic whichever
/// API reads it.
func readConfigurationFile(_ filename: String) throws(HCLDiagnostics) -> [UInt8] {
  switch readFileBytes(filename) {
  case .success(let source):
    return source
  case .failure(let error) where error.isNotExist:
    throw [
      .error(
        "Configuration file not found",
        detail: "The configuration file \(filename) does not exist.")
    ]
  case .failure(let error):
    throw [
      .error(
        "Failed to read configuration",
        detail: "Can't read \(filename): \(error.description).")
    ]
  }
}
