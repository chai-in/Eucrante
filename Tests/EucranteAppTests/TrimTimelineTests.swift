@preconcurrency import AVFoundation
import AppKit
import EucranteCore
import WebKit
import XCTest

@testable import EucranteApp

@MainActor
final class TrimTimelineTests: XCTestCase {
  func testZoomKeepsViewportBoundedAndMappingReversible() {
    var timeline = TrimTimelineGeometry(duration: 7200)
    timeline.setZoom(100, around: 7190)
    XCTAssertEqual(timeline.upper, 7200)
    XCTAssertGreaterThanOrEqual(timeline.origin, 0)
    XCTAssertEqual(timeline.time(at: timeline.fraction(at: 7160)), 7160, accuracy: 0.001)
    timeline.setZoom(9999, around: 0)
    XCTAssertEqual(timeline.zoom, 200)
    XCTAssertEqual(timeline.origin, 0)
    timeline.setZoom(1, around: 1000)
    XCTAssertEqual(timeline.span, 7200)
    XCTAssertEqual(timeline.origin, 0)
  }

  func testTimestampRoundTripAndInvalidSelection() throws {
    for value in [0.0, 0.125, 59.999, 60, 3661.25, 7200] {
      XCTAssertEqual(
        try XCTUnwrap(MediaTimeRange.parse(TrimTimelineGeometry.timestamp(value))), value,
        accuracy: 0.001)
    }
    XCTAssertNil(TrimTimelineGeometry.bounds(start: "30", end: "10", duration: 60))
    XCTAssertNil(TrimTimelineGeometry.bounds(start: "0", end: "61", duration: 60))
    XCTAssertNil(TrimTimelineGeometry.bounds(start: "NaN", end: "", duration: 60))
    XCTAssertEqual(TrimTimelineGeometry.bounds(start: "", end: "", duration: 60)?.1, 60)
  }

  func testSelectionPlaybackSeeksAndStopsAtEndAndResetReleasesPlayer() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: root) }
    let url = root.appendingPathComponent("tone.wav")
    let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 44100, channels: 1))
    let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 88200))
    buffer.frameLength = buffer.frameCapacity
    for frame in 0..<Int(buffer.frameLength) {
      buffer.floatChannelData![0][frame] = Float(sin(Double(frame) * 2 * .pi * 440 / 44100) * 0.1)
    }
    do {
      let writer = try AVAudioFile(forWriting: url, settings: format.settings)
      try writer.write(from: buffer)
    }
    let model = TrimPreviewModel(
      session: SiteSessionStore(), workspace: DownloadWorkspace(root: root))
    defer { model.reset() }
    model.installPlayer(AVPlayerItem(url: url), hasVideo: false)
    model.player?.isMuted = true
    try await wait { model.playbackReady }
    model.playSelection(start: 0.5, end: 0.8)
    try await wait { model.playing }
    try await wait { !model.playing }
    XCTAssertEqual(model.player?.currentTime().seconds ?? 0, 0.8, accuracy: 0.06)
    XCTAssertEqual(model.playhead, 0.8, accuracy: 0.06)
    model.playSelection(start: 0, end: 1.8)
    model.reset()
    try await Task.sleep(for: .milliseconds(100))
    XCTAssertNil(model.player)
    XCTAssertFalse(model.playing)
    XCTAssertFalse(model.playbackReady)
  }

  func testStoryboardFramesRemainUsableWhenPlaybackRequiresSignIn() async throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let web = root.appendingPathComponent("web")
    try SecureCredentialFile.prepareDirectory(web)
    let bitmap = try XCTUnwrap(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: 8, pixelsHigh: 4, bitsPerSample: 8, samplesPerPixel: 3,
        hasAlpha: false, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
        bitsPerPixel: 0))
    for x in 0..<8 {
      var pixel = x < 4 ? [255, 0, 0] : [0, 0, 255]
      for y in 0..<4 { bitmap.setPixel(&pixel, atX: x, y: y) }
    }
    let sheet = web.appendingPathComponent("sheet.png")
    try XCTUnwrap(bitmap.representation(using: .png, properties: [:])).write(to: sheet)
    let server = try FixtureHTTPServer(directory: web)
    defer { server.stop() }
    let media = server.baseURL.appendingPathComponent("private/stream.mp4")
    let sprite = server.baseURL.appendingPathComponent("sheet.png")
    let helper = root.appendingPathComponent("timeline")
    let formats = """
      [{"url":"\(media.absoluteString)","ext":"mp4","protocol":"http","vcodec":"avc1","acodec":"mp4a"},
       {"ext":"mhtml","columns":2,"rows":1,"fps":1,"fragments":[{"url":"\(sprite.absoluteString)","duration":2}]}]
      """.replacingOccurrences(of: "\n", with: "")
    try Data("#!/bin/sh\necho '\(formats)'\n".utf8).write(to: helper)
    try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: helper.path)
    let resolver = LocalMediaAcquirer(tools: .init(ytDLP: helper, deno: helper, ffmpeg: helper))
    let model = TrimPreviewModel(
      session: SiteSessionStore(dataStore: .nonPersistent()),
      workspace: DownloadWorkspace(root: root), resolver: resolver)
    defer { model.reset() }
    var refused: URL?
    model.onAccessFailure = { url, failure in
      XCTAssertEqual(failure, .authenticationRequired)
      refused = url
    }
    let source = URL(string: "https://example.test/storyboard")!
    model.load(source: source, audioOnly: false)
    try await wait { !model.loading }
    XCTAssertEqual(refused, source)
    XCTAssertTrue(model.websiteAttention)
    XCTAssertNil(model.player)
    model.showFrames(at: [0, 1])
    try await wait { model.frames.count == 2 && model.frames.allSatisfy { $0 != nil } }
    guard model.frames.count == 2 else { return XCTFail("The storyboard strip did not load") }
    let frames = model.frames
    func color(_ image: NSImage?) throws -> NSColor {
      let data = try XCTUnwrap(image?.tiffRepresentation)
      let representation = try XCTUnwrap(NSBitmapImageRep(data: data))
      return try XCTUnwrap(representation.colorAt(x: 1, y: 1)?.usingColorSpace(.deviceRGB))
    }
    XCTAssertGreaterThan(try color(frames[0]).redComponent, 0.9)
    XCTAssertGreaterThan(try color(frames[1]).blueComponent, 0.9)
    // A focused time in the last cell can still use the downloaded sheet.
    try FileManager.default.removeItem(at: sheet)
    model.focus(at: 1.5)
    try await wait { !model.focusLoading }
    XCTAssertGreaterThan(try color(model.focusedFrame).blueComponent, 0.9)
    model.focus(at: nil)
    XCTAssertNil(model.focusedFrame)
  }

  private func wait(_ condition: () -> Bool) async throws {
    let deadline = ContinuousClock.now + .seconds(6)
    while !condition() && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertTrue(condition())
  }
}
