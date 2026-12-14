import SwiftUI

/// Gelişmiş Hacktivity filtreleri. Değişiklikler "Uygula"ya basınca geçerli olur.
struct HacktivityFilterSheet: View {
    @Binding var filter: HacktivityFilter
    @Environment(\.dismiss) private var dismiss
    @State private var draft = HacktivityFilter()
    @State private var weaknessSearch = ""

    private let chipColumns = [GridItem(.adaptive(minimum: 104), spacing: 8, alignment: .leading)]

    private var visibleWeaknesses: [WeaknessType] {
        let q = weaknessSearch.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return WeaknessType.all }
        return WeaknessType.all.filter { $0.label.localizedCaseInsensitiveContains(q) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Group {
                    Section {
                        HStack(spacing: 8) {
                            Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                            TextField(L("Zafiyet ara ya da yaz (ör. Prototype Pollution)"), text: $weaknessSearch)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                        LazyVGrid(columns: chipColumns, alignment: .leading, spacing: 8) {
                            ForEach(visibleWeaknesses) { w in
                                FilterChip(title: w.label, selected: draft.weaknesses.contains(w.id)) {
                                    toggle(&draft.weaknesses, w.id)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                        if visibleWeaknesses.isEmpty, !weaknessSearch.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button {
                                draft.customWeakness = weaknessSearch.trimmingCharacters(in: .whitespaces)
                                weaknessSearch = ""
                            } label: {
                                Label(LF("\"%@\" ara", weaknessSearch.trimmingCharacters(in: .whitespaces)), systemImage: "plus.circle")
                            }
                        }
                        if !draft.customWeakness.isEmpty {
                            HStack {
                                Label(draft.customWeakness, systemImage: "text.magnifyingglass")
                                Spacer()
                                Button { draft.customWeakness = "" } label: {
                                    Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                }
                                .buttonStyle(.borderless)
                                .accessibilityLabel(L("Kaldır"))
                            }
                        }
                    } header: {
                        Text(L("Zafiyet türü"))
                    } footer: {
                        Text(L("Birden çok seçim yaparsan bunlardan herhangi birini içeren raporlar gelir."))
                    }

                    Section(L("Önem derecesi")) {
                        LazyVGrid(columns: chipColumns, alignment: .leading, spacing: 8) {
                            ForEach(HacktivityFilter.Severity.all, id: \.self) { s in
                                FilterChip(title: s.capitalized, selected: draft.severities.contains(s), color: SeverityBadge.color(s)) {
                                    toggle(&draft.severities, s)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section(L("Durum")) {
                        LazyVGrid(columns: chipColumns, alignment: .leading, spacing: 8) {
                            ForEach(HacktivityFilter.Substate.all, id: \.self) { s in
                                FilterChip(title: Fmt.stateLabel(s), selected: draft.substates.contains(s)) {
                                    toggle(&draft.substates, s)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section(L("Varlık türü")) {
                        LazyVGrid(columns: chipColumns, alignment: .leading, spacing: 8) {
                            ForEach(AssetType.all) { a in
                                FilterChip(title: a.label, selected: draft.assetTypes.contains(a.value)) {
                                    toggle(&draft.assetTypes, a.value)
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }

                    Section(L("Ödül ve tarih")) {
                        Picker(L("En az ödül"), selection: $draft.minBounty) {
                            ForEach(HacktivityFilter.bountyOptions, id: \.self) { v in
                                Text(v == 0 ? L("Fark etmez") : Fmt.money(Double(v))).tag(v)
                            }
                        }
                        Picker(L("Açıklanma tarihi"), selection: $draft.disclosedWithinDays) {
                            ForEach(HacktivityFilter.dayOptions, id: \.self) { d in
                                Text(HacktivityFilter.dayLabel(d)).tag(d)
                            }
                        }
                        Toggle(L("Sadece CVE'si olanlar"), isOn: $draft.hasCVE)
                        Toggle(L("Ortak çalışma (collaboration)"), isOn: $draft.collaboration)
                    }

                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "building.2").foregroundStyle(.secondary).frame(width: 20)
                            TextField(L("Program adı (ör. GitLab)"), text: $draft.program)
                                .autocorrectionDisabled()
                        }
                        HStack(spacing: 10) {
                            Image(systemName: "at").foregroundStyle(.secondary).frame(width: 20)
                            TextField(L("Araştırmacı kullanıcı adı"), text: $draft.reporter)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    } header: {
                        Text(L("Program ve araştırmacı"))
                    } footer: {
                        Text(L("Program adını HackerOne'daki gibi büyük-küçük harfe dikkat ederek yaz (ör. GitLab, IBM)."))
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .h1Background()
            .navigationTitle(L("Filtreler"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L("Sıfırla")) { draft = HacktivityFilter() }
                        .disabled(draft.isEmpty)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Uygula")) {
                        filter = draft
                        dismiss()
                    }
                    .bold()
                }
            }
            .onAppear { draft = filter }
            .sensoryFeedback(.selection, trigger: draft)
        }
    }

    private func toggle(_ set: inout Set<String>, _ value: String) {
        if set.contains(value) { set.remove(value) } else { set.insert(value) }
    }
}
