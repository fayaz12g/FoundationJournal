//
//  ChatView.swift
//  Wrapper
//
//  Created by Fayaz Shaikh on 11/7/25.
//

import SwiftUI
import FoundationModels
// MARK: ChatView (Extraction + Categorization)

struct ChatView: View {
    @EnvironmentObject private var store: JournalStore
    @State private var session = LanguageModelSession()
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var isStreaming = false
    @State private var currentPerspective: JournalEntry.Perspective = .firstPerson

    var body: some View {
        VStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(messages) { msg in
                        HStack {
                            if msg.isUser { Spacer() }
                            Text(msg.content)
                                .padding(12)
                                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 16))
                            if !msg.isUser { Spacer() }
                        }
                    }
                }
                .padding()
            }

            Divider()

            HStack {
                TextField("Type here...", text: $input)
                    .padding(10)
                    .background(.thinMaterial, in: Capsule())

                Button(action: send) {
                    Image(systemName: "arrow.up")
                        .font(.title2)
                        .padding(12)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .disabled(input.isEmpty || isStreaming)
            }
            .padding()
        }
        .navigationTitle("Chat")
        .onAppear { session = LanguageModelSession() }
    }

    func send() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        input = ""
        messages.append(ChatMessage(content: text, isUser: true))
        messages.append(ChatMessage(content: "", isUser: false))

        isStreaming = true

        Task {
            // 1) Continue conversational flow (streaming) -- your existing code
            var convInstructions = "You are a journaling assistant. You are to collect information about what a user did today. Your output should be a response to the user awknoledging the activities of their day, and if none are provided, prompt the user to share what they did today. Drive the conversation into sharing details about their day. If a user's story is vague, ask for more details to help explain what they did to paint a more vivid picture. Only collect information, prompt for more details, and validate the user. Do not summarize anything."
            if let current = store.entry(for: Date())?.formattedText, !current.isEmpty {
                convInstructions += " Use the following as context for follow-up questions: \(current)"
            }
            let convSession = LanguageModelSession(instructions: convInstructions)

            var convBuffer = ""
            for try await chunk in convSession.streamResponse(to: text, options: GenerationOptions(temperature: 0.4)) {
                convBuffer = chunk.content
                await MainActor.run {
                    if let idx = messages.lastIndex(where: { !$0.isUser }) {
                        messages[idx].content = convBuffer
                    }
                }
            }

            // 2) Extraction + categorization (single non-stream call that outputs strict JSON)
            // Build extraction prompt that asks for a deterministic JSON response describing:
            // - whether there's new info
            // - if new info, whether to append to an existing event (provide candidate event title)
            // - or create a new event with suggested title and items

            let currentTimeline = store.entry(for: Date())?.timeline.events ?? []
            let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
            let timelineJson = (try? String(data: encoder.encode(currentTimeline), encoding: .utf8)) ?? "[]"

            let extractPrompt = """
            You are a JSON-only extraction assistant.
Rules:
1) Examine the user's latest message (provided separately).
2) Examine the current timeline JSON (array of events with title and items).
3) If the user's message contains NO new factual details about what they DID today, output exactly: {\"result\":\"NO_NEW_INFO\"}
4) If there are new factual details, decide whether they belong to an existing event (by title similarity/semantic match) or should create a new event.
5) Output JSON exactly with this shape (no extra keys, no explanation):
{
  \"result\": \"NEW_INFO\",
  \"appendToEventTitle\": <string|null>,
  \"newEvent\": <object|null>
}
Where newEvent (if present) is: { \"title\": <string>, \"items\": [<string>] }
And appendToEventTitle is the title (string) of an existing event to append to, or null.
6) Use the user's exact wording for items as much as possible.
7) Never invent facts.

Current timeline: 
\(timelineJson)

User message: 
\(text)
"""

            let extractSession = LanguageModelSession(instructions: extractPrompt)

            do {
                let extractionResponse = try await extractSession.respond(to: "")
                let raw = extractionResponse.content.trimmingCharacters(in: .whitespacesAndNewlines)
                // Try to decode JSON
                struct ExtractionResult: Codable {
                    let result: String
                    let appendToEventTitle: String?
                    let newEvent: SimpleEvent?
                }
                struct SimpleEvent: Codable {
                    let title: String
                    let items: [String]
                }

                if let data = raw.data(using: .utf8), let decoded = try? JSONDecoder().decode(ExtractionResult.self, from: data) {
                    if decoded.result == "NO_NEW_INFO" {
                        // do nothing
                    } else if decoded.result == "NEW_INFO" {
                        if let appendTitle = decoded.appendToEventTitle, !appendTitle.isEmpty {
                            store.appendEventItem(for: Date(), eventTitle: appendTitle, items: decoded.newEvent?.items ?? [])
                        } else if let newEvent = decoded.newEvent {
                            store.appendEventItem(for: Date(), eventTitle: newEvent.title, items: newEvent.items)
                        }
                    }
                } else {
                    // If JSON parsing fails, be conservative: create a new event with user's sentence
                    store.appendEventItem(for: Date(), eventTitle: "Misc", items: [text])
                }
            } catch {
                print("Extraction error: \(error)")
                // fallback: save raw user sentence under Misc
                store.appendEventItem(for: Date(), eventTitle: "Misc", items: [text])
            }

            isStreaming = false
        }
    }
}

// MARK: Chat message model

struct ChatMessage: Identifiable {
    let id = UUID()
    var content: String
    let isUser: Bool
}
