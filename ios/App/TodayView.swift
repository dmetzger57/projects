import SwiftUI
import ProjKitCore

/// The Today tab: the "0 - Today" project's task list (created on first visit).
struct TodayView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        NavigationStack {
            ProjectDetailView(folder: todayDirName)
                .navigationDestination(for: String.self) { ProjectDetailView(folder: $0) }
        }
        .task {
            await model.perform { ws in             // tasks whose scheduled date has come land here
                try Ops.ensureToday(ws)
                try Ops.deliverScheduled(ws)
            }
        }
    }
}
