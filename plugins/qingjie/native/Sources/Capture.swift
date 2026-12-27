import AppKit
import ScreenCaptureKit

enum ShotError: LocalizedError {
    case noDisplay, missingTarget, noImage
    var errorDescription: String? {
        switch self {
        case .noDisplay: return "找不到显示器，请检查显示器连接后重试。"
        case .missingTarget: return "没有找到可隐藏的前台应用。请先点一下需要隐藏的窗口，再点剪刀旁的箭头。"
        case .noImage: return "这次没能生成图片，请重新框选。"
        }
    }
}

struct FrontApp {
    let pid: pid_t
    let bundle: String?
    let name: String
    init(_ app: NSRunningApplication) {
        pid = app.processIdentifier
        bundle = app.bundleIdentifier
        name = app.localizedName ?? "前台应用"
    }
    init(pid: pid_t, bundle: String?, name: String) {
        self.pid = pid
        self.bundle = bundle
        self.name = name
    }
}

// Never fall back to an unfiltered image for a hidden capture.
func excludedIDs(apps: [(pid_t, String)], own: pid_t, hiding target: FrontApp?) throws -> Set<pid_t> {
    var result: Set<pid_t> = [own]
    if let target {
        guard target.pid != own, apps.contains(where: { $0.0 == target.pid }) else { throw ShotError.missingTarget }
        result.insert(target.pid)
        if let bundle = target.bundle, !bundle.isEmpty {
            for (pid, id) in apps where id == bundle || id.hasPrefix(bundle + ".helper") {
                result.insert(pid)
            }
        }
    }
    return result
}

@MainActor
func snapshots(hiding target: FrontApp?) async throws -> [(NSScreen, Frame)] {
    let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly:true)
    let omitted = try excludedIDs(apps:content.applications.map { ($0.processID, $0.bundleIdentifier) },
                                  own:getpid(), hiding:target)
    let apps = content.applications.filter { omitted.contains($0.processID) }
    let windows = content.windows.filter { window in
        window.isOnScreen && window.windowLayer == 0 &&
            window.owningApplication.map { !omitted.contains($0.processID) } == true
    }
    // Keep click-to-select consistent with the visible stacking order, even behind an excluded app.
    let listing = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]] ?? []
    let order = listing.compactMap { ($0[kCGWindowNumber as String] as? NSNumber)?.uint32Value }
    let byID = Dictionary(uniqueKeysWithValues:windows.map { ($0.windowID, $0) })
    let sorted = order.isEmpty ? windows : order.compactMap { byID[$0] }
    var results: [(NSScreen, Frame)] = []
    for screen in NSScreen.screens {
        guard let id = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
              let display = content.displays.first(where: { $0.displayID == id.uint32Value }) else { continue }
        let filter = SCContentFilter(display:display, excludingApplications:apps, exceptingWindows:[])
        let config = SCStreamConfiguration()
        let size = screen.frame.size
        config.width = Int((size.width * screen.backingScaleFactor).rounded())
        config.height = Int((size.height * screen.backingScaleFactor).rounded())
        config.showsCursor = false
        config.capturesAudio = false
        config.colorSpaceName = CGColorSpace.sRGB
        config.shouldBeOpaque = true
        let image = try await SCScreenshotManager.captureImage(contentFilter:filter, configuration:config)
        let regions = sorted.compactMap { windowRect($0.frame, on:display.frame, size:size) }
        results.append((screen, Frame(image:image, size:size, windows:regions)))
    }
    guard !results.isEmpty else { throw ShotError.noDisplay }
    return results
}
