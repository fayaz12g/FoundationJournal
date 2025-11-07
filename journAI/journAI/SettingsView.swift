//
//  SettingsView.swift
//  Wrapper
//
//  Created by Fayaz Shaikh on 11/7/25.
//


import SwiftUI

struct SettingsView: View {
    @AppStorage("perspective") private var perspective: String = JournalEntry.Perspective.firstPerson.rawValue

    var body: some View {
        Form {
            Section(header: Text("Writing Perspective")) {
                Picker("Perspective", selection: $perspective) {
                    ForEach(JournalEntry.Perspective.allCases, id: \.rawValue) { p in
                        Text(p.rawValue).tag(p.rawValue)
                    }
                }
            }
        }
        .navigationTitle("Settings")
    }
}
