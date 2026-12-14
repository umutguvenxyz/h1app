import SwiftUI

/// İlk açılışta gösterilen dil seçimi. Henüz dil seçilmediği için metinler seçilen dile göre anlık değişir.
struct LanguagePickerView: View {
    let onDone: (AppLanguage) -> Void
    @State private var selection: AppLanguage = .deviceDefault

    private func text(_ tr: String, _ en: String) -> String { selection == .tr ? tr : en }

    var body: some View {
        VStack(spacing: 28) {
            Spacer(minLength: 20)

            VStack(spacing: 14) {
                Image("Logo")
                    .resizable()
                    .scaledToFit()
                    .frame(width: 88, height: 88)
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .shadow(color: Theme.purple.opacity(0.5), radius: 24, y: 8)
                Text(text("Dilini seç", "Choose your language"))
                    .font(.system(size: 28, weight: .bold, design: .rounded))
                    .contentTransition(.opacity)
                Text(text("Bunu daha sonra Ayarlar'dan değiştirebilirsin.", "You can change this later in Settings."))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }

            VStack(spacing: 12) {
                ForEach(AppLanguage.allCases) { lang in
                    Button {
                        withAnimation(.snappy) { selection = lang }
                    } label: {
                        HStack(spacing: 14) {
                            Text(lang.flag).font(.system(size: 30))
                            Text(lang.nativeName).font(.headline)
                            Spacer()
                            Image(systemName: selection == lang ? "checkmark.circle.fill" : "circle")
                                .font(.title3)
                                .foregroundStyle(selection == lang ? Color.accentColor : Color.secondary)
                        }
                        .padding(.horizontal, 18)
                        .frame(height: 64)
                        .background {
                            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.ultraThinMaterial)
                            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white.opacity(0.05))
                        }
                        .overlay(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .strokeBorder(selection == lang ? Color.accentColor : Color.white.opacity(0.14),
                                              lineWidth: selection == lang ? 2 : 1)
                        )
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selection == lang ? .isSelected : [])
                }
            }
            .sensoryFeedback(.selection, trigger: selection)

            Spacer()

            Button {
                onDone(selection)
            } label: {
                Text(text("Devam", "Continue"))
                    .bold()
                    .frame(maxWidth: .infinity)
                    .frame(height: 52)
                    .foregroundStyle(.white)
                    .background(Theme.gradient, in: RoundedRectangle(cornerRadius: 14))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.bottom, 24)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(GlowBackground())
    }
}
