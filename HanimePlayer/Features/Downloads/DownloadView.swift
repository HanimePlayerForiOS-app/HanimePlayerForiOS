import SwiftUI
import SwiftData
import AVFoundation

struct DownloadView: View {
    @Query private var allRecords: [DownloadRecord]
    @Environment(\.modelContext) private var modelContext
    @State private var selectedTab = 0

    private var downloading: [DownloadRecord] {
        allRecords.filter { !$0.isFinished }.sorted { $0.addedDate > $1.addedDate }
    }

    private var downloaded: [DownloadRecord] {
        allRecords.filter { $0.isFinished }.sorted { $0.addedDate > $1.addedDate }
    }

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                Text("下载中").tag(0)
                Text("已下载").tag(1)
            }
            .pickerStyle(.segmented)
            .padding()

            if selectedTab == 0 {
                downloadingList
            } else {
                downloadedList
            }
        }
        .navigationTitle("下载")
        .onAppear { DownloadManager.shared.modelContext = modelContext }
    }

    private var downloadingList: some View {
        Group {
            if downloading.isEmpty {
                EmptyStateView(message: "没有正在下载的内容", systemImage: "arrow.down.circle")
            } else {
                List(downloading, id: \.videoCode) { record in
                    DownloadingRowView(record: record)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                DownloadManager.shared.delete(videoCode: record.videoCode)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                            if record.state == .downloading {
                                Button {
                                    DownloadManager.shared.pause(videoCode: record.videoCode)
                                } label: {
                                    Label("暂停", systemImage: "pause")
                                }
                                .tint(.orange)
                            } else if record.state == .paused {
                                Button {
                                    DownloadManager.shared.resume(videoCode: record.videoCode)
                                } label: {
                                    Label("继续", systemImage: "play")
                                }
                                .tint(.green)
                            }
                        }
                }
                .listStyle(.plain)
            }
        }
    }

    private var downloadedList: some View {
        Group {
            if downloaded.isEmpty {
                EmptyStateView(message: "没有已下载的内容", systemImage: "checkmark.circle")
            } else {
                List(downloaded, id: \.videoCode) { record in
                    NavigationLink(destination: localVideoView(record)) {
                        DownloadedRowView(record: record)
                    }
                    .swipeActions(edge: .trailing) {
                        Button(role: .destructive) {
                            DownloadManager.shared.delete(videoCode: record.videoCode)
                        } label: {
                            Label("删除", systemImage: "trash")
                        }
                    }
                }
                .listStyle(.plain)
            }
        }
    }

    private func localVideoView(_ record: DownloadRecord) -> some View {
        LocalVideoView(filePath: record.videoLocalPath, title: record.title)
    }
}

struct DownloadingRowView: View {
    let record: DownloadRecord

    var body: some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: record.coverUrl))
                .frame(width: 60, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.title).font(.subheadline).lineLimit(2)
                Text(record.quality).font(.caption).foregroundStyle(.secondary)
                ProgressView(value: record.progress)
                    .tint(stateColor)
                Text(stateLabel).font(.caption2).foregroundStyle(.secondary)
            }
        }
    }

    private var stateColor: Color {
        switch record.state {
        case .downloading: .accentColor
        case .paused: .orange
        case .error: .red
        default: .secondary
        }
    }

    private var stateLabel: String {
        switch record.state {
        case .queued: "排队中"
        case .downloading: "\(Int(record.progress * 100))%"
        case .paused: "已暂停"
        case .finished: "完成"
        case .error: "出错"
        }
    }
}

struct DownloadedRowView: View {
    let record: DownloadRecord

    var body: some View {
        HStack(spacing: 12) {
            CachedAsyncImage(url: URL(string: record.coverUrl))
                .frame(width: 60, height: 40)
                .clipShape(RoundedRectangle(cornerRadius: 4))
            VStack(alignment: .leading, spacing: 4) {
                Text(record.title).font(.subheadline).lineLimit(2)
                Text(record.quality).font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct LocalVideoView: View {
    let filePath: String
    let title: String
    @State private var vm = VideoViewModel()
    @State private var errorMessage: String?

    var body: some View {
        Group {
            if let errorMessage {
                ContentUnavailableView("无法播放", systemImage: "exclamationmark.triangle", description: Text(errorMessage))
            } else if let player = vm.player {
                VStack {
                    PlayerSurfaceView(player: player)
                        .aspectRatio(16/9, contentMode: .fit)
                    Spacer()
                }
            } else {
                LoadingView()
            }
        }
        .navigationTitle(title)
        .onAppear {
            let url = URL(fileURLWithPath: filePath)
            guard FileManager.default.fileExists(atPath: url.path) else {
                errorMessage = "本地视频文件不存在。"
                return
            }
            if let size = try? FileManager.default.attributesOfItem(atPath: url.path)[.size] as? Int64, size == 0 {
                errorMessage = "本地视频文件为空，请删除后重新下载。"
                return
            }
            let player = AVPlayer(url: url)
            vm.player = player
            player.play()
        }
        .onDisappear { vm.cleanup() }
    }
}
