import SwiftUI

extension VoiceHistoryView {
    /// Persist an edited transcription and feed the change to the self-learning
    /// correction engine. A failure in the learning engine cannot affect the
    /// history update — they are independent steps.
    ///
    /// The engine diffs the displayed text ↔ user's edit and uses `rawText` to
    /// reject polish artefacts. For pre-migration records
    /// (rawText == nil) the edit is still saved and still routed to the engine,
    /// which logs the skip — so the journal has an entry for every attempt.
    func saveEdit(_ record: TranscriptionRecord) {
        let displayed = record.text
        let newText = editText.trimmingCharacters(in: .whitespacesAndNewlines)
        editingId = nil
        guard !newText.isEmpty, newText != displayed else { return }
        Task {
            let updated = TranscriptionRecord(
                id: record.id, timestamp: record.timestamp,
                text: newText, duration: record.duration,
                rawText: record.rawText, model: record.model
            )
            await historyStore.insert(updated)

            // Pre-migration records (rawText == nil) still go to the engine —
            // it logs the skip, so the journal has an entry for every attempt.
            let result = CorrectionLearningEngine.shared.learn(
                displayedText: displayed, rawText: record.rawText ?? "", correctedText: newText
            )
            if !result.message.isEmpty {
                showToast(result.message, for: 2.6)
            }
            await loadRecords()
            await loadStatistics()
        }
    }

    func delete(_ record: TranscriptionRecord) {
        records.removeAll { $0.id == record.id }
        showToast("已删除", for: 5, undoing: record)
        Task { await historyStore.delete(id: record.id.uuidString) }
    }

    func undoDelete(_ record: TranscriptionRecord) {
        learnToast = nil
        deletedRecord = nil
        // The change notification this posts reloads the list.
        Task { await historyStore.insert(record) }
    }

    private func showToast(_ text: String, for seconds: Double, undoing record: TranscriptionRecord? = nil) {
        learnToast = text
        deletedRecord = record
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds) {
            guard learnToast == text, deletedRecord?.id == record?.id else { return }
            learnToast = nil
            deletedRecord = nil
        }
    }

    func loadRecords(fromTop: Bool = false) async {
        // Keep however many pages are already on screen.
        let limit = fromTop ? Self.pageSize : max(Self.pageSize, records.count)
        let query = searchText
        let fetched = await historyStore.fetchAll(limit: limit, matching: query)
        guard query == searchText else { return }
        records = fetched
        hasMore = fetched.count >= limit
        didLoad = true
    }

    func loadStatistics() async {
        statistics = await historyStore.getStatistics()
    }

    func loadMore() async {
        guard !isLoadingMore else { return }
        isLoadingMore = true
        defer { isLoadingMore = false }
        let query = searchText
        let page = await historyStore.fetchAll(limit: Self.pageSize, offset: records.count, matching: query)
        guard query == searchText else { return }
        let existingIds = Set(records.map(\.id))
        let newRecords = page.filter { !existingIds.contains($0.id) }
        records.append(contentsOf: newRecords)
        hasMore = page.count >= Self.pageSize
    }

    func formatDuration(_ seconds: Double) -> String {
        let s = Int(seconds)
        if s < 60 { return "\(s)秒" }
        return "\(s / 60)分\(s % 60)秒"
    }
}
