import AppKit
@main enum QingJie {
    @MainActor static func main() throws {
        let app = NSApplication.shared
        #if TESTS
        try tests()
        #else
        let delegate = App()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
        #endif
    }
}
