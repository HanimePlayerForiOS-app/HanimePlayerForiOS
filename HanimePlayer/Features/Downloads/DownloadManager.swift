import Foundation
import SwiftData

@MainActor
@Observable
final class DownloadManager: NSObject {
    static let shared = DownloadManager()

    private var backgroundSession: URLSession!
    // nonisolated(unsafe): accessed from URLSession delegate callbacks on background threads.
    nonisolated(unsafe) private var taskMap: [Int: String] = [:]
    nonisolated(unsafe) private var taskDestinationMap: [Int: String] = [:]
    nonisolated(unsafe) private var lastProgressTime: [String: Date] = [:]
    var modelContext: ModelContext?

    override init() {
        super.init()
        let config = URLSessionConfiguration.background(withIdentifier: downloadBackgroundSessionID)
        config.httpCookieAcceptPolicy = .never
        config.httpShouldSetCookies = false
        backgroundSession = URLSession(configuration: config, delegate: self, delegateQueue: nil)
    }

    func startDownload(
        videoCode: String,
        title: String,
        coverUrl: String,
        videoUrl: String,
        quality: String,
        fileExtension: String
    ) async throws {
        let destURL = destinationURL(videoCode: videoCode, title: title, quality: quality, fileExtension: fileExtension)
        try FileManager.default.createDirectory(at: destURL.deletingLastPathComponent(), withIntermediateDirectories: true)

        let record = DownloadRecord(
            videoCode: videoCode, quality: quality, title: title, coverUrl: coverUrl,
            videoLocalPath: destURL.path, videoUrl: videoUrl
        )
        record.state = .queued
        modelContext?.insert(record)

        var request = URLRequest(url: URL(string: videoUrl)!)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let task = backgroundSession.downloadTask(with: request)
        bind(task, videoCode: videoCode, destinationPath: destURL.path)
        record.state = .downloading
        task.resume()
    }

    func pause(videoCode: String) {
        for (id, code) in taskMap where code == videoCode {
            backgroundSession.getAllTasks { tasks in
                (tasks.first(where: { $0.taskIdentifier == id }) as? URLSessionDownloadTask)?.cancel(byProducingResumeData: { data in
                    Task { @MainActor in
                        self.updateRecord(videoCode: videoCode) {
                            $0.resumeData = data
                            $0.state = .paused
                        }
                        self.taskMap.removeValue(forKey: id)
                        self.taskDestinationMap.removeValue(forKey: id)
                    }
                })
            }
            return
        }
    }

    func resume(videoCode: String) {
        guard let context = modelContext else { return }
        let descriptor = FetchDescriptor<DownloadRecord>(
            predicate: #Predicate { $0.videoCode == videoCode }
        )
        guard let record = try? context.fetch(descriptor).first else { return }
        let task: URLSessionDownloadTask
        if let data = record.resumeData {
            task = backgroundSession.downloadTask(withResumeData: data)
        } else {
            var request = URLRequest(url: URL(string: record.videoUrl)!)
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
            task = backgroundSession.downloadTask(with: request)
        }
        bind(task, videoCode: videoCode, destinationPath: record.videoLocalPath)
        record.state = .downloading
        record.resumeData = nil
        task.resume()
    }

    func delete(videoCode: String) {
        pause(videoCode: videoCode)
        updateRecord(videoCode: videoCode) { record in
            let path = record.videoLocalPath
            try? FileManager.default.removeItem(atPath: path)
            self.modelContext?.delete(record)
        }
    }

    func handleBackgroundEvents() {
        backgroundSession.getAllTasks { _ in }
    }

    private func destinationURL(videoCode: String, title: String, quality: String, fileExtension: String) -> URL {
        let sanitized = title.replacing(/[*\/:<>?\\|\x00-\x1F]/, with: { _ in "_" })
        let ext = fileExtension.isEmpty ? "mp4" : fileExtension
        let filename = "\(sanitized)_\(quality).\(ext)"
        return FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("HanimeDownloads")
            .appendingPathComponent(videoCode)
            .appendingPathComponent(filename)
    }

    private func updateRecord(videoCode: String, update: (DownloadRecord) -> Void) {
        guard let context = modelContext else { return }
        let descriptor = FetchDescriptor<DownloadRecord>(
            predicate: #Predicate { $0.videoCode == videoCode }
        )
        if let record = try? context.fetch(descriptor).first {
            update(record)
        }
    }

    private func bind(_ task: URLSessionDownloadTask, videoCode: String, destinationPath: String) {
        taskMap[task.taskIdentifier] = videoCode
        taskDestinationMap[task.taskIdentifier] = destinationPath
        task.taskDescription = "\(videoCode)\t\(destinationPath)"
    }
}

extension DownloadManager: URLSessionDownloadDelegate {
    nonisolated private func taskInfo(for task: URLSessionTask) -> (videoCode: String, destinationPath: String?)? {
        if let videoCode = taskMap[task.taskIdentifier] {
            return (videoCode, taskDestinationMap[task.taskIdentifier])
        }

        guard let description = task.taskDescription else { return nil }
        let parts = description.split(separator: "\t", maxSplits: 1, omittingEmptySubsequences: false)
        guard let videoCode = parts.first, !videoCode.isEmpty else { return nil }
        let destinationPath = parts.count > 1 ? String(parts[1]) : nil
        return (String(videoCode), destinationPath)
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard let videoCode = taskInfo(for: downloadTask)?.videoCode else { return }
        let now = Date()
        // Throttle progress updates to 500ms
        if let last = lastProgressTime[videoCode], now.timeIntervalSince(last) < downloadProgressInterval { return }
        lastProgressTime[videoCode] = now
        Task { @MainActor in
            self.updateRecord(videoCode: videoCode) {
                $0.downloadedBytes = totalBytesWritten
                $0.totalBytes = totalBytesExpectedToWrite
            }
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let info = taskInfo(for: downloadTask), let destinationPath = info.destinationPath else { return }
        let destinationURL = URL(fileURLWithPath: destinationPath)
        let fileSize: Int64

        do {
            try FileManager.default.createDirectory(
                at: destinationURL.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            if FileManager.default.fileExists(atPath: destinationURL.path) {
                try FileManager.default.removeItem(at: destinationURL)
            }
            try FileManager.default.moveItem(at: location, to: destinationURL)
            let attrs = try FileManager.default.attributesOfItem(atPath: destinationURL.path)
            fileSize = attrs[.size] as? Int64 ?? 0
        } catch {
            Task { @MainActor in
                self.updateRecord(videoCode: info.videoCode) { $0.state = .error }
                self.taskMap.removeValue(forKey: downloadTask.taskIdentifier)
                self.taskDestinationMap.removeValue(forKey: downloadTask.taskIdentifier)
            }
            return
        }

        Task { @MainActor in
            self.updateRecord(videoCode: info.videoCode) { record in
                record.downloadedBytes = fileSize
                record.totalBytes = max(record.totalBytes, fileSize)
                record.state = .finished
            }
            self.taskMap.removeValue(forKey: downloadTask.taskIdentifier)
            self.taskDestinationMap.removeValue(forKey: downloadTask.taskIdentifier)
        }
    }

    nonisolated func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didCompleteWithError error: Error?
    ) {
        guard let error, let videoCode = taskInfo(for: task)?.videoCode else { return }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled {
            return
        }
        Task { @MainActor in
            self.updateRecord(videoCode: videoCode) { $0.state = .error }
            self.taskMap.removeValue(forKey: task.taskIdentifier)
            self.taskDestinationMap.removeValue(forKey: task.taskIdentifier)
        }
    }
}
