import SwiftUI
import LockInCore

enum WorkViewMode: String, CaseIterable {
    case graph = "Graph", list = "List"
}

struct WorkView: View {
    @AppStorage("workViewMode") private var mode: WorkViewMode = .graph
    @EnvironmentObject var store: Store
    @State private var selection: String?
    @State private var filter: WorkFilter = .all
    @State private var collapsed = Set<String>()
    @State private var showAdd = false
    @State private var showConnections = false
    @State private var fitRevision = 0
    @State private var presentation = WorkPresentation(graph: WorkGraph(), filter: .all, collapsed: [])

    /// Everything the presentation is derived from in the store, so one change rebuilds the layout once.
    private struct Source: Equatable {
        var graph: WorkGraph
        var sessionIDs: Set<String>
    }

    private var source: Source { Source(graph: store.sessionGraph, sessionIDs: store.sessionWorkIDs) }
    private var selected: WorkNode? { selection.flatMap { presentation.nodes[$0] } }
    private var relevantImports: [WorkImport] {
        store.sessionImports
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            HStack(spacing: 0) {
                if mode == .graph {
                    GraphViewport(contentSize: presentation.layout.size, fitRevision: fitRevision) {
                        WorkGraphCanvas(presentation: presentation, selection: $selection, toggleCollapsed: toggleCollapsed)
                    }
                } else {
                    WorkListView(presentation: presentation,
                                 completedIDs: Set(store.graphSessionTasks.filter(\.completed).map(\.workIdentity)),
                                 selection: $selection, toggleCollapsed: toggleCollapsed,
                                 setDone: store.workLog == nil ? nil : { id, done in store.attemptWork { try store.setWorkDone(id, done: done) } })
                }
                if let node = selected {
                    Divider()
                    WorkDetailsView(node: node, presentation: presentation,
                                    relevantImports: relevantImports, selection: $selection)
                        .frame(width: 280)
                        .background(Color(nsColor: .controlBackgroundColor))
                }
            }
            Divider()
            footer
        }
        .background(Color(nsColor: .windowBackgroundColor))
        .sheet(isPresented: $showAdd) { AddGraphWorkView().environmentObject(store) }
        .sheet(isPresented: $showConnections) { WorkConnectionsView() }
        .onChange(of: store.workGraph.imports) { _, _ in fitRevision += 1 }
        .onChange(of: source, initial: true) { _, source in updateLayout(source) }
        .onChange(of: filter) { _, _ in updateLayout(source); fitRevision += 1 }
        .onChange(of: collapsed) { _, _ in updateLayout(source); fitRevision += 1 }
    }

    private func updateLayout(_ source: Source) {
        let needsInitialFit = presentation.layout.frames.isEmpty
        presentation = WorkPresentation(graph: source.graph, sessionIDs: source.sessionIDs,
                                        filter: filter, collapsed: collapsed)
        if needsInitialFit { fitRevision += 1 }
    }

    private var contextCount: Int { presentation.graph.nodes.filter { presentation.isContext($0.id) }.count }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Work").font(.title2.weight(.semibold))
                    Text("\(store.workLog == nil ? "Next session" : "This session") · \(presentation.sessionIDs.count) selected · \(contextCount) in context")
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Button { showConnections = true } label: { Image(systemName: "key") }
                    .help("Connections").accessibilityLabel("Connections")
                Menu {
                    Button("Refresh All") { store.refreshAllWork() }.keyboardShortcut("r")
                    Divider()
                    ForEach(relevantImports) { imported in
                        let node = store.workGraph.nodes.first { $0.id == imported.id }
                        Button(node.map { "\($0.label) · \($0.title)" } ?? imported.url) {
                            store.refreshWork(imported.url)
                        }
                    }
                } label: { Label("Refresh", systemImage: "arrow.clockwise") }
                .disabled(store.workImporting || relevantImports.isEmpty || !store.workGraphWritable)
                Button("Add work", systemImage: "plus") { showAdd = true }
                    .disabled(store.workImporting || !store.workGraphWritable)
            }
            HStack {
                Picker("View", selection: $mode) {
                    ForEach(WorkViewMode.allCases, id: \.self) { Text($0.rawValue + " View").tag($0) }
                }.pickerStyle(.segmented).labelsHidden().frame(width: 220)
                Spacer()
                Picker("Show", selection: $filter) {
                    ForEach(WorkFilter.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                }.pickerStyle(.segmented).frame(maxWidth: 270)
                collapseControls.padding(.leading, 8)
            }
        }.padding(20)
    }

    /// Collapse All folds the outermost issues, leaving top-level work; Expand All shows everything.
    private var collapseControls: some View {
        ControlGroup {
            Button { collapsed.formUnion(presentation.outermostCollapsibleIDs) } label: {
                Label("Collapse All", systemImage: "arrow.down.and.line.horizontal.and.arrow.up")
            }
            .help("Collapse all issues")
            .disabled(presentation.outermostCollapsibleIDs.isSubset(of: collapsed))
            Button { collapsed = [] } label: {
                Label("Expand All", systemImage: "arrow.up.and.line.horizontal.and.arrow.down")
            }
            .help("Expand all issues")
            .disabled(collapsed.isDisjoint(with: presentation.collapsibleIDs))
        }
        .labelStyle(.iconOnly)
        .fixedSize()
    }

    private func toggleCollapsed(_ id: String) {
        if !collapsed.insert(id).inserted { collapsed.remove(id) }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 5) {
            if store.workImporting {
                HStack {
                    ProgressView().controlSize(.small)
                    Text("Importing work…")
                    Button("Cancel") { store.workImportTask?.cancel() }
                }
            }
            if let message = store.workImportMessage {
                Text(message).textSelection(.enabled).lineLimit(3)
            }
            if !presentation.conflicts.isEmpty {
                Text("\(presentation.conflicts.count) conflicting dependencies need review.").foregroundStyle(.orange)
            }
            if mode == .graph {
                Text("Drag space to pan · Pinch to zoom · Muted cards are context")
                Text("Solid arrows: explicit order · Dashed arrows: inferred from branches")
            } else {
                Text("Select work to view dependencies · Check off work completed this session · Muted rows are context")
            }
        }.font(.caption).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading).padding(12)
    }
}
