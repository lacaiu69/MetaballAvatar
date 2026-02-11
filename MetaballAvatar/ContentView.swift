//
//  ContentView.swift
//  MetaballAvatar
//
//  Created by Caiu on 11/02/2026.
//

import SwiftUI

struct ContentView: View {
    @State private var thinking: Float = 1

    var body: some View {
        ZStack {
            Color.white.ignoresSafeArea()

            MetaballMetalView(thinking: $thinking)
                .ignoresSafeArea()

            VStack {
                Spacer()
                Toggle("Thinking", isOn: Binding(
                    get: { thinking > 0.5 },
                    set: { thinking = $0 ? 1 : 0 }
                ))
                .padding()
                .background(.ultraThinMaterial)
                .cornerRadius(14)
                .padding(.bottom, 24)
            }
        }
    }
}
