// SPDX-License-Identifier: GPL-3.0-only
//
//  SpringBoardTool.swift
//

import SwiftUI

struct SpringBoardTool: View {
    @EnvironmentObject private var model: SpringBoardModel
    @EnvironmentObject private var app: AppModel
    var domains: Set<PlistDomain> = [.springboard, .globalPreferences]
    var titleKey: String = "System Tweaks"

    @State private var footnoteText = ""
    @State private var footnoteBusy = false
    @State private var footnoteMessage: String?

    var body: some View {
        List {
            ForEach(SBCatalog.availableGroups(for: domains), id: \.self) { group in
                Section(L(group)) {
                    ForEach(SBCatalog.tweaks(in: group, domains: domains)) { tweak in
                        Toggle(isOn: binding(for: tweak.key)) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L(tweak.titleKey))
                                Text(L(tweak.detailKey))
                                    .font(.caption).foregroundStyle(.secondary)
                                if tweak.internalOnly {
                                    Text(L("iOS 27 gates this key to internal builds; customer builds may ignore it."))
                                        .font(.caption2).foregroundStyle(.orange)
                                }
                            }
                        }
                    }
                }
            }

            if domains.contains(.springboard) {
                Section {
                    TextField(L("Footnote text"), text: $footnoteText)
                        .autocorrectionDisabled()
                    Button {
                        applyFootnote(footnoteText)
                    } label: {
                        Label(L("Apply footnote"), systemImage: "textformat")
                    }
                    .disabled(footnoteBusy)
                    Button(role: .destructive) {
                        applyFootnote(nil)
                    } label: {
                        Label(L("Clear footnote"), systemImage: "textformat.alt")
                    }
                    .disabled(footnoteBusy)
                    if let footnoteMessage {
                        Text(footnoteMessage)
                            .font(.caption).foregroundStyle(.secondary)
                    }
                } header: {
                    Text(L("Lock Screen footnote"))
                } footer: {
                    Text(L("Custom text shown at the bottom of the Lock Screen."))
                }
            }

            Section {
                if model.hasBackup(for: domains) {
                    Button(role: .destructive) {
                        Task { await model.restoreOriginal(domains: domains) }
                    } label: {
                        Label(L("Restore original preferences"), systemImage: "arrow.uturn.backward")
                    }
                    .disabled(model.busy)
                }
            }
        }
        .navigationTitle(L(titleKey))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button(L("Apply")) { Task { await model.apply(domains: domains) } }
                    .fontWeight(.semibold)
                    .disabled(model.busy || !model.isDirty(for: domains))
            }
        }
        .task {
            await model.load()
            if domains.contains(.springboard) {
                footnoteText = await Task.detached { PlistStore.shared.lockScreenFootnote() }.value ?? ""
            }
        }
        .safeAreaInset(edge: .bottom) {
            PendingApplyBar(isVisible: model.isDirty(for: domains) && !model.busy) {
                Task { await model.apply(domains: domains) }
            }
        }
        .overlay { if model.busy { BusyOverlay(title: model.busyTitle, log: model.log) } }
        .animation(.easeInOut(duration: 0.18), value: model.busy)
        .alert(Brand.name, isPresented: Binding(
            get: { model.alertMessage != nil },
            set: { if !$0 { model.alertMessage = nil; model.suggestRespring = false } }
        )) {
            if model.suggestRespring {
                Button(L("Refresh SpringBoard")) { model.alertMessage = nil; model.suggestRespring = false; app.respring() }
                Button(L("Later"), role: .cancel) { model.alertMessage = nil; model.suggestRespring = false }
            } else {
                Button(L("OK")) { model.alertMessage = nil }
            }
        } message: {
            Text(model.alertMessage ?? "")
        }
    }

    private func applyFootnote(_ text: String?) {
        footnoteBusy = true
        footnoteMessage = nil
        Task {
            do {
                try await Task.detached {
                    try PlistStore.shared.writeLockScreenFootnote(text) { _ in }
                }.value
                footnoteMessage = L("Footnote saved. Check the Lock Screen.")
                if text == nil { footnoteText = "" }
            } catch {
                footnoteMessage = error.localizedDescription
            }
            footnoteBusy = false
        }
    }

    private func binding(for key: String) -> Binding<Bool> {
        Binding(
            get: { model.state[key] ?? false },
            set: { model.state[key] = $0 }
        )
    }
}

struct PendingApplyBar: View {
    let isVisible: Bool
    let action: () -> Void

    var body: some View {
        if isVisible {
            HStack(spacing: 12) {
                Image(systemName: "exclamationmark.circle.fill")
                    .foregroundStyle(.tint)
                Text(L("Pending changes — tap Apply to write"))
                    .font(.subheadline)
                    .lineLimit(2)
                Spacer(minLength: 4)
                Button(action: action) {
                    Text(L("Apply"))
                        .fontWeight(.semibold)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .shadow(color: .black.opacity(0.12), radius: 8, y: 3)
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}
