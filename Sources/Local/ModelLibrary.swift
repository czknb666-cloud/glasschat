import Foundation
import Combine
import QuartzCore

#if canImport(UIKit)
import UIKit
#endif

// MARK: - 下载协调器（URLSession 后台线程，进度回主线程）

final class ModelDownloader: NSObject, URLSessionDownloadDelegate {
    enum State { case running, finished, failed, cancelled }

    let modelID: String
    let destination: URL
    var onProgress: ((Double, Double) -> Void)?  // progress 0...1, bytesPerSecond
    var onFinish: ((Result<Void, Error>) -> Void)?

    private var session: URLSession!
    private var task: URLSessionDownloadTask?
    private var state: State = .running
    private var lastSample: (time: TimeInterval, bytes: Int64) = (0, 0)
    private var smoothing: Double = 0

    init(modelID: String, destination: URL) {
        self.modelID = modelID
        self.destination = destination
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 60
        cfg.timeoutIntervalForResource = 60 * 60 * 3
        cfg.waitsForConnectivity = true
        cfg.allowsExpensiveNetworkAccess = true
        cfg.httpMaximumConnectionsPerHost = 2
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func start(url: URL) {
        var req = URLRequest(url: url)
        req.setValue("GlassChat/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let t = session.downloadTask(with: req)
        task = t
        lastSample = (CACurrentMediaTime(), 0)
        t.resume()
    }

    func cancel() {
        guard state == .running else { return }
        state = .cancelled
        task?.cancel()
        session.invalidateAndCancel()
    }

    // MARK: delegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard state == .running else { return }
        let expected = totalBytesExpectedToWrite > 0
            ? totalBytesExpectedToWrite
            : Int64(downloadTask.countOfBytesExpectedToReceive)
        let progress = expected > 0 ? min(1, Double(totalBytesWritten) / Double(expected)) : 0

        let now = CACurrentMediaTime()
        let dt = now - lastSample.time
        var speed = smoothing
        if dt > 0.4 {
            let delta = Double(totalBytesWritten - lastSample.bytes)
            speed = delta / dt
            smoothing = smoothing > 0 ? smoothing * 0.6 + speed * 0.4 : speed
            lastSample = (now, totalBytesWritten)
        }

        let p = onProgress
        let s = smoothing
        DispatchQueue.main.async { p?(progress, s) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard state == .running else { return }
        state = .finished
        do {
            let fm = FileManager.default
            let dir = destination.deletingLastPathComponent()
            if !fm.fileExists(atPath: dir.path) {
                try fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
            if fm.fileExists(atPath: destination.path) {
                try fm.removeItem(at: destination)
            }
            try fm.moveItem(at: location, to: destination)
            // 大文件写盘不参与 iCloud 备份，避免占满用户云空间
            var resourceValues = URLResourceValues()
            resourceValues.isExcludedFromBackup = true
            var mutable = destination
            try? mutable.setResourceValues(resourceValues)

            let cb = onFinish
            DispatchQueue.main.async { cb?(.success(())) }
        } catch {
            state = .failed
            let cb = onFinish
            DispatchQueue.main.async { cb?(.failure(error)) }
        }
        session.finishTasksAndInvalidate()
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard state == .running else { return }
        guard let error else {
            // 正常情况走 didFinishDownloadingTo；这里只兜底
            return
        }
        state = .failed
        let cb = onFinish
        DispatchQueue.main.async { cb?(.failure(error)) }
    }
}

// MARK: - 模型库（下载状态 + 磁盘管理）

@MainActor
final class ModelLibrary: ObservableObject {
    /// 全局单例：对话页和模型页看到同一份下载状态
    static let shared = ModelLibrary()

    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var speed: [String: Double] = [:]
    @Published private(set) var active: Set<String> = []
    @Published private(set) var failures: [String: String] = [:]
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var diskUsage: Int64 = 0

    private var downloaders: [String: ModelDownloader] = [:]

    init() {
        refreshInstalled()
    }

    // MARK: 磁盘

    func url(for model: LocalModel) -> URL {
        AppPaths.models.appendingPathComponent(model.fileName)
    }

    func refreshInstalled() {
        var found = Set<String>()
        var total: Int64 = 0
        let fm = FileManager.default
        for model in LocalModelCatalog.all {
            let u = url(for: model)
            if let attrs = try? fm.attributesOfItem(atPath: u.path),
               let size = (attrs[.size] as? NSNumber)?.int64Value, size > 1_000_000 {
                found.insert(model.id)
                total += size
            }
        }
        installed = found
        diskUsage = total
    }

    func isInstalled(_ model: LocalModel) -> Bool { installed.contains(model.id) }
    func isActive(_ model: LocalModel) -> Bool { active.contains(model.id) }

    func sizeOnDisk(of model: LocalModel) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url(for: model).path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    func delete(_ model: LocalModel) {
        cancel(model)
        try? FileManager.default.removeItem(at: url(for: model))
        refreshInstalled()
    }

    // MARK: 下载

    func download(_ model: LocalModel) {
        guard !active.contains(model.id), !isInstalled(model) else { return }
        failures[model.id] = nil
        active.insert(model.id)
        progress[model.id] = 0
        speed[model.id] = 0

        let downloader = ModelDownloader(modelID: model.id, destination: url(for: model))
        downloader.onProgress = { [weak self] value, bps in
            guard let self else { return }
            self.progress[model.id] = value
            self.speed[model.id] = bps
        }
        downloader.onFinish = { [weak self] result in
            guard let self else { return }
            self.active.remove(model.id)
            self.downloaders[model.id] = nil
            switch result {
            case .success:
                self.progress[model.id] = 1
                self.refreshInstalled()
                Haptics.success()
            case .failure(let error):
                let ns = error as NSError
                if ns.code == NSURLErrorCancelled {
                    self.progress[model.id] = 0
                } else {
                    self.failures[model.id] = Self.friendly(error)
                }
                self.progress[model.id] = 0
            }
            self.speed[model.id] = 0
        }
        downloaders[model.id] = downloader
        downloader.start(url: model.downloadURL)
    }

    func cancel(_ model: LocalModel) {
        guard let d = downloaders[model.id] else { return }
        d.cancel()
        downloaders[model.id] = nil
        active.remove(model.id)
        progress[model.id] = 0
        speed[model.id] = 0
    }

    private static func friendly(_ error: Error) -> String {
        let ns = error as NSError
        switch ns.code {
        case NSURLErrorNotConnectedToInternet: return "网络没连上"
        case NSURLErrorTimedOut: return "超时了，换个网络再试"
        case NSURLErrorCannotFindHost, NSURLErrorCannotConnectToHost:
            return "连不上下载服务器（可能需要科学上网）"
        case NSURLErrorNetworkConnectionLost: return "连接中断，重试即可"
        default: return ns.localizedDescription
        }
    }
}

// MARK: - 轻量触感

enum Haptics {
    static func tap() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func success() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
    }

    static func warning() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }
}
