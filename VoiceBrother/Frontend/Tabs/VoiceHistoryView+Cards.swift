import SwiftUI

extension VoiceHistoryView {
    @ViewBuilder
    func dateSectionView(_ group: DateGroup, records: [TranscriptionRecord]) -> some View {
        HStack {
            Text(group.title)
                .font(.vbSong(15, bold: true))
                .foregroundColor(theme.textPrimary)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            // Clears the whole period, not just the matches — so not while searching.
            if searchText.isEmpty {
                Button("清空") {
                    pendingClearGroup = group
                    showClearConfirm = true
                }
                .buttonStyle(PressStyle())
                .font(.vbCaption)
                .foregroundColor(theme.textTertiary)
                .help("清空「\(group.title)」的全部记录")
            }
        }
        .padding(.top, 24)
        .padding(.bottom, 10)

        ForEach(Array(records.enumerated()), id: \.element.id) { index, record in
            recordRow(record, showDate: group == .thisWeek || group == .earlier)
                .modifier(ListCardBackground(isFirst: index == 0, isLast: index == records.count - 1))
        }
    }

    @ViewBuilder
    private func recordRow(_ record: TranscriptionRecord, showDate: Bool) -> some View {
        if editingId == record.id {
            editor(record)
        } else {
            RecordRow(
                text: record.text,
                time: record.timestamp.formatted(showDate
                    ? .dateTime.month().day().hour().minute()
                    : .dateTime.hour().minute()),
                detail: "时长 \(formatDuration(record.duration))，\(record.text.count) 字",
                onEdit: {
                    editText = record.text
                    editingId = record.id
                },
                onDelete: { delete(record) }
            )
        }
    }

    private func editor(_ record: TranscriptionRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            TextEditor(text: $editText)
                .font(.vbBody)
                .foregroundColor(theme.textPrimary)
                .scrollContentBackground(.hidden)
                .frame(minHeight: 64)
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(theme.inputBackground))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).stroke(theme.accent, lineWidth: 1))
            HStack(spacing: 14) {
                Text("保存后，相同错误将自动更正")
                    .font(.vbCaption)
                    .foregroundColor(theme.textTertiary)
                Spacer()
                LinkButton("取消") { editingId = nil }.keyboardShortcut(.cancelAction)
                LinkButton("保存") { saveEdit(record) }.keyboardShortcut(.return, modifiers: .command)
            }
        }
        .padding(16)
    }

    @ViewBuilder var emptyState: some View {
        if searchText.isEmpty {
            EmptyHint(icon: "waveform", title: "暂无记录", detail: "听写内容将保存在此处")
        } else {
            EmptyHint(icon: "magnifyingglass", title: "未找到「\(searchText)」")
        }
    }
}
