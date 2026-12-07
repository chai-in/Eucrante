import AppKit
import EucranteCore
import SwiftUI
import XCTest

@testable import EucranteApp

@MainActor
final class EditorAccessibilityTests: XCTestCase {
  func testAdjustingHandlesAndZoomThroughAccessibility() async throws {
    let model = try PreviewFixture.makeModel()
    defer {
      model.trimPreview.reset()
      try? FileManager.default.removeItem(
        at: model.destinationDirectory.deletingLastPathComponent())
    }
    let deadline = ContinuousClock.now + .seconds(5)
    while model.mediaPreview == nil && ContinuousClock.now < deadline {
      try await Task.sleep(for: .milliseconds(20))
    }
    XCTAssertNotNil(model.mediaPreview)
    let item = try JSONDecoder().decode(
      PageMediaSelection.Item.self,
      from: Data(#"{"url":"https://example.com/edit","title":"Clip"}"#.utf8))
    model.selectPageItem(
      .init(
        item: item,
        preview: MediaPreview(
          metadata: MediaMetadata(title: "Clip"), duration: 120, formats: [])))

    let editor = AccessibilityWindow(TimeRangeEditor(model: model))
    XCTAssertTrue(try editor.control("Trim start handle").accessibilityPerformIncrement?() == true)
    XCTAssertEqual(model.startTime, "0:01.000")
    XCTAssertTrue(try editor.control("Trim end handle").accessibilityPerformDecrement?() == true)
    XCTAssertEqual(model.endTime, "1:59.000")
    XCTAssertTrue(try editor.control("Zoom in").accessibilityPerformPress?() == true)
    let pan = try editor.control("Timeline visible position")
    pan.setAccessibilityValue?(30 as NSNumber)
    XCTAssertThrowsError(try editor.control("Trim start handle"))
    try editor.captureAppearances(named: "trim-panned")
    XCTAssertTrue(try editor.control("Full view").accessibilityPerformPress?() == true)
    XCTAssertThrowsError(try editor.control("Timeline visible position"))
    XCTAssertTrue(try editor.control("Reset to full length").accessibilityPerformPress?() == true)
    XCTAssertEqual(model.startTime, "")
    XCTAssertEqual(model.endTime, "")
  }
}

// SwiftUI's generated accessibility nodes expose AppKit selectors without
// conforming to NSAccessibilityProtocol. Query the same public actions as a client.
@MainActor
final class AccessibilityWindow {
  private let window: NSWindow
  init(_ view: some View) {
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 840, height: 650),
      styleMask: [.titled], backing: .buffered, defer: false)
    window.contentView = NSHostingView(
      rootView:
        view
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.accessibilityEnabled, true))
  }

  func captureAppearances(named name: String) throws {
    guard ProcessInfo.processInfo.environment["EUCRANTE_UI_SNAPSHOT_DIRECTORY"] != nil else {
      return
    }
    let host = try XCTUnwrap(window.contentView)
    let original = window.appearance
    defer { window.appearance = original }
    for (appearance, suffix) in [(NSAppearance.Name.aqua, "light"), (.darkAqua, "dark")] {
      window.appearance = NSAppearance(named: appearance)
      host.layoutSubtreeIfNeeded()
      host.displayIfNeeded()
      try checkSnapshot(of: host, name: "\(name)-\(suffix)")
    }
  }

  func control(_ name: String) throws -> AnyObject {
    guard
      let element = find(where: { element in
        element.accessibilityTitle?() == name || element.accessibilityLabel?() == name
      })
    else { throw AccessibilityError.missingControl(name) }
    return element
  }

  func find(where matches: (AnyObject) -> Bool) -> AnyObject? {
    guard let host = window.contentView else { return nil }
    host.layoutSubtreeIfNeeded()
    var elements: [AnyObject] = [host]
    while let element = elements.popLast() {
      if matches(element) { return element }
      if let list = element as? NSOutlineView {
        for row in 0..<list.numberOfRows {
          if let cell = list.view(atColumn: 0, row: row, makeIfNecessary: true) {
            elements.append(cell)
          }
        }
      }
      if let children = element.accessibilityChildren?() {
        elements += children.map { $0 as AnyObject }
      }
    }
    return nil
  }

  private enum AccessibilityError: Error { case missingControl(String) }
}
