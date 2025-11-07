//
//  JournalView.swift
//  Wrapper
//
//  Created by Fayaz Shaikh on 11/7/25.
//

import SwiftUI
import Combine
import FoundationModels

// MARK: Models (Structured timeline)

struct JournalEvent: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var items: [String]
    var timestamp: Date

    init(id: UUID = UUID(), title: String, items: [String] = [], timestamp: Date = Date()) {
        self.id = id
        self.title = title
        self.items = items
        self.timestamp = timestamp
    }
}

struct JournalDay: Codable {
    var events: [JournalEvent] = []

    var isEmpty: Bool { events.isEmpty }
}

struct JournalEntry: Identifiable, Codable {
    let id: UUID
    let date: Date
    var timeline: JournalDay
    var perspective: Perspective

    init(id: UUID = UUID(), date: Date = Date(), timeline: JournalDay = JournalDay(), perspective: Perspective = .firstPerson) {
        self.id = id
        self.date = date
        self.timeline = timeline
        self.perspective = perspective
    }

    enum Perspective: String, Codable, CaseIterable {
        case firstPerson = "First Person"
        case thirdPerson = "Third Person"
    }

    // Convenience formatted preview for compatibility with old UI
    var formattedText: String {
        timeline.events.map { event in
            let lines = event.items.map { "    - \($0)" }.joined(separator: "")
            return "• \(event.title)\(lines)"
        }
        .joined(separator: "")
    }
}

// MARK: Persistent JournalStore

final class JournalStore: ObservableObject {
    @Published private(set) var entries: [JournalEntry] = []
    static let shared = JournalStore()

    private let saveURL: URL
    private let queue = DispatchQueue(label: "JournalStore.save.queue")

    private init() {
        // Save file in Application Support
        let fm = FileManager.default
        if let appSupport = try? fm.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) {
            let dir = appSupport.appendingPathComponent("LifeNovel", isDirectory: true)
            try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            saveURL = dir.appendingPathComponent("journal.json")
        } else {
            saveURL = fm.temporaryDirectory.appendingPathComponent("journal.json")
        }
        load()
    }

    // MARK: CRUD

    func entry(for date: Date) -> JournalEntry? {
        entries.first { Calendar.current.isDate($0.date, inSameDayAs: date) }
    }

    func updateOrCreateEntry(for date: Date, update: (inout JournalEntry) -> Void) {
        if let idx = entries.firstIndex(where: { Calendar.current.isDate($0.date, inSameDayAs: date) }) {
            update(&entries[idx])
        } else {
            var new = JournalEntry(date: date)
            update(&new)
            entries.append(new)
        }
        save()
    }

    func appendEventItem(for date: Date, eventTitle: String, items: [String]) {
        updateOrCreateEntry(for: date) { entry in
            // Try to find an event with a matching title (case-insensitive). If none, create new.
            if let evIndex = entry.timeline.events.firstIndex(where: { $0.title.lowercased() == eventTitle.lowercased() }) {
                entry.timeline.events[evIndex].items.append(contentsOf: items)
            } else {
                let newEvent = JournalEvent(title: eventTitle, items: items, timestamp: Date())
                entry.timeline.events.append(newEvent)
                // Keep events sorted by timestamp (optional)
                entry.timeline.events.sort { $0.timestamp < $1.timestamp }
            }
        }
    }

    // Replace day's summary with a final summary (non-destructive: stored as a single synthesized string attached as a special event)
    func replaceSummary(for date: Date, summary: String) {
        updateOrCreateEntry(for: date) { entry in
            // remove any existing "Day Summary" event
            entry.timeline.events.removeAll(where: { $0.title == "Day Summary" })
            let summaryEvent = JournalEvent(title: "Day Summary", items: [summary], timestamp: Date())
            entry.timeline.events.append(summaryEvent)
        }
    }

    // MARK: Persistence

    private func load() {
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let data = try Data(contentsOf: self.saveURL)
                let decoded = try JSONDecoder().decode([JournalEntry].self, from: data)
                DispatchQueue.main.async {
                    self.entries = decoded
                }
            } catch {
                // No file or decode error -> start empty
                DispatchQueue.main.async {
                    self.entries = []
                }
            }
        }
    }

    private func save() {
        let snapshot = entries
        queue.async { [weak self] in
            guard let self = self else { return }
            do {
                let data = try JSONEncoder().encode(snapshot)
                try data.write(to: self.saveURL, options: .atomic)
            } catch {
                print("Failed to save journal: \(error)")
            }
        }
    }
}

// MARK: JournalView (Timeline UI)

struct JournalView: View {
    @EnvironmentObject private var store: JournalStore
    @State private var selectedDate: Date = Date()
    @State private var isSummarizing = false
    @State private var session = LanguageModelSession()

    var body: some View {
        VStack(spacing: 0) {
            DatePicker("Select Day", selection: $selectedDate, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .padding()

            Divider()

            if let entry = store.entry(for: selectedDate) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        ForEach(entry.timeline.events) { event in
                            DisclosureGroup {
                                VStack(alignment: .leading, spacing: 8) {
                                    ForEach(event.items, id: \.self) { item in
                                        Text("• \(item)")
                                    }
                                }
                                .padding(.vertical, 6)
                            } label: {
                                HStack {
                                    Text(event.title).bold()
                                    Spacer()
                                    Text(event.timestamp, style: .time)
                                        .foregroundColor(.secondary)
                                        .font(.caption)
                                }
                            }
                            .padding()
                            .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }

                        Button(action: summarizeDay) {
                            HStack {
                                Image(systemName: "sparkles")
                                Text(isSummarizing ? "Summarizing..." : "Summarize day")
                            }
                            .padding()
                            .frame(maxWidth: .infinity)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
                        }
                        .disabled(isSummarizing)

                    }
                    .padding()
                }
            } else {
                Text("No entry for this day.")
                    .foregroundColor(.secondary)
                    .padding()
            }
        }
        .navigationTitle("Journal")
        .onAppear { session = LanguageModelSession() }
    }

    // Summarize using the structured timeline. Non-destructive: replaces/creates a "Day Summary" event.
    func summarizeDay() {
        guard let entry = store.entry(for: selectedDate) else { return }
        isSummarizing = true

        Task {
            // Build JSON payload of timeline
            struct Payload: Codable { let events: [JournalEvent] }
            let payload = Payload(events: entry.timeline.events)
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            guard let json = try? encoder.encode(payload), let jsonString = String(data: json, encoding: .utf8) else {
                isSummarizing = false
                return
            }

            let instructions = """
            You are a writing assistant. Given the day's timeline JSON (events with titles and items), produce a polished first- or third-person summary of the day that faithfully uses only the provided content. Do not invent facts. Output only the summary text (no JSON) and be concise but evocative.
            """

            let lmSession = LanguageModelSession(instructions: instructions)
            do {
                let response = try await lmSession.respond(to: jsonString)
                let summary = response.content.trimmingCharacters(in: .whitespacesAndNewlines)
                store.replaceSummary(for: selectedDate, summary: summary)
            } catch {
                print("Summarize error: \(error)")
            }

            isSummarizing = false
        }
    }
}

