import SwiftUI

struct ComingSoonView: View {
    let section: NavigationSection

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(Color.accentColor.opacity(0.12))
                    .frame(width: 84, height: 84)
                Image(systemName: section.systemImage)
                    .font(.system(size: 34))
                    .foregroundStyle(Color.accentColor)
            }

            if let phase = section.phaseBadge {
                Text("Planificado para \(phase)")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.accentColor.opacity(0.14)))
                    .foregroundStyle(Color.accentColor)
            }

            Text(section.title)
                .font(.title2.bold())

            Text(section.subtitle)
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(32)
    }
}
