// New SwiftUI skeleton for the "Life Novel" app
// Using FoundationModels on-device LLM
// Tabs: Journal (calendar), Chat, Settings

import SwiftUI
import FoundationModels
import Combine

struct ContentView: View {
    @State private var model = SystemLanguageModel.default

    var body: some View {
        Group {
            switch model.availability {
            case .available:
                TabView {
                    JournalView()
                        .tabItem { Label("Journal", systemImage: "calendar") }

                    ChatView()
                        .tabItem { Label("Chat", systemImage: "bubble.left.and.bubble.right") }

                    SettingsView()
                        .tabItem { Label("Settings", systemImage: "gear") }
                }
            case .unavailable(.deviceNotEligible):
               // Show an alternative UI.
                VStack(spacing: 16) {
                    Text("You are too broke to an afford Apple Intelligence capable device.")
                        .font(.headline)
                }
            case .unavailable(.appleIntelligenceNotEnabled):
               // Ask the person to turn on Apple Intelligence.
                VStack(spacing: 16) {
                    Text("Apple Intelligence is disabled. Please enable in settings.")
                        .font(.headline)
                }
            case .unavailable(.modelNotReady):
               // The model isn't ready because it's downloading or because of other system reasons.
                VStack(spacing: 16) {
                    Text("Apple Intelligence model isn't ready because it's downloading or because of other system reasons.")
                        .font(.headline)
                }
            case .unavailable(_):
                VStack(spacing: 16) {
                    Text("Apple Intelligence model unavailable")
                        .font(.headline)
                }
                .padding()
            }
        }
    }
}
