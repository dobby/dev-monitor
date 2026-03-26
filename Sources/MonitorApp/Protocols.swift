import AppKit
import MonitorCore

@MainActor
protocol SidebarViewControllerDelegate: AnyObject {
    func sidebarViewController(_ controller: SidebarViewController, didUpdateFilter filter: ProcessFilterState)
    func sidebarViewController(_ controller: SidebarViewController, didUpdateSort sortField: ProcessSortField)
}

@MainActor
protocol ProcessListViewControllerDelegate: AnyObject {
    func processListViewController(_ controller: ProcessListViewController, didUpdateSearchQuery query: String)
    func processListViewController(_ controller: ProcessListViewController, didUpdateSort sortState: ProcessSortState)
    func processListViewController(_ controller: ProcessListViewController, didUpdateVisibleSelection selectedTargets: Set<SelectionTarget>, visibleTargets: Set<SelectionTarget>)
    func processListViewController(_ controller: ProcessListViewController, didChangePauseState isPaused: Bool)
    func processListViewControllerDidRequestRulesWorkspace(_ controller: ProcessListViewController)
    func processListViewController(_ controller: ProcessListViewController, didRequestAction action: RuleActionKind, forTarget target: SelectionTarget)
    func processListViewController(_ controller: ProcessListViewController, didRequestToggleWatch target: SelectionTarget)
}

@MainActor
protocol InspectorViewControllerDelegate: AnyObject {
    func inspectorViewControllerDidRequestCopyPath(_ controller: InspectorViewController)
    func inspectorViewControllerDidRequestCopyCommandLine(_ controller: InspectorViewController)
    func inspectorViewController(_ controller: InspectorViewController, didRequestAction action: RuleActionKind)
    func inspectorViewControllerDidRequestToggleWatch(_ controller: InspectorViewController)
    func inspectorViewController(_ controller: InspectorViewController, didSelectTreeProcessWithStableKey stableKey: String)
}
