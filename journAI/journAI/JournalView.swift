//
//  JournalView.swift
//  Wrapper
//
//  Created by Fayaz Shaikh on 11/7/25.
//

import SwiftUI
import Combine

struct JournalView: View {
    @State private var selectedDate: Date = Date()
    @StateObject private var store = JournalStore.shared

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                DatePicker("Select Day", selection: $selectedDate, displayedComponents: .date)
                    .datePickerStyle(.graphical)
                    .padding()

                Divider()

                if let entry = store.entry(for: selectedDate) {
                    ScrollView {
                        Text(entry.content)
                            .padding()
                    }
                } else {
                    Text("No entry for this day.")
                        .foregroundColor(.secondary)
                        .padding()
                }
            }
            .navigationTitle("Journal")
        }
    }
}


// MARK: Journal Components

struct JournalEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    var content: String
    var perspective: Perspective

    enum Perspective: String, Codable, CaseIterable {
        case firstPerson = "First Person"
        case thirdPerson = "Third Person"
    }
}

struct JournalDay: Codable {
    var events: [JournalEvent]
}

struct JournalEvent: Codable, Identifiable {
    let id: UUID
    var title: String
    var items: [String]      
}


class JournalStore: ObservableObject {
    @Published var entries: [JournalEntry] = []
    static let shared = JournalStore()

    func entry(for date: Date) -> JournalEntry? {
        entries.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    func updateOrCreate(date: Date, newContent: String, perspective: JournalEntry.Perspective) {
        print("Updating entry with new content: ")
        print(newContent)
        if let idx = entries.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) {
            print("if")
            entries[idx].content = newContent
            entries[idx].perspective = perspective
        } else {
            let entry = JournalEntry(id: UUID(), date: date, content: newContent, perspective: perspective)
            print("else")
            entries.append(entry)
        }
    }
}
