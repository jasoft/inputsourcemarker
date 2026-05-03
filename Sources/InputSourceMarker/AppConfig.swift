import Foundation

struct AppConfig {
    struct General {
        var autoSwitchDefaultOnAppActivation = true
        var defaultInputSourceID = "com.tencent.inputmethod.wetype.pinyin"
        var defaultInputModeID: String?
    }

    var general = General()
    let loadedFrom: String?

    static func load() -> AppConfig {
        let paths = candidatePaths()
        for path in paths {
            guard FileManager.default.fileExists(atPath: path),
                  let contents = try? String(contentsOfFile: path, encoding: .utf8) else {
                continue
            }

            return parse(contents, loadedFrom: path)
        }

        return AppConfig(loadedFrom: nil)
    }

    private static func parse(_ contents: String, loadedFrom path: String) -> AppConfig {
        var config = AppConfig(loadedFrom: path)
        var section = ""

        for rawLine in contents.components(separatedBy: .newlines) {
            let line = stripComment(from: rawLine).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !line.isEmpty else { continue }

            if line.hasPrefix("["), line.hasSuffix("]") {
                section = String(line.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
                continue
            }

            let parts = line.split(separator: "=", maxSplits: 1).map {
                String($0).trimmingCharacters(in: .whitespacesAndNewlines)
            }
            guard parts.count == 2 else { continue }

            let key = section.isEmpty ? parts[0] : "\(section).\(parts[0])"
            let value = parseValue(parts[1])

            switch key {
            case "general.auto_switch_default_on_app_activation":
                if let boolValue = parseBool(value) {
                    config.general.autoSwitchDefaultOnAppActivation = boolValue
                }
            case "general.default_input_source_id":
                if !value.isEmpty {
                    config.general.defaultInputSourceID = value
                }
            case "general.default_input_mode_id":
                config.general.defaultInputModeID = value.isEmpty ? nil : value
            default:
                continue
            }
        }

        return config
    }

    private static func candidatePaths() -> [String] {
        var paths: [String] = []

        if let envPath = ProcessInfo.processInfo.environment["INPUT_SOURCE_MARKER_CONFIG"], !envPath.isEmpty {
            paths.append((envPath as NSString).expandingTildeInPath)
        }

        if let home = FileManager.default.homeDirectoryForCurrentUser.path.removingPercentEncoding {
            paths.append("\(home)/.config/inputsourcemarker/config.toml")
        }

        paths.append(contentsOf: projectRelativeConfigPaths())
        return Array(NSOrderedSet(array: paths)) as? [String] ?? paths
    }

    private static func projectRelativeConfigPaths() -> [String] {
        var paths: [String] = []
        var directories: [URL] = [
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath),
            URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath().deletingLastPathComponent()
        ]

        while let directory = directories.popLast() {
            paths.append(directory.appendingPathComponent("config/input-source-marker.toml").path)

            let parent = directory.deletingLastPathComponent()
            if parent.path == directory.path { continue }
            if paths.count < 16 {
                directories.append(parent)
            }
        }

        return paths
    }

    private static func stripComment(from line: String) -> String {
        var inString = false
        var escaped = false
        var result = ""

        for character in line {
            if escaped {
                result.append(character)
                escaped = false
                continue
            }

            if character == "\\" {
                result.append(character)
                escaped = true
                continue
            }

            if character == "\"" {
                inString.toggle()
                result.append(character)
                continue
            }

            if character == "#", !inString {
                break
            }

            result.append(character)
        }

        return result
    }

    private static func parseValue(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("\""), trimmed.hasSuffix("\""), trimmed.count >= 2 else {
            return trimmed
        }

        return String(trimmed.dropFirst().dropLast())
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\\\", with: "\\")
    }

    private static func parseBool(_ value: String) -> Bool? {
        switch value.lowercased() {
        case "true": return true
        case "false": return false
        default: return nil
        }
    }
}

