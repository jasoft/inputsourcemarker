import Carbon
import Foundation

final class InputSourceSwitcher {
    private var pendingWorkItem: DispatchWorkItem?

    func switchToDefault(from config: AppConfig) {
        guard config.general.autoSwitchDefaultOnAppActivation else { return }

        let target = config.general.defaultInputModeID.flatMap(resolveInputSourceByModeID)
            ?? resolveInputSourceBySourceID(config.general.defaultInputSourceID)

        guard let target else {
            print("No input source found for configured default: \(config.general.defaultInputSourceID)")
            return
        }

        if let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           inputSourceID(current) == inputSourceID(target),
           inputModeID(current) == inputModeID(target) {
            return
        }

        pendingWorkItem?.cancel()
        let workItem = DispatchWorkItem {
            let status = TISSelectInputSource(target)
            if status != noErr {
                print("TISSelectInputSource failed with status \(status)")
            }
        }

        pendingWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: workItem)
    }

    private func resolveInputSourceBySourceID(_ sourceID: String) -> TISInputSource? {
        let matches = inputSourceList().filter {
            inputSourceID($0) == sourceID && isSelectable($0)
        }

        return matches.first(where: { inputModeID($0) == nil }) ?? matches.first
    }

    private func resolveInputSourceByModeID(_ modeID: String) -> TISInputSource? {
        inputSourceList().first {
            inputModeID($0) == modeID && isSelectable($0)
        }
    }

    private func inputSourceList() -> [TISInputSource] {
        let sources = TISCreateInputSourceList(nil, false).takeRetainedValue() as NSArray
        return sources as? [TISInputSource] ?? []
    }

    private func inputSourceID(_ source: TISInputSource) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceID) else {
            return nil
        }

        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    private func inputModeID(_ source: TISInputSource) -> String? {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputModeID) else {
            return nil
        }

        return Unmanaged<CFString>.fromOpaque(pointer).takeUnretainedValue() as String
    }

    private func isSelectable(_ source: TISInputSource) -> Bool {
        guard let pointer = TISGetInputSourceProperty(source, kTISPropertyInputSourceIsSelectCapable) else {
            return false
        }

        return CFBooleanGetValue(Unmanaged<CFBoolean>.fromOpaque(pointer).takeUnretainedValue())
    }
}
