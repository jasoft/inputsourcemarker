import Foundation
import Carbon

protocol InputSourceMonitorDelegate: AnyObject {
    func inputSourceChanged(to name: String, id: String)
}

class InputSourceMonitor {
    weak var delegate: InputSourceMonitorDelegate?
    
    init() {
        setupObserver()
    }
    
    private func setupObserver() {
        DistributedNotificationCenter.default().addObserver(
            forName: NSNotification.Name("com.apple.Carbon.TISNotifySelectedKeyboardInputSourceChanged"),
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.notifyCurrentInputSource()
        }
    }
    
    func notifyCurrentInputSource() {
        if let current = currentInputSource() {
            let name = current.name
            let id = current.id
            DebugLog.info("Current input source name=\(name) id=\(id)")
            delegate?.inputSourceChanged(to: name, id: id)
        }
    }

    func currentInputSource() -> (name: String, id: String)? {
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
              let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName),
              let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }

        let name = Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
        let id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
        return (name, id)
    }
}
