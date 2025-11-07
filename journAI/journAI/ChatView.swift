//
//  ChatView.swift
//  Wrapper
//
//  Created by Fayaz Shaikh on 11/7/25.
//

import SwiftUI
import FoundationModels

struct ChatView: View {
    @State private var session = LanguageModelSession()
    @State private var messages: [ChatMessage] = []
    @State private var input = ""
    @State private var isStreaming = false
    @State private var currentPerspective: JournalEntry.Perspective = .firstPerson
    @StateObject private var store = JournalStore.shared
    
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
        let text = input
        input = ""
        messages.append(ChatMessage(content: text, isUser: true))
        messages.append(ChatMessage(content: "", isUser: false))
        let currentEntry = store.entry(for: Date())
        
        print(currentEntry?.content)
              
        isStreaming = true

        Task {
            var instructions = """
                You are a journaling assistant. You are to collect information about what a user did today. Your output should be a response to the user awknoledging the activities of their day, and if none are provided, prompt the user to share what they did today. Drive the conversation into sharing details about their day. If a user's story is vague, ask for more details to help explain what they did to paint a more vivid picture. Only collect information, prompt for more details, and validate the user. Do not summarize anything.
                """
            
            if currentEntry?.content != nil  {
                instructions += "For context into the user's day, here is everything they have shared already: \(currentEntry?.content)"
            }
            
            let options = GenerationOptions(temperature: 0.5)
            
            let session = LanguageModelSession(instructions: instructions)

            var buffer = ""

            for try await chunk in session.streamResponse(to: text, options: options) {
                buffer = chunk.content
                await MainActor.run {
                    if let idx = messages.lastIndex(where: { !$0.isUser }) {
                        messages[idx].content = buffer
                    }
                }
            }
            isStreaming = false
            
            // Now build the journal
            var extractInstructions = """
            You are an extraction assistant.

            Your job:
            - Look ONLY at the user's latest message.
            - Identify factual statements about what the user did today.
            - Exclude anything already in today's journal.
            - NEVER rewrite or rephrase the user's past journal.
            - NEVER summarize the day.
            - NEVER make up missing details.
            - If the message contains no new factual details about today's activities,
              respond ONLY with: NO_NEW_INFO.
            - If the message is a greeting, such as "hello", respond ONLY with: NO_NEW_INFO.
            - If new details exist, list them as short bullet points.
            - Use the user's exact wording as much as possible.
            """

            if let previous = currentEntry?.content {
                extractInstructions += "\nToday's journal so far:\n\(previous)"
            }

            let extractSession = LanguageModelSession(instructions: extractInstructions)
            let extraction = try await extractSession.respond(to: text).content
            
            if extraction != "NO_NEW_INFO" {
                let newEntryText = (currentEntry?.content ?? "") + "\n" + extraction
                store.updateOrCreate(date: Date(), newContent: newEntryText, perspective: currentPerspective)
            }
        }
    }
}


// MARK: Chat Components

struct ChatMessage: Identifiable {
    let id = UUID()
    var content: String
    let isUser: Bool
}

