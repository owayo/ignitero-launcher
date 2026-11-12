import AppKit
import Foundation
import Testing

@testable import IgniteroCore

@Suite("OCR geometry")
struct OCRGeometryTests {
  @Test func actualSnapshotScaleAndClipping() {
    let size = CGSize(width: 1000, height: 800)
    #expect(
      OCRSelectionGeometry.pixelRect(
        selection: CGRect(x: 10.25, y: 20.25, width: 100.5, height: 50.5),
        screenSize: size, imageSize: CGSize(width: 2000, height: 1600)
      ) == CGRect(x: 20, y: 40, width: 202, height: 102))
    #expect(
      OCRSelectionGeometry.pixelRect(
        selection: CGRect(x: -10, y: -10, width: 30, height: 30),
        screenSize: size, imageSize: size
      ) == CGRect(x: 0, y: 0, width: 20, height: 20))
    #expect(
      OCRSelectionGeometry.pixelRect(
        selection: CGRect(x: 4, y: 8, width: 8, height: 16),
        screenSize: size, imageSize: CGSize(width: 1500, height: 1200)
      ) == CGRect(x: 6, y: 12, width: 12, height: 24))
  }

  @Test func invalidOrTinySelectionsDoNotProduceImages() {
    for rect in [
      CGRect(x: 0, y: 0, width: 3, height: 20),
      CGRect(x: 200, y: 0, width: 20, height: 20),
      CGRect(x: CGFloat.nan, y: 0, width: 20, height: 20),
    ] {
      #expect(
        OCRSelectionGeometry.pixelRect(
          selection: rect, screenSize: CGSize(width: 100, height: 100),
          imageSize: CGSize(width: 200, height: 200)) == nil)
    }
  }

  @Test func reverseDragsKeepTheSamePixelBounds() {
    let screen = CGSize(width: 100, height: 80)
    let image = CGSize(width: 150, height: 100)
    let expected = CGRect(x: 15, y: 25, width: 30, height: 25)
    // 左上以外からドラッグしても、同じ領域を同じ画素範囲へ変換する。
    for selection in [
      CGRect(x: 10, y: 20, width: 20, height: 20),
      CGRect(x: 30, y: 20, width: -20, height: 20),
      CGRect(x: 10, y: 40, width: 20, height: -20),
      CGRect(x: 30, y: 40, width: -20, height: -20),
    ] {
      #expect(
        OCRSelectionGeometry.pixelRect(
          selection: selection, screenSize: screen, imageSize: image) == expected)
    }
  }

  @Test func minimumSelectionSizeIsCheckedAfterClipping() {
    let size = CGSize(width: 100, height: 100)
    #expect(
      OCRSelectionGeometry.pixelRect(
        selection: CGRect(x: 96, y: 96, width: 10, height: 10),
        screenSize: size, imageSize: size) == CGRect(x: 96, y: 96, width: 4, height: 4))
    // 画面外を切り落とした結果が 4pt 未満なら、元の選択が大きくても認識へ渡さない。
    for selection in [
      CGRect(x: 96.25, y: 90, width: 10, height: 10),
      CGRect(x: 90, y: 96.25, width: 10, height: 10),
    ] {
      #expect(
        OCRSelectionGeometry.pixelRect(
          selection: selection, screenSize: size, imageSize: size) == nil)
    }
  }

  @Test func resultRetainsUnicodeAndLineBreaks() throws {
    let json =
      #"{"pages":[{"lines":[{"text":"日本語","confidence":0.9},{"text":"Error: test","confidence":0.8}]}]}"#
    let result = try JSONDecoder().decode(OCRDocument.self, from: Data(json.utf8))
    #expect(result.text == "日本語\nError: test")
  }
}

@Suite("Native OCR integration", .serialized)
@MainActor
struct OCRNativeTests {
  @Test func launcherFindsOCRByEnglishAndJapaneseKeywords() {
    let viewModel = LauncherViewModel()
    for query in ["ocr", "ＯＣＲ", "文字認識"] {
      viewModel.searchQuery = query
      viewModel.updateSearch()
      #expect(viewModel.searchResults.first?.kind == .ocr)
      #expect(viewModel.searchResults.first?.path == "")
    }
  }
  @Test func missingModelReturnsAnErrorAcrossTheABI() async {
    let service = OCRService(modelDirectory: URL(fileURLWithPath: "/nonexistent-ocr-models"))
    let image = makeImage()
    await #expect(throws: (any Error).self) { try await service.recognize(image) }
  }

  @Test func cancellationBeforeRecognitionNeverLoadsModels() async {
    let service = OCRService(modelDirectory: URL(fileURLWithPath: "/nonexistent-ocr-models"))
    let task = Task {
      withUnsafeCurrentTask { $0?.cancel() }
      return try await service.recognize(makeImage())
    }
    await #expect(throws: CancellationError.self) { try await task.value }
  }

  @Test func hostingViewIsContainedAndWindowSizeStaysBounded() async throws {
    _ = NSApplication.shared
    let model = OCRResultModel()
    model.phase = .ready
    model.vision.phase = .ready
    model.vision.text = String(repeating: "Visionの認識結果\n", count: 200)
    model.ocrus.phase = .ready
    model.ocrus.text = String(repeating: "日本語の認識結果\n", count: 200)
    let panel = OCRResultPanel(model: model, onSelectAgain: {})
    let originalFrame = panel.frame
    defer { panel.close() }
    #expect(panel.contentView?.subviews.count == 1)
    #expect(type(of: panel.contentView!) == NSView.self)
    #expect(
      String(describing: type(of: panel.contentView!.subviews[0])).hasPrefix("SafeHostingView"))
    panel.orderFront(nil)
    for index in 0..<4 {
      model.ocrus.text += String(repeating: "line \(index)\n", count: 40)
      try await Task.sleep(for: .milliseconds(30))
      #expect(panel.frame == originalFrame)
    }
    panel.contentView?.layoutSubtreeIfNeeded()
    #expect(panel.frame == originalFrame)
    if let path = ProcessInfo.processInfo.environment["IGNITERO_OCR_PREVIEW"],
      let view = panel.contentView,
      let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
    {
      view.cacheDisplay(in: view.bounds, to: bitmap)
      try bitmap.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: path))
    }
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["IGNITERO_OCR_INTEGRATION"] == "1"))
  func nativeModelRecognizesRenderedJapaneseAndCanBeReused() async throws {
    let image = makeImage(text: "日本語の文字をコピーします")
    let service = OCRService()
    let first = try await service.recognize(image)
    let second = try await service.recognize(image)
    #expect(first.text == "日本語の文字をコピーします")
    #expect(second.text == first.text)
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["IGNITERO_OCR_INTEGRATION"] == "1"))
  func nativeModelRecognizesManySmallTerminalRows() async throws {
    let service = OCRService()
    let text = "日本語の文字をコピーします"
    for dark in [false, true] {
      let width = 1200
      let height = 1560
      let bitmap = try #require(
        NSBitmapImageRep(
          bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
          bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
          colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32))
      let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
      NSGraphicsContext.saveGraphicsState()
      NSGraphicsContext.current = context
      NSColor(calibratedWhite: dark ? 0.063 : 1, alpha: 1).setFill()
      NSRect(x: 0, y: 0, width: width, height: height).fill()
      for row in 0..<48 {
        (text as NSString).draw(
          at: NSPoint(x: 12, y: height - 36 - row * 32),
          withAttributes: [
            .font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular),
            .foregroundColor: dark ? NSColor(calibratedWhite: 0.9, alpha: 1) : NSColor.black,
          ])
      }
      NSGraphicsContext.restoreGraphicsState()
      let image = try #require(bitmap.cgImage)
      let result = try await service.recognize(image)
      #expect(result.text.components(separatedBy: "\n") == Array(repeating: text, count: 48))
    }
  }

  @Test(.enabled(if: ProcessInfo.processInfo.environment["IGNITERO_OCR_INTEGRATION"] == "1"))
  func nativeModelPreservesTerminalFieldSeparator() async throws {
    let text = "2026-10-31 10:00:00"
    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.monospacedSystemFont(ofSize: 24, weight: .regular),
      .foregroundColor: NSColor.black,
    ]
    let width = Int(ceil((text as NSString).size(withAttributes: attributes).width)) + 32
    let height = 64
    let bitmap = try #require(
      NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
        bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
        colorSpaceName: .deviceRGB, bytesPerRow: width * 4, bitsPerPixel: 32))
    let context = try #require(NSGraphicsContext(bitmapImageRep: bitmap))
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: width, height: height).fill()
    (text as NSString).draw(at: NSPoint(x: 16, y: 20), withAttributes: attributes)
    NSGraphicsContext.restoreGraphicsState()
    let image = try #require(bitmap.cgImage)
    let result = try await OCRService().recognize(image)
    #expect(result.text == text)
  }

  @Test func macOSVisionRecognizesJapaneseAndEnglish() async throws {
    let image = NSImage(size: NSSize(width: 700, height: 150))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 700, height: 150).fill()
    let attributes: [NSAttributedString.Key: Any] = [
      .font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black,
    ]
    ("日本語の文字をコピーします" as NSString).draw(at: NSPoint(x: 16, y: 90), withAttributes: attributes)
    ("Error: connection refused" as NSString).draw(
      at: NSPoint(x: 16, y: 28), withAttributes: attributes)
    image.unlockFocus()
    let cgImage = try #require(image.cgImage(forProposedRect: nil, context: nil, hints: nil))
    let result = try await VisionOCRService().recognize(cgImage)
    #expect(result.text.contains("日本語の文字をコピーします"))
    #expect(result.text.contains("Error: connection refused"))
  }

  private func makeImage(text: String? = nil) -> CGImage {
    let image = NSImage(size: NSSize(width: 640, height: 80))
    image.lockFocus()
    NSColor.white.setFill()
    NSRect(x: 0, y: 0, width: 640, height: 80).fill()
    if let text {
      (text as NSString).draw(
        at: NSPoint(x: 16, y: 22),
        withAttributes: [
          .font: NSFont.systemFont(ofSize: 32), .foregroundColor: NSColor.black,
        ])
    }
    image.unlockFocus()
    return image.cgImage(forProposedRect: nil, context: nil, hints: nil)!
  }
}
