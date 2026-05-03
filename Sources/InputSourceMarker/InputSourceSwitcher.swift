import Carbon
import Foundation

final class InputSourceSwitcher {
    private var pendingWorkItem: DispatchWorkItem?

    func switchToDefault(from config: AppConfig, appName: String? = nil, bundleIdentifier: String? = nil) {
        guard config.general.autoSwitchDefaultOnAppActivation else {
            DebugLog.debug("Default input source switch disabled app=\(appName ?? "unknown") bundle=\(bundleIdentifier ?? "unknown")")
            return
        }

        let target = config.general.defaultInputModeID.flatMap(resolveInputSourceByModeID)
            ?? resolveInputSourceBySourceID(config.general.defaultInputSourceID)

        guard let target else {
            DebugLog.warning("No input source found for configured default sourceID=\(config.general.defaultInputSourceID) modeID=\(config.general.defaultInputModeID ?? "nil")")
            return
        }

        if let current = TISCopyCurrentKeyboardInputSource()?.takeRetainedValue(),
           inputSourceID(current) == inputSourceID(target),
           inputModeID(current) == inputModeID(target) {
            DebugLog.debug("Default input source already active app=\(appName ?? "unknown") bundle=\(bundleIdentifier ?? "unknown") sourceID=\(inputSourceID(current) ?? "nil") modeID=\(inputModeID(current) ?? "nil")")
            return
        }

        pendingWorkItem?.cancel()
        let targetSourceID = inputSourceID(target) ?? "nil"
        let targetModeID = inputModeID(target) ?? "nil"
        DebugLog.info("Non-default input source detected; switching app=\(appName ?? "unknown") bundle=\(bundleIdentifier ?? "unknown") targetSourceID=\(targetSourceID) targetModeID=\(targetModeID)")
        let workItem = DispatchWorkItem {
            let status = TISSelectInputSource(target)
            if status != noErr {
                DebugLog.warning("TISSelectInputSource failed status=\(status) targetSourceID=\(targetSourceID) targetModeID=\(targetModeID)")
            } else {
                DebugLog.info("TISSelectInputSource succeeded targetSourceID=\(targetSourceID) targetModeID=\(targetModeID)")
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
