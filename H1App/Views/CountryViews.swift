import SwiftUI

/// Aranabilir, bayraklı ülke seçici. Takip listesi olan ülkeler üstte gösterilir.
struct CountryPickerView: View {
    @Binding var selection: String
    @AppStorage(CountryHackers.key) private var raw = "{}"
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var lists: [String: [String]] { CountryHackers.decode(raw) }

    private var tracked: [String] {
        lists.filter { !$0.value.isEmpty }.map(\.key)
            .sorted { Countries.name($0).localizedStandardCompare(Countries.name($1)) == .orderedAscending }
    }

    private var filtered: [String] {
        let q = search.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else { return Countries.all }
        return Countries.all.filter {
            Countries.name($0).localizedCaseInsensitiveContains(q) || $0.localizedCaseInsensitiveContains(q)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    if search.isEmpty {
                        Section(L("Önerilen")) {
                            row(Countries.deviceRegion)
                            ForEach(tracked.filter { $0 != Countries.deviceRegion }, id: \.self) { row($0) }
                        }
                    }
                    Section(search.isEmpty ? L("Tüm ülkeler") : L("Sonuçlar")) {
                        ForEach(filtered, id: \.self) { row($0) }
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .h1Background()
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: L("Ülke ara"))
            .navigationTitle(L("Ülke seç"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Kapat")) { dismiss() } }
            }
        }
    }

    private func row(_ code: String) -> some View {
        Button {
            selection = code
            dismiss()
        } label: {
            HStack(spacing: 12) {
                Text(Countries.flag(code)).font(.title2)
                Text(Countries.name(code)).foregroundStyle(.primary)
                Spacer()
                let n = lists[code]?.count ?? 0
                if n > 0 {
                    Label("\(n)", systemImage: "person.2.fill")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.secondary)
                }
                if selection == code {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.tint)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Seçili ülkenin araştırmacı listesini düzenler.
struct HackerListEditor: View {
    let country: String
    @AppStorage(CountryHackers.key) private var raw = "{}"
    @Environment(\.dismiss) private var dismiss
    @State private var users: [String] = []
    @State private var input = ""
    @FocusState private var inputFocused: Bool

    private var pending: [String] {
        HackerList.parse(input).filter { n in !users.contains { $0.caseInsensitiveCompare(n) == .orderedSame } }
    }

    var body: some View {
        NavigationStack {
            List {
                Group {
                    Section {
                        HStack(spacing: 10) {
                            Image(systemName: "at").foregroundStyle(.secondary)
                            TextField(L("kullanıcı adı"), text: $input)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .focused($inputFocused)
                                .onSubmit(add)
                                .submitLabel(.done)
                            Button(action: add) {
                                Image(systemName: "plus.circle.fill").font(.title3)
                            }
                            .buttonStyle(.borderless)
                            .disabled(pending.isEmpty)
                        }
                    } header: {
                        Text(L("Araştırmacı ekle"))
                    } footer: {
                        Text(L("Birden çok kullanıcıyı virgül, boşluk ya da satırla ayırıp tek seferde yapıştırabilirsin."))
                    }

                    Section {
                        if users.isEmpty {
                            Text(L("Henüz kimse eklenmedi")).foregroundStyle(.secondary)
                        }
                        ForEach(users, id: \.self) { u in
                            HStack(spacing: 10) {
                                Text(String(u.prefix(1)).uppercased())
                                    .font(.subheadline.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 30, height: 30)
                                    .background(Theme.gradient, in: Circle())
                                Text("@\(u)")
                            }
                        }
                        .onDelete { users.remove(atOffsets: $0) }
                        .onMove { users.move(fromOffsets: $0, toOffset: $1) }
                    } header: {
                        Text(LF("%@ araştırmacı", "\(users.count)"))
                    } footer: {
                        Text(L("HackerOne API'si ülkeye göre filtrelemeye izin vermiyor; bu akış yalnızca buraya eklediğin kullanıcıların raporlarını gösterir."))
                    }
                }
                .listRowBackground(Theme.surface)
            }
            .h1Background()
            .navigationTitle("\(Countries.flag(country)) \(Countries.name(country))")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(L("Vazgeç")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L("Kaydet")) { save(); dismiss() }.bold()
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
            .onAppear {
                users = CountryHackers.decode(raw)[country] ?? []
                if users.isEmpty { inputFocused = true }
            }
        }
    }

    private func add() {
        users.append(contentsOf: pending)
        input = ""
    }

    private func save() {
        add()
        var d = CountryHackers.decode(raw)
        d[country] = users.isEmpty ? nil : users
        raw = CountryHackers.encode(d)
    }
}
