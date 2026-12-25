import ApplicationServices
import CursorLockKit

/// 游戏窗口在某一时刻的属性和控件结构。读取失败的内容为 `nil`。
///
/// 只读取控件的类型和位置，不读取标题和文字。
struct WindowSnapshot {
    let subrole: String?
    let isMain: Bool?
    let isMinimized: Bool?
    let isModal: Bool?
    let isFullScreen: Bool?
    let frame: CGRect?
    /// 仅在窗口为全屏主窗口时读取。
    private(set) var controls: [ControlDescriptor]?

    init(_ window: AXUIElement) {
        subrole = window.value(of: kAXSubroleAttribute)
        isMain = window.value(of: kAXMainAttribute)
        isMinimized = window.value(of: kAXMinimizedAttribute)
        isModal = window.value(of: kAXModalAttribute)
        isFullScreen = window.value(of: "AXFullScreen")
        frame = window.frame
        if isFullScreenMainWindow { controls = window.children?.compactMap(ControlDescriptor.init) }
    }

    var isFullScreenMainWindow: Bool {
        subrole == kAXStandardWindowSubrole && isMain == true && isMinimized == false && isModal == false
            && isFullScreen == true && frame != nil
    }

    /// 供日志比较的结构描述，不含位置。
    var structure: String {
        guard let controls else {
            func text(_ value: Bool?) -> String { value.map(String.init) ?? "无" }
            return "子类型=\(subrole ?? "无") 主窗口=\(text(isMain)) 最小化=\(text(isMinimized)) "
                + "模态=\(text(isModal)) 全屏=\(text(isFullScreen))"
        }
        return controls.map { $0.role + ($0.childRoles.isEmpty ? "" : "\($0.childRoles)") }.joined(separator: " | ")
    }

    var layout: String {
        "窗口 \(frame?.summary ?? "无")"
            + (controls.map { " 控件 " + $0.map { $0.frame?.summary ?? "无" }.joined(separator: " | ") } ?? "")
    }
}

private extension ControlDescriptor {
    init(_ element: AXUIElement) {
        let role: String = element.value(of: kAXRoleAttribute) ?? ""
        let children = role == kAXGroupRole ? element.children ?? [] : []
        self.init(role: role, childRoles: children.map { $0.value(of: kAXRoleAttribute) ?? "" }, frame: element.frame)
    }
}

extension AXUIElement {
    var children: [AXUIElement]? { value(of: kAXChildrenAttribute) }

    var focusedWindow: AXUIElement? {
        guard let value = copyValue(of: kAXFocusedWindowAttribute),
              CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
        return (value as! AXUIElement)
    }

    var frame: CGRect? {
        var origin = CGPoint.zero, size = CGSize.zero
        guard let position = copyValue(of: kAXPositionAttribute), CFGetTypeID(position) == AXValueGetTypeID(),
              let extent = copyValue(of: kAXSizeAttribute), CFGetTypeID(extent) == AXValueGetTypeID(),
              AXValueGetValue(position as! AXValue, .cgPoint, &origin),
              AXValueGetValue(extent as! AXValue, .cgSize, &size) else { return nil }
        return CGRect(origin: origin, size: size)
    }

    func value<Value>(of attribute: String) -> Value? { copyValue(of: attribute) as? Value }

    private func copyValue(of attribute: String) -> CFTypeRef? {
        var value: CFTypeRef?
        return AXUIElementCopyAttributeValue(self, attribute as CFString, &value) == .success ? value : nil
    }
}
