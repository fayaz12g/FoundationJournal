//
//  journAIApp.swift
//  journAI
//
//  Created by Fayaz Shaikh on 11/7/25.
//

import SwiftUI

@main
struct journAIApp: App {
    @StateObject private var store = JournalStore.shared
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(store)
        }
    }
}
