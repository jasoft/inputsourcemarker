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
        
        let name = TISGetInputSourceProperty(source, kTISPropertyLocalizedName)
        let id = TISGetInputSourceProperty(source, kTISPropertyInputSourceID)
        
        let nameStr = Unmanaged<CFString>.fromOpaque(name!).takeUnretainedValue() as String
        let idStr = Unmanaged<CFString>.fromOpaque(id!).takeUnretainedValue() as String
        
        delegate?.inputSourceChanged(to: nameStr, id: idStr)
    }
}
