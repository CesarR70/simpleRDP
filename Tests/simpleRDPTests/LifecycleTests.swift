import Foundation
import CFreeRDP
#if !STANDALONE_TESTS
import XCTest
@testable import simpleRDP
#endif

final class LifecycleTests: XCTestCase {
    @MainActor func testViewModelReleasesWithoutStreamCycle() {
        weak var weakModel: SessionViewModel?
        var model: SessionViewModel? = SessionViewModel()
        weakModel = model
        model = nil
        XCTAssertTrue(weakModel == nil)
    }

    func testCancelledConnectionCleansUpAndCanBeRetried() throws {
        let session = RDPSession()
        for _ in 0..<3 {
            // Immediate cancellation does not require an RDP test server.
            try session.connect(to: "127.0.0.1:1", username: nil, password: nil)
            session.disconnect()
            let deadline = Date().addingTimeInterval(10)
            while session.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
            XCTAssertFalse(session.isRunning, "Connection worker failed to exit after cancellation")
            XCTAssertTrue(session.isQuiescent())
        }
    }

    func testLiveResizeRequiresCapabilitiesAndSendsOnePrimaryMonitor() {
        let display = DisplayChannel()
        let size = RDPResolution(width: 1920, height: 1080)
        var channel = DispClientContext()
        channel.SendMonitorLayout = { _, count, layout in
            guard count == 1, let monitor = layout?.pointee,
                  monitor.Flags == DISPLAY_CONTROL_MONITOR_PRIMARY,
                  monitor.Width == 1920, monitor.Height == 1080,
                  monitor.DesktopScaleFactor == 100, monitor.DeviceScaleFactor == 100 else { return 1 }
            return 0
        }
        withUnsafeMutablePointer(to: &channel) { pointer in
            display.attach(pointer)
            display.request(size)
            XCTAssertNotNil(display.resizeFailure(dimensions: nil))
            _ = pointer.pointee.DisplayControlCaps?(pointer, 1, 8192, 8192)
            display.request(size)
            XCTAssertTrue(display.resizeFailure(dimensions: (1920, 1080)) == nil)
            pointer.pointee.SendMonitorLayout = { _, _, _ in 1 }
            display.request(size)
            XCTAssertNotNil(display.resizeFailure(dimensions: nil))
            display.detach()
        }
        display.request(size)
        XCTAssertNotNil(display.resizeFailure(dimensions: nil))
    }

    func testGrowingDesktopDecodesFullWidthPlanarRow() throws {
        let codecs = try XCTUnwrap(freerdp_client_codecs_new(0))
        defer { freerdp_client_codecs_free(codecs) }
        XCTAssertTrue(freerdp_client_codecs_prepare(codecs, FREERDP_CODEC_PLANAR.rawValue, 1280, 800))
        // One planar RGB scanline: no alpha, three planes and a pad byte.
        var row = [UInt8](repeating: 0, count: 1920 * 3 + 2)
        row[0] = 0x20
        var pixels = [UInt8](repeating: 0, count: 1920 * 4)
        func decodeRow() -> Bool {
            row.withUnsafeBufferPointer { bytes in
                freerdp_bitmap_decompress_planar(codecs.pointee.planar, bytes.baseAddress, UInt32(bytes.count),
                                                 1920, 1, &pixels, simplerdp_pixel_format(),
                                                 1920 * 4, 0, 0, 1920, 1, false)
            }
        }
        XCTAssertFalse(decodeRow())
        XCTAssertTrue(simplerdp_resize_decoder(codecs, 1920, 1080))
        XCTAssertTrue(decodeRow())
    }

    func testDisplayEnforcesServerPixelBudgetBeforeSending() {
        let display = DisplayChannel()
        var channel = DispClientContext()
        let size = RDPResolution(width: 1920, height: 1080)
        channel.SendMonitorLayout = { _, _, _ in
            fatalError("Over-budget layout reached the server")
        }
        withUnsafeMutablePointer(to: &channel) { pointer in
            display.attach(pointer)
            _ = pointer.pointee.DisplayControlCaps?(pointer, 1, 1280, 800)
            XCTAssertTrue(display.request(size) == nil)
            XCTAssertTrue(display.resizeFailure(dimensions: nil)?.contains("1024000") == true)
            XCTAssertNotNil(display.resizeFailure(dimensions: nil))
            pointer.pointee.SendMonitorLayout = { _, _, _ in 0 }
            _ = pointer.pointee.DisplayControlCaps?(pointer, 2, 960, 1080)
            XCTAssertEqual(display.request(size), 2_073_600)
            _ = pointer.pointee.DisplayControlCaps?(pointer, .max, .max, .max)
            XCTAssertEqual(display.request(size), UInt64.max)
            display.detach()
        }
    }

    func testDetachedClipboardDoesNotSend() {
        let channel = ClipboardChannel()
        channel.detach()
        XCTAssertTrue(channel.clipSnapshot() == nil)
        channel.cancelDownloads()
        channel.detach()
        XCTAssertFalse(channel.currentDownloadStatus().isActive)
    }

    func testRefusedConnectionCleansUp() throws {
        let session = RDPSession()
        try session.connect(to: "127.0.0.1:1", username: nil, password: nil)
        let deadline = Date().addingTimeInterval(10)
        while session.isRunning && Date() < deadline { Thread.sleep(forTimeInterval: 0.01) }
        if session.isRunning { session.disconnect() }
        XCTAssertFalse(session.isRunning, "Refused loopback connection should complete and clean up")
        XCTAssertTrue(session.clipboard.clipSnapshot() == nil)
    }
}