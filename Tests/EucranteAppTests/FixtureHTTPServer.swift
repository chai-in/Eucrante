import Foundation

/// Serves generated test media only, on an ephemeral IPv4 loopback port.
final class FixtureHTTPServer {
  let baseURL: URL
  private let process: Process

  init(directory: URL) throws {
    let server = Process()
    server.executableURL = URL(fileURLWithPath: "/usr/bin/python3")
    server.currentDirectoryURL = directory
    server.arguments = [
      "-c",
      """
      from http.server import SimpleHTTPRequestHandler, ThreadingHTTPServer
      from pathlib import Path
      class Handler(SimpleHTTPRequestHandler):
          def send_head(self):
              expected = 'fixture=renewed' if Path('renewed').exists() else 'fixture=allowed'
              if self.path.startswith('/private/') and self.headers.get('Cookie') != expected:
                  self.send_error(401)
                  return
              return super().send_head()
          def log_message(self, *args):
              pass
      with ThreadingHTTPServer(('127.0.0.1', 0), Handler) as server:
          print(server.server_port, flush=True)
          server.serve_forever()
      """,
    ]
    let output = Pipe()
    server.standardOutput = output
    try server.run()
    try output.fileHandleForWriting.close()
    let line = String(decoding: output.fileHandleForReading.availableData, as: UTF8.self)
    guard let port = UInt16(line.trimmingCharacters(in: .whitespacesAndNewlines)),
      let url = URL(string: "http://127.0.0.1:\(port)/")
    else {
      if server.isRunning { server.terminate() }
      throw CocoaError(.fileReadUnknown)
    }
    baseURL = url
    process = server
  }

  func stop() {
    if process.isRunning { process.terminate() }
    process.waitUntilExit()
  }
}
