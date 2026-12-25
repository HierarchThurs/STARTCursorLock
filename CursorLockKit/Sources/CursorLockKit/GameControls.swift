import ApplicationServices

/// START 窗口中一个顶层控件的结构，只含类型和位置，不含文字内容。
public struct ControlDescriptor: Equatable, Sendable {
    public var role: String
    public var childRoles: [String]
    public var frame: CGRect?

    public init(role: String, childRoles: [String] = [], frame: CGRect? = nil) {
        self.role = role
        self.childRoles = childRoles
        self.frame = frame
    }
}

/// 根据控件结构判断 START 窗口当前显示的内容。
///
/// START 的游戏画面、侧栏和弹窗位于同一个窗口，系统没有直接的区分方式，只能依据控件类型和形状识别。
public struct GameControls: Equatable, Sendable {
    /// 接收键盘输入的零尺寸文本区，仅在游戏画面中存在。
    private var hasInputArea = false
    private var hasNetworkStatus = false
    private var hasMenuIcon = false
    /// 圆形菜单图标展开后的位置。图标收起时为 `nil`。
    public private(set) var expandedMenuIcon: CGRect?
    /// 是否打开了侧栏、设置或弹窗。
    public private(set) var hasPanel = false

    /// 是否正在显示游戏画面且没有被遮挡。
    public var isShowingGame: Bool { !hasPanel && (hasInputArea || (hasNetworkStatus && hasMenuIcon)) }

    public init(_ controls: [ControlDescriptor]) {
        for control in controls {
            switch control.role {
            case kAXStaticTextRole: break
            case kAXTextAreaRole where control.frame?.size == .zero: hasInputArea = true
            case kAXGroupRole: classify(group: control)
            default: hasPanel = true
            }
        }
    }

    private mutating func classify(group: ControlDescriptor) {
        switch group.childRoles {
        case [kAXImageRole, kAXImageRole, kAXImageRole]:
            hasMenuIcon = true
        case let roles where roles.first == kAXImageRole && group.frame?.isSquare == true:
            // 菜单图标展开后子控件会变化，但始终是正方形；网络状态是长条形。
            hasMenuIcon = true
            expandedMenuIcon = group.frame
        case [kAXImageRole, kAXStaticTextRole]:
            hasNetworkStatus = true
        case [kAXImageRole]:
            break
        default:
            hasPanel = true
        }
    }
}

private extension CGRect {
    var isSquare: Bool { abs(width - height) <= 1 }
}
