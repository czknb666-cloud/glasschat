import Foundation
import Combine
import QuartzCore

#if canImport(UIKit)
import UIKit
#endif

// MARK: - 下载协调器（多源自动切换）

final class ModelDownloader: NSObject, URLSessionDownloadDelegate {
    private enum Phase { case running, done, cancelled, failed }

    let modelID: String
    let destination: URL
    private let sources: [DownloadSource]
    private var index = 0
    private var session: URLSession!
    private var task: URLSessionDownloadTask?
    private var phase: Phase = .running
    private var log: [String] = []
    private var smoothing: Double = 0
    private var lastSample: (time: TimeInterval, bytes: Int64) = (0, 0)

    /// progress 0...1, received, total, bytesPerSecond
    var onProgress: ((Double, Int64, Int64, Double) -> Void)?
    var onSourceChange: ((DownloadHost) -> Void)?
    var onFinish: ((Result<Void, Error>, [String]) -> Void)?

    init(modelID: String, destination: URL, sources: [DownloadSource]) {
        self.modelID = modelID
        self.destination = destination
        self.sources = sources
        super.init()
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 40
        cfg.timeoutIntervalForResource = 60 * 60 * 3
        // 关键：不要 wait-for-connectivity，否则连不通时永远 0% 不出错
        cfg.waitsForConnectivity = false
        cfg.allowsExpensiveNetworkAccess = true
        cfg.allowsConstrainedNetworkAccess = true
        cfg.httpMaximumConnectionsPerHost = 2
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        session = URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }

    func start() {
        guard index < sources.count else {
            finish(.failure(EngineError.unavailable("没有可用的下载源")))
            return
        }
        onSourceChange?(sources[index].host)
        var req = URLRequest(url: sources[index].url)
        req.setValue("GlassChat/1.0 (iOS)", forHTTPHeaderField: "User-Agent")
        let t = session.downloadTask(with: req)
        task = t
        lastSample = (CACurrentMediaTime(), 0)
        t.resume()
    }

    func cancel() {
        guard phase == .running else { return }
        phase = .cancelled
        task?.cancel()
        session.invalidateAndCancel()
        finish(.failure(CancellationError()))
    }

    // MARK: 内部

    private func finish(_ result: Result<Void, Error>) {
        let cb = onFinish
        let lines = log
        onFinish = nil
        DispatchQueue.main.async { cb?(result, lines) }
    }

    private func hostLabel(_ i: Int) -> String {
        i < sources.count ? sources[i].host.label : "?"
    }

    private func short(_ error: Error) -> String {
        let ns = error as NSError
        switch ns.code {
        case NSURLErrorTimedOut: return "超时"
        case NSURLErrorCannotFindHost: return "域名解析失败"
        case NSURLErrorCannotConnectToHost: return "连不上服务器"
        case NSURLErrorNetworkConnectionLost: return "连接中断"
        case NSURLErrorNotConnectedToInternet: return "设备没网"
        case NSURLErrorSecureConnectionFailed: return "TLS 握手失败"
        case NSURLErrorCancelled: return "已取消"
        case NSURLErrorHTTPTooManyRedirects: return "重定向过多"
        default: return ns.localizedDescription
        }
    }

    // MARK: delegate

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard phase == .running else { return }
        let expected = totalBytesExpectedToWrite > 0
            ? totalBytesExpectedToWrite
            : Int64(downloadTask.countOfBytesExpectedToReceive)
        let progress = expected > 0 ? min(1, Double(totalBytesWritten) / Double(expected)) : 0

        let now = CACurrentMediaTime()
        let dt = now - lastSample.time
        if dt > 0.45 {
            let delta = Double(totalBytesWritten - lastSample.bytes)
            let inst = delta / dt
            smoothing = smoothing > 0 ? smoothing * 0.65 + inst * 0.35 : inst
            lastSample = (now, totalBytesWritten)
        }

        let cb = onProgress
        let sp = smoothing
        DispatchQueue.main.async { cb?(progress, totalBytesWritten, expected, sp) }
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask, didFinishDownloadingTo location: URL) {
        guard phase == .running else { return }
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

            var values = URLResourceValues()
            values.isExcludedFromBackup = true
            var mutable = destination
            try? mutable.setResourceValues(values)

            phase = .done
            log.append("\(hostLabel(index))：完成")
            session.finishTasksAndInvalidate()
            finish(.success(()))
        } catch {
            phase = .failed
            log.append("\(hostLabel(index))：写入失败 \(error.localizedDescription)")
            session.finishTasksAndInvalidate()
            finish(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        guard phase == .running else { return }
        guard let error else { return }   // 成功走 didFinishDownloadingTo

        let ns = error as NSError
        if ns.code == NSURLErrorCancelled {
            phase = .cancelled
            finish(.failure(CancellationError()))
            return
        }

        log.append("\(hostLabel(index))：\(short(error))")

        // 自动换下一个源
        if index + 1 < sources.count {
            index += 1
            smoothing = 0
            lastSample = (CACurrentMediaTime(), 0)
            let cb = onSourceChange
            let host = sources[index].host
            DispatchQueue.main.async { cb?(host) }
            start()
            return
        }

        phase = .failed
        session.finishTasksAndInvalidate()
        finish(.failure(error))
    }
}

// MARK: - 源探测

struct SourceProbe: Equatable {
    enum State: Equatable { case idle, probing, ok, failed }
    var state: State = .idle
    var milliseconds: Int?
    var detail: String = ""

    var ok: Bool { state == .ok }
}

// MARK: - 模型库

@MainActor
final class ModelLibrary: ObservableObject {
    static let shared = ModelLibrary()

    @Published private(set) var progress: [String: Double] = [:]
    @Published private(set) var speed: [String: Double] = [:]
    @Published private(set) var received: [String: Int64] = [:]
    @Published private(set) var total: [String: Int64] = [:]
    @Published private(set) var active: Set<String> = []
    @Published private(set) var currentHost: [String: DownloadHost] = [:]
    @Published private(set) var failures: [String: String] = [:]
    @Published private(set) var logs: [String: [String]] = [:]
    @Published private(set) var installed: Set<String> = []
    @Published private(set) var diskUsage: Int64 = 0
    @Published private(set) var probes: [DownloadHost: SourceProbe] = [:]

    @Published var preference: DownloadPreference {
        didSet {
            UserDefaults.standard.set(preference.rawValue, forKey: "download.preference")
        }
    }

    private var downloaders: [String: ModelDownloader] = [:]

    init() {
        let raw = UserDefaults.standard.string(forKey: "download.preference") ?? ""
        preference = DownloadPreference(rawValue: raw) ?? .auto
        refreshInstalled()
    }

    // MARK: 磁盘

    func url(for model: LocalModel) -> URL {
        LocalModelFile.url(for: model)
    }

    func refreshInstalled() {
        var found = Set<String>()
        var totalBytes: Int64 = 0
        let fm = FileManager.default
        for model in LocalModelCatalog.all {
            let u = url(for: model)
            if let attrs = try? fm.attributesOfItem(atPath: u.path),
               let size = (attrs[.size] as? NSNumber)?.int64Value, size > 1_000_000 {
                found.insert(model.id)
                if !model.isBundled { totalBytes += size }
            }
        }
        installed = found
        diskUsage = totalBytes
    }

    func isInstalled(_ model: LocalModel) -> Bool { installed.contains(model.id) }
    func isActive(_ model: LocalModel) -> Bool { active.contains(model.id) }

    func sizeOnDisk(of model: LocalModel) -> Int64 {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url(for: model).path)
        return (attrs?[.size] as? NSNumber)?.int64Value ?? 0
    }

    func delete(_ model: LocalModel) {
        guard !model.isBundled else { return }   // 内置的删不掉
        cancel(model)
        try? FileManager.default.removeItem(at: url(for: model))
        failures[model.id] = nil
        logs[model.id] = nil
        refreshInstalled()
    }

    // MARK: 剩余时间

    func etaText(for model: LocalModel) -> String {
        let sp = speed[model.id] ?? 0
        let totalBytes = total[model.id] ?? model.approxBytes
        let got = received[model.id] ?? 0
        guard sp > 1024, totalBytes > got else { return "" }
        let seconds = Double(totalBytes - got) / sp
        if seconds < 60 { return "剩 \(Int(seconds)) 秒" }
        if seconds < 3600 { return "剩 \(Int(seconds / 60)) 分" }
        return "剩 \(Int(seconds / 3600)) 小时"
    }

    // MARK: 下载

    func download(_ model: LocalModel) {
        guard !active.contains(model.id), !isInstalled(model) else { return }
        failures[model.id] = nil
        logs[model.id] = []
        progress[model.id] = 0
        speed[model.id] = 0
        received[model.id] = 0
        total[model.id] = model.approxBytes
        active.insert(model.id)

        let sources = model.sources(preference: preference)
        let downloader = ModelDownloader(modelID: model.id, destination: url(for: model), sources: sources)

        downloader.onProgress = { [weak self] value, got, expected, bps in
            guard let self else { return }
            self.progress[model.id] = value
            self.received[model.id] = got
            if expected > 0 { self.total[model.id] = expected }
            self.speed[model.id] = bps
        }
        downloader.onSourceChange = { [weak self] host in
            self?.currentHost[model.id] = host
        }
        downloader.onFinish = { [weak self] result, lines in
            guard let self else { return }
            self.logs[model.id] = lines
            self.active.remove(model.id)
            self.downloaders[model.id] = nil
            self.speed[model.id] = 0
            switch result {
            case .success:
                self.progress[model.id] = 1
                self.refreshInstalled()
                Haptics.success()
            case .failure(let error):
                self.progress[model.id] = 0
                self.received[model.id] = 0
                let ns = error as NSError
                if ns.code == NSURLErrorCancelled || error is CancellationError {
                    return
                }
                let tried = sources.map { $0.host.label }.joined(separator: " / ")
                let prefix = sources.count > 1 ? "两个源都没成功（\(tried)）" : "下载失败（\(tried)）"
                self.failures[model.id] = "\(prefix)：\(Self.human(error))"
                Haptics.warning()
            }
        }

        downloaders[model.id] = downloader
        downloader.start()
    }

    func cancel(_ model: LocalModel) {
        guard let d = downloaders[model.id] else { return }
        d.cancel()
        downloaders[model.id] = nil
        active.remove(model.id)
        progress[model.id] = 0
        speed[model.id] = 0
        received[model.id] = 0
    }

    static func human(_ error: Error) -> String {
        let ns = error as NSError
        switch ns.code {
        case NSURLErrorNotConnectedToInternet: return "设备没网"
        case NSURLErrorTimedOut: return "连接超时"
        case NSURLErrorCannotFindHost: return "域名解析失败（DNS 被污染）"
        case NSURLErrorCannotConnectToHost: return "连不上服务器"
        case NSURLErrorNetworkConnectionLost: return "连接中断"
        case NSURLErrorSecureConnectionFailed: return "TLS 握手失败"
        case 404: return "文件不存在（链接失效）"
        case 403: return "被服务器拒绝"
        default: return "\(ns.localizedDescription) (code \(ns.code))"
        }
    }

    // MARK: 源探测

    func probeAll() {
        let sample = LocalModelCatalog.all[LocalModelCatalog.all.count - 1]
        for host in DownloadHost.allCases {
            probes[host] = SourceProbe(state: .probing, milliseconds: nil, detail: "测速中…")
            Task { [weak self] in
                let result = await ModelLibrary.probe(host: host, model: sample)
                self?.probes[host] = result
            }
        }
    }

    private static func probe(host: DownloadHost, model: LocalModel) async -> SourceProbe {
        guard let source = model.sources(preference: .auto).first(where: { $0.host == host }) else {
            return SourceProbe(state: .failed, milliseconds: nil, detail: "无地址")
        }
        var req = URLRequest(url: source.url)
        req.setValue("bytes=0-65535", forHTTPHeaderField: "Range")
        req.timeoutInterval = 20
        let start = CACurrentMediaTime()
        do {
            let (data, response) = try await URLSession.shared.data(for: req)
            let ms = Int((CACurrentMediaTime() - start) * 1000)
            guard let http = response as? HTTPURLResponse else {
                return SourceProbe(state: .failed, milliseconds: ms, detail: "无响应")
            }
            guard http.statusCode == 200 || http.statusCode == 206 else {
                return SourceProbe(state: .failed, milliseconds: ms, detail: "HTTP \(http.statusCode)")
            }
            let khs = Double(data.count) / 1024.0 / max(0.001, Double(ms) / 1000.0)
            return SourceProbe(state: .ok, milliseconds: ms, detail: "\(Int(khs)) KB/s")
        } catch {
            let ms = Int((CACurrentMediaTime() - start) * 1000)
            return SourceProbe(state: .failed, milliseconds: ms, detail: human(error))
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
