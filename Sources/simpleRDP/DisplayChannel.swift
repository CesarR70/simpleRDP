import Foundation
import CFreeRDP

// The session owns this object until after FreeRDP has shut down its channels.
// Serialize the worker's sends with channel notifications from drdynvc.
final class DisplayChannel: @unchecked Sendable {
    private let lock = NSLock()
    private var context: UnsafeMutablePointer<DispClientContext>?
    private var maximumArea: UInt64?
    private var pending: (size: RDPResolution, deadline: TimeInterval)?
    private var failure: String?

    func attach(_ channel: UnsafeMutablePointer<DispClientContext>) {
        lock.lock()
        defer { lock.unlock() }
        maximumArea = nil
        context = channel
        channel.pointee.custom = Unmanaged.passUnretained(self).toOpaque()
        channel.pointee.DisplayControlCaps = { channel, count, factorA, factorB in
            guard let channel, let custom = channel.pointee.custom else { return 0 }
            let display = Unmanaged<DisplayChannel>.fromOpaque(custom).takeUnretainedValue()
            display.lock.lock()
            if display.context == channel {
                // MS-RDPEDISP 2.2.2.1: a total pixel budget, not separate width/height limits.
                let area = (UInt64(factorA) * UInt64(factorB)).multipliedReportingOverflow(by: UInt64(count))
                display.maximumArea = area.overflow ? UInt64.max : area.partialValue
            }
            display.lock.unlock()
            return 0
        }
    }

    func detach() {
        lock.lock()
        defer { lock.unlock() }
        context = nil
        maximumArea = nil
        pending = nil
        failure = nil
    }

    @discardableResult
    func request(_ size: RDPResolution) -> UInt64? {
        lock.lock()
        defer { lock.unlock() }
        pending = nil
        failure = "Live resize unavailable. Reconnect to try the selected size."
        guard let maximumArea, let context, let send = context.pointee.SendMonitorLayout else { return nil }
        guard UInt64(size.width) * UInt64(size.height) <= maximumArea else {
            failure = "\(size.displayName) exceeds this server’s live resize limit of \(maximumArea) pixels."
            return nil
        }
        var layout = DISPLAY_CONTROL_MONITOR_LAYOUT()
        layout.Flags = UInt32(DISPLAY_CONTROL_MONITOR_PRIMARY)
        layout.Width = size.width
        layout.Height = size.height
        // Physical dimensions in millimetres at 96 DPI, with no extra scaling.
        layout.PhysicalWidth = size.width * 254 / 960
        layout.PhysicalHeight = size.height * 254 / 960
        layout.DesktopScaleFactor = 100
        layout.DeviceScaleFactor = 100
        guard send(context, 1, &layout) == 0 else { return nil }
        failure = nil
        pending = (size, ProcessInfo.processInfo.systemUptime + 8)
        return maximumArea
    }

    // A successful write doesn't mean the server actually resized the desktop.
    func resizeFailure(dimensions: (width: Int, height: Int)?) -> String? {
        lock.lock()
        defer { lock.unlock() }
        if let pending {
            if let dimensions, dimensions.width == pending.size.width, dimensions.height == pending.size.height {
                self.pending = nil
            } else if ProcessInfo.processInfo.systemUptime >= pending.deadline {
                failure = "No frame received at \(pending.size.displayName). Reconnect to try the selected size."
                self.pending = nil
            }
        }
        return failure
    }
}

let displayConnected: pChannelConnectedEventHandler = { context, args in
    guard let args, let name = args.pointee.name, String(cString: name) == DISP_DVC_CHANNEL_NAME,
          let raw = args.pointee.pInterface else { return }
    FramebufferRegistry.display(for: context)?.attach(raw.assumingMemoryBound(to: DispClientContext.self))
}

let displayDisconnected: pChannelDisconnectedEventHandler = { context, args in
    guard let name = args?.pointee.name, String(cString: name) == DISP_DVC_CHANNEL_NAME else { return }
    FramebufferRegistry.display(for: context)?.detach()
}
