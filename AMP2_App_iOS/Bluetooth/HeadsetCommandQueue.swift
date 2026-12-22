import Foundation
import Observation

// MARK: - Deferred

/// A single-assignment result that can be awaited before or after it's set.
/// Main-actor isolated, so the check-then-store in `value` can't race `resolve`.
@MainActor
final class Deferred<Value: Sendable> {
    private var result: Result<Value, Error>?
    private var continuation: CheckedContinuation<Value, Error>?

    /// First call wins; later calls (e.g. a real reply after a cancel) are ignored.
    func resolve(_ newResult: Result<Value, Error>) {
        guard result == nil else { return }
        result = newResult
        if let continuation {
            self.continuation = nil
            continuation.resume(with: newResult)
        }
    }

    var value: Value {
        get async throws {
            if let result { return try result.get() }
            return try await withCheckedThrowingContinuation { continuation = $0 }
        }
    }
}

// MARK: - Queue

@MainActor
@Observable
final class HeadsetCommandQueue {

    /// Keeps the headset's buffer from overrunning.
    static let interPacketDelay: Duration = .milliseconds(200)

    // MARK: Observable State

    /// Diagnostics only.
    private(set) var pendingCount = 0
    private(set) var isBusy = false

    var connectionState: HeadsetConnectionState { transport.connectionState }

    // MARK: Private State

    private struct QueuedCommand {
        let id: UUID
        let packet: Data
        let timeout: Duration
        let priority: CommandPriority
        let accepts: @Sendable (Data) -> Bool
        let deferred: Deferred<Data>
    }

    private let transport: any HeadsetTransport

    private var pending: [QueuedCommand] = [] {
        didSet { pendingCount = pending.count }
    }
    private var inFlight: QueuedCommand? {
        didSet { isBusy = inFlight != nil }
    }

    private var exchangeContinuation: CheckedContinuation<Void, Never>?
    private var responseTimeoutTask: Task<Void, Never>?
    private var processorTask: Task<Void, Never>?
    private var wakeUp: AsyncStream<Void>.Continuation?

    private var connectionObservers: [UUID: (HeadsetConnectionState) -> Void] = [:]

    /// Packets that no in-flight command claimed. Status pushes, button events, etc.
    var onUnsolicitedPacket: ((Data) -> Void)?

    // MARK: Init

    init(transport: any HeadsetTransport) {
        self.transport = transport

        transport.onPacketReceived = { [weak self] data in
            self?.receive(data)
        }
        transport.onConnectionStateChanged = { [weak self] state in
            guard let self else { return }
            if !state.isConnected {
                // Don't leave any caller suspended across a drop.
                failAll(HeadsetError.notConnected)
            }
            for observer in connectionObservers.values { observer(state) }
        }
        startProcessor()
    }

    isolated deinit {
        processorTask?.cancel()
        responseTimeoutTask?.cancel()
    }

    // MARK: - Public API

    /// Sends `command` when its turn comes and returns the decoded reply.
    /// Cancelling the calling task removes the command from the queue if it hasn't
    /// been sent; if it has, the caller stops waiting but the slot stays occupied
    /// until the reply or timeout so the reply can't be credited to the next command.
    func perform<C: HeadsetCommand>(_ command: C) async throws -> C.Response {
        let task = submit(command)
        return try await withTaskCancellationHandler {
            try await task.value
        } onCancel: {
            task.cancel()
        }
    }

    /// Enqueues synchronously (so call order is send order) and returns a handle.
    @discardableResult
    func submit<C: HeadsetCommand>(_ command: C) -> Task<C.Response, Error> {
        let entry = QueuedCommand(
            id: UUID(),
            packet: command.packet,
            timeout: command.timeout,
            priority: command.priority,
            accepts: { command.accepts($0) },
            deferred: Deferred()
        )
        enqueue(entry)

        let id = entry.id
        let deferred = entry.deferred
        return Task { @MainActor [weak self] in
            let data = try await withTaskCancellationHandler {
                try await deferred.value
            } onCancel: {
                Task { @MainActor in self?.cancel(id: id) }
            }
            return try command.parse(data)
        }
    }

    /// Fan-out for features that need to react to connect/disconnect.
    @discardableResult
    func addConnectionObserver(_ handler: @escaping (HeadsetConnectionState) -> Void) -> UUID {
        let id = UUID()
        connectionObservers[id] = handler
        return id
    }

    func removeConnectionObserver(_ id: UUID) {
        connectionObservers[id] = nil
    }

    // MARK: - Queue Management

    /// Stable insert: after the last entry of equal or higher priority.
    private func enqueue(_ entry: QueuedCommand) {
        let index = pending.lastIndex { $0.priority >= entry.priority }.map { $0 + 1 } ?? 0
        pending.insert(entry, at: index)
        wakeUp?.yield()
    }

    private func dequeueNext() -> QueuedCommand? {
        pending.isEmpty ? nil : pending.removeFirst()
    }

    private func cancel(id: UUID) {
        if let index = pending.firstIndex(where: { $0.id == id }) {
            pending.remove(at: index).deferred.resolve(.failure(CancellationError()))
            return
        }
        // Already sent: release the caller, keep the slot. See `perform`.
        if let inFlight, inFlight.id == id {
            inFlight.deferred.resolve(.failure(CancellationError()))
        }
    }

    private func failAll(_ error: Error) {
        finishInFlight(.failure(error))
        let dropped = pending
        pending.removeAll()
        dropped.forEach { $0.deferred.resolve(.failure(error)) }
    }

    // MARK: - Processor

    private func startProcessor() {
        let (stream, continuation) = AsyncStream<Void>.makeStream()
        wakeUp = continuation

        processorTask = Task { [weak self] in
            for await _ in stream {
                // Drain everything queued; each exchange completes before the next starts.
                while let next = self?.dequeueNext() {
                    await self?.exchange(next)
                    try? await Task.sleep(for: Self.interPacketDelay)
                }
            }
        }
    }

    private func exchange(_ entry: QueuedCommand) async {
        guard transport.connectionState.isConnected else {
            entry.deferred.resolve(.failure(HeadsetError.notConnected))
            return
        }

        inFlight = entry

        do {
            try transport.send(entry.packet)
        } catch {
            inFlight = nil
            entry.deferred.resolve(.failure(error))
            return
        }

        await withCheckedContinuation { continuation in
            exchangeContinuation = continuation
            responseTimeoutTask = Task { [weak self] in
                try? await Task.sleep(for: entry.timeout)
                guard !Task.isCancelled else { return }
                // Abandon so a late reply isn't credited to the next command.
                self?.finishInFlight(.failure(HeadsetError.responseTimeout))
            }
        }
    }

    // MARK: - Inbound

    private func receive(_ data: Data) {
        if let inFlight, inFlight.accepts(data) {
            finishInFlight(.success(data))
            return
        }
        onUnsolicitedPacket?(data)
    }

    private func finishInFlight(_ result: Result<Data, Error>) {
        responseTimeoutTask?.cancel()
        responseTimeoutTask = nil

        guard let entry = inFlight else { return }
        inFlight = nil
        entry.deferred.resolve(result)

        exchangeContinuation?.resume()
        exchangeContinuation = nil
    }
}
