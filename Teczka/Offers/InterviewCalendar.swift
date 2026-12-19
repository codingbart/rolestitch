import EventKitUI
import SwiftUI

// The system editor owns the calendar and asks the user to confirm the event.
struct InterviewCalendar: UIViewControllerRepresentable {
    let offer: JobOffer
    let start: Date
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(dismiss: dismiss) }

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let controller = EKEventEditViewController()
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = ["Interview", offer.company, offer.title].filter { !$0.isEmpty }.joined(separator: " · ")
        event.startDate = start
        event.endDate = start.addingTimeInterval(3600)
        controller.eventStore = store
        controller.event = event
        controller.editViewDelegate = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}

    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: DismissAction
        init(dismiss: DismissAction) { self.dismiss = dismiss }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            Task { @MainActor [dismiss] in dismiss() }
        }
    }
}
