import SwiftUI

/// Reports where a view is on screen.
struct ScreenFrameReader: NSViewRepresentable {
    let onChange: (CGRect) -> Void

    func makeNSView(context: Context) -> Reader { Reader() }

    func updateNSView(_ view: Reader, context: Context) { view.onChange = onChange }

    final class Reader: NSView {
        var onChange: ((CGRect) -> Void)?
        private var observer: NSObjectProtocol?
        private var last: CGRect?

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let observer { NotificationCenter.default.removeObserver(observer) }
            observer = window.map { window in
                NotificationCenter.default.addObserver(
                    forName: NSWindow.didMoveNotification, object: window, queue: .main
                ) { [weak self] _ in MainActor.assumeIsolated { self?.report() } }
            }
            report()
        }

        deinit {
            if let observer { NotificationCenter.default.removeObserver(observer) }
        }

        override func layout() {
            super.layout()
            report()
        }

        private func report() {
            // Deferred: layout runs inside a SwiftUI update.
            DispatchQueue.main.async { [weak self] in
                guard let self, let window = self.window else { return }
                let frame = window.convertToScreen(self.convert(self.bounds, to: nil))
                guard frame != self.last else { return }
                self.last = frame
                self.onChange?(frame)
            }
        }
    }
}
