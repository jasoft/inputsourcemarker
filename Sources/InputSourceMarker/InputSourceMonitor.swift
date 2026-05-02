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
        guard let source = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue() else { return }
        
        if let namePtr = TISGetInputSourceProperty(source, kTISPropertyLocalizedName),
           let idPtr = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) {
            
            let name = Unmanaged<CFString>.fromOpaque(namePtr).takeUnretainedValue() as String
            let id = Unmanaged<CFString>.fromOpaque(idPtr).takeUnretainedValue() as String
            
            print("Current input source: \(name) (\(id))")
            delegate?.inputSourceChanged(to: name, id: id)
        }
    }
}
