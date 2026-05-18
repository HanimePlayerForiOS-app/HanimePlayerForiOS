import SwiftUI

struct HanimeCardView: View {
    let info: HanimeInfo
    var width: CGFloat = 160

    private var height: CGFloat { width * 56 / 100 * 1.6 }

    var body: some View {
        NavigationLink {
            VideoView(videoCode: info.videoCode)
        } label: {
            ZStack(alignment: .bottom) {
                CachedAsyncImage(url: URL(string: info.coverUrl))
                    .frame(width: width, height: height)
                    .clipped()

                LinearGradient(
                    gradient: Gradient(colors: [.clear, .black.opacity(0.7)]),
                    startPoint: .center,
                    endPoint: .bottom
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(info.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    if let duration = info.duration, !duration.isEmpty {
                        Text(duration)
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.8))
                    }
                }
                .padding(.horizontal, 6)
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: width, height: height)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Lightweight async image with disk cache

struct CachedAsyncImage: View {
    let url: URL?

    var body: some View {
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image.resizable().aspectRatio(contentMode: .fill)
            case .failure:
                Color.secondary.opacity(0.3)
                    .overlay(Image(systemName: "photo").foregroundStyle(.secondary))
            default:
                Color.secondary.opacity(0.15)
                    .overlay(ProgressView().tint(.secondary))
            }
        }
    }
}
