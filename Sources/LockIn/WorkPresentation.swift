import Foundation
import LockInCore

enum WorkFilter: String, CaseIterable {
    case all = "All work", issues = "Issues", prs = "PRs"

    func includes(_ node: WorkNode) -> Bool {
        switch self {
        case .all: return true
        case .issues: return node.kind != .pullRequest
        case .prs: return node.kind == .pullRequest
        }
    }
}

/// One immutable projection keeps list rows, graph geometry, and connectors on the same revision.
struct WorkPresentation {
    struct RegionSummary: Equatable {
        var issueCount = 0
        var prCount = 0
        var unresolvedCount = 0
    }

    let graph: WorkGraph
    let sessionIDs: Set<String>
    let collapsed: Set<String>
    let nodes: [String: WorkNode]
    let dependencies: [WorkEdge]
    let conflicts: [WorkEdge]
    let memberships: [WorkEdge]
    let incoming: [String: [WorkEdge]]
    let outgoing: [String: [WorkEdge]]
    let blockerCounts: [String: Int]
    let rows: [WorkListLayout.Row]
    let layout: WorkGraphLayout
    let routes: [String: WorkEdgeRoute]
    /// Sub-issues name the issue containing them; linked PRs carry no container label.
    let containerLabels: [String: String]
    let regionSummaries: [String: RegionSummary]
    /// Issues the filter shows that have shown work inside them: the ones with a collapse toggle.
    let collapsibleIDs: Set<String>
    /// Collapsible issues inside no other collapsible issue: what Collapse All collapses, so expanding one
    /// shows its sub-issues as they were.
    let outermostCollapsibleIDs: Set<String>
    private let sessionWork: Set<String>

    init(graph: WorkGraph, sessionIDs: Set<String> = [], filter: WorkFilter, collapsed: Set<String>) {
        self.graph = graph
        self.sessionIDs = sessionIDs
        self.collapsed = collapsed
        sessionWork = graph.descendants(of: sessionIDs)
        let nodes = Dictionary(uniqueKeysWithValues: graph.nodes.map { ($0.id, $0) })
        self.nodes = nodes
        let sequencing = graph.sequencing
        dependencies = sequencing.edges
        conflicts = sequencing.conflicts
        memberships = graph.memberships
        incoming = Dictionary(grouping: dependencies, by: \.to)
        outgoing = Dictionary(grouping: dependencies, by: \.from)
        let unresolved = graph.blocking(dependencies)
        blockerCounts = Dictionary(grouping: unresolved, by: \.to).mapValues(\.count)
        let hierarchy = WorkHierarchy(graph: graph)
        let shown = Set(graph.nodes.filter(filter.includes).map(\.id))
        collapsibleIDs = Set(hierarchy.children.keys.filter {
            shown.contains($0) && !hierarchy.descendants($0).isDisjoint(with: shown)
        })
        outermostCollapsibleIDs = collapsibleIDs.filter { [collapsibleIDs] id in
            sequence(first: id, next: { hierarchy.parent[$0] }).dropFirst().allSatisfy { !collapsibleIDs.contains($0) }
        }
        rows = WorkListLayout(graph: graph, filter: filter, collapsed: collapsed, hierarchy: hierarchy).rows
        layout = WorkGraphLayout(graph: graph, filter: filter, collapsed: collapsed,
                                 hierarchy: hierarchy, dependencies: dependencies)
        routes = layout.routes
        // The same container the card is drawn inside.
        containerLabels = hierarchy.parent.reduce(into: [:]) { labels, link in
            if nodes[link.key]?.kind == .linear, let label = nodes[link.value]?.label { labels[link.key] = label }
        }
        regionSummaries = Dictionary(uniqueKeysWithValues: layout.groups.map { region in
            let members = region.memberIDs.compactMap { nodes[$0] }
            let prerequisites = Set(unresolved.filter { region.memberIDs.contains($0.to) || $0.to == region.id }.map(\.from))
            return (region.id, RegionSummary(issueCount: members.filter { $0.kind == .linear }.count,
                                             prCount: members.filter { $0.kind == .pullRequest }.count,
                                             unresolvedCount: prerequisites.count))
        })
    }

    /// Context work is shown only to place the session's own work: a prerequisite or a containing issue.
    func isContext(_ id: String) -> Bool { !sessionWork.contains(id) }
}

/// Routing and column packing share the space needed for rounded corners and separate arrowheads.
enum WorkGeometry {
    static let cornerRadius: CGFloat = 8
    static let arrowLength: CGFloat = 7
    static let arrowHalfWidth: CGFloat = 4
    static let arrowApproach: CGFloat = 18
    static let laneSpacing: CGFloat = 10
    static let columnGap: CGFloat = 48
    /// Context work is dimmed so the session's own work stands out.
    static let contextOpacity = 0.58
}
