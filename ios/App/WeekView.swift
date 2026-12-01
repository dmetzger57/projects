import SwiftUI
import ProjKitCore

/// The Week tab: the "0 - Week" project's task list (created on first visit). Whatever goes into Today
/// lands here too; finished tasks are taken off each time it's shown (`Ops.pruneWeek`).
struct WeekView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ProjectDetailView(folder: weekDirName)
                .navigationDestination(for: String.self) { ProjectDetailView(folder: $0) }
        }
        .task {
            await model.perform { ws in
                try Ops.ensureWeek(ws)
                try Ops.deliverScheduled(ws)        // tasks whose scheduled date has come land here
                try Ops.pruneWeek(ws)
            }
        }
    }
}
