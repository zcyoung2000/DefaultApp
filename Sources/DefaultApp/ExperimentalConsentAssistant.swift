import ApplicationServices
import AppKit

enum ExperimentalConsentAssistant {
    static let permissionSettingsURL = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    static var isTrusted: Bool { AXIsProcessTrusted() }

    static func requestPermission() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        NSWorkspace.shared.open(permissionSettingsURL)
    }

    static func watch(extension fileExtension: String, applicationName: String, bundleID: String) async {
        while !Task.isCancelled {
            if isTrusted, confirmIfMatching(
                extension: fileExtension,
                applicationName: applicationName,
                bundleID: bundleID
            ) { return }
            try? await Task.sleep(for: .milliseconds(500))
        }
    }

    static func matchesConfirmation(
        text: String,
        buttonTitles: [String] = [],
        extension fileExtension: String,
        applicationName: String,
        bundleID: String
    ) -> Bool {
        let normalized = text.lowercased()
        let escapedExtension = NSRegularExpression.escapedPattern(for: fileExtension.lowercased())
        let extensionPattern = "(?<![a-z0-9])\\.\(escapedExtension)(?![a-z0-9])"
        let matchesExtension = normalized.range(of: extensionPattern, options: .regularExpression) != nil
        let matchesApplication = normalized.contains(applicationName.lowercased()) ||
            normalized.contains(bundleID.lowercased()) ||
            (buttonTitles.contains(where: isNamedAffirmativeButton) &&
             buttonTitles.contains(where: isContinueUsingButton))
        let defaultContext = normalized.contains("default") || normalized.contains("默认")
        let choiceContext = (normalized.contains("继续使用") && normalized.contains("打开") && normalized.contains("扩展名")) ||
            ((normalized.contains("continue using") || normalized.contains("keep using")) &&
             normalized.contains("open") && normalized.contains("extension"))
        return matchesExtension && matchesApplication && (defaultContext || choiceContext)
    }

    static func isAffirmativeButton(_ title: String, applicationName: String) -> Bool {
        let normalizedTitle = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let genericTitles = ["use", "change", "set as default", "使用", "更改", "设为默认"]
        let namedTitles = [
            "Use “\(applicationName)”", "Use \"\(applicationName)\"", "Use \(applicationName)",
            "使用“\(applicationName)”", "使用 \"\(applicationName)\"", "使用 \(applicationName)"
        ].map { $0.lowercased() }
        return genericTitles.contains(normalizedTitle) || namedTitles.contains(normalizedTitle) ||
            isNamedAffirmativeButton(title)
    }

    static func isNamedAffirmativeButton(_ title: String) -> Bool {
        let pattern = "^(?:use|使用)\\s*(?:“[^”]+”|\"[^\"]+\"|'[^']+'|「[^」]+」)$"
        return title.trimmingCharacters(in: .whitespacesAndNewlines)
            .range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    static func isContinueUsingButton(_ title: String) -> Bool {
        let normalized = title.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return normalized.hasPrefix("继续使用") || normalized.hasPrefix("continue using") ||
            normalized.hasPrefix("keep using")
    }

    static func isConfirmationWindow(role: String, subrole: String, isModal: Bool) -> Bool {
        let isDialogRole = role == (kAXWindowRole as String) || role == "AXSheet" || role == "AXDialog"
        return isDialogRole && (isModal || subrole == "AXDialog" || role == "AXSheet" || role == "AXDialog")
    }

    private static func confirmIfMatching(
        extension fileExtension: String,
        applicationName: String,
        bundleID: String
    ) -> Bool {
        var windowsToInspect: [(element: AXUIElement, title: String?)] = []
        let systemWide = AXUIElementCreateSystemWide()
        if let focusedApplication = elementAttribute(kAXFocusedApplicationAttribute, of: systemWide),
           let focusedWindow = elementAttribute(kAXFocusedWindowAttribute, of: focusedApplication) {
            windowsToInspect.append((focusedWindow, nil))
        }

        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
                as? [[String: Any]] else { return false }
        var inspectedPIDs = Set<pid_t>()
        for windowInfo in windows.prefix(24) {
            guard let ownerPID = windowInfo[kCGWindowOwnerPID as String] as? pid_t,
                  ownerPID > 0,
                  let boundsDictionary = windowInfo[kCGWindowBounds as String] as? [String: CGFloat] else { continue }
            var bounds = CGRect.zero
            guard CGRectMakeWithDictionaryRepresentation(boundsDictionary as CFDictionary, &bounds),
                  (160...1800).contains(bounds.width),
                  (100...1400).contains(bounds.height),
                  inspectedPIDs.insert(ownerPID).inserted else { continue }
            let appElement = AXUIElementCreateApplication(ownerPID)
            guard let appWindows = attribute(kAXWindowsAttribute, of: appElement) as? [AXUIElement] else { continue }
            let windowTitle = windowInfo[kCGWindowName as String] as? String ?? ""
            windowsToInspect.append(contentsOf: appWindows.map { ($0, windowTitle) })
        }

        for (appWindow, windowTitle) in windowsToInspect {
            let role = attribute(kAXRoleAttribute, of: appWindow) as? String ?? ""
            let subrole = attribute(kAXSubroleAttribute, of: appWindow) as? String ?? ""
            let isModal = attribute(kAXModalAttribute, of: appWindow) as? Bool ?? false
            guard isConfirmationWindow(role: role, subrole: subrole, isModal: isModal) else { continue }
            let title = attribute(kAXTitleAttribute, of: appWindow) as? String ?? ""
            if let windowTitle, !windowTitle.isEmpty, !title.isEmpty, windowTitle != title { continue }
            let elements = descendants(of: appWindow)
            let buttonTitles = elements.compactMap { element -> String? in
                guard attribute(kAXRoleAttribute, of: element) as? String == (kAXButtonRole as String) else { return nil }
                return attribute(kAXTitleAttribute, of: element) as? String
            }
            let text = ([title] + elements.compactMap { element in
                guard attribute(kAXRoleAttribute, of: element) as? String != (kAXButtonRole as String) else { return nil }
                return [kAXTitleAttribute, kAXValueAttribute, kAXDescriptionAttribute, kAXHelpAttribute]
                    .compactMap { attribute($0, of: element) as? String }
                    .joined(separator: " ")
            }).joined(separator: " ")

            guard matchesConfirmation(
                text: text,
                buttonTitles: buttonTitles,
                extension: fileExtension,
                applicationName: applicationName,
                bundleID: bundleID
            ) else { continue }

            for element in elements where attribute(kAXRoleAttribute, of: element) as? String == (kAXButtonRole as String) {
                guard let buttonTitle = attribute(kAXTitleAttribute, of: element) as? String,
                      isAffirmativeButton(buttonTitle, applicationName: applicationName),
                      AXUIElementPerformAction(element, kAXPressAction as CFString) == .success else { continue }
                return true
            }
        }
        return false
    }

    private static func descendants(of root: AXUIElement) -> [AXUIElement] {
        var result: [AXUIElement] = []
        var queue: [(AXUIElement, Int)] = [(root, 0)]
        var index = 0
        while index < queue.count, result.count < 160 {
            let (element, depth) = queue[index]
            index += 1
            result.append(element)
            guard depth < 6 else { continue }
            let children = attribute(kAXChildrenAttribute, of: element) as? [AXUIElement] ?? []
            queue.append(contentsOf: children.prefix(160 - result.count).map { ($0, depth + 1) })
        }
        return result
    }

    private static func attribute(_ name: String, of element: AXUIElement) -> CFTypeRef? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        return value
    }

    private static func elementAttribute(_ name: String, of element: AXUIElement) -> AXUIElement? {
        var value: CFTypeRef?
        guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success else { return nil }
        guard let value, CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }
}
