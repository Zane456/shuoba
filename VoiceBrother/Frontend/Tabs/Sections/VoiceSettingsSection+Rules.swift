import SwiftUI

extension VoiceSettingsSection {
    // MARK: - Replacement Rules

    private static let collapsedRuleCount = 5

    var replacementRulesGroup: some View {
        // Newest first, with the rule just saved on top wherever it is stored —
        // storage order decides which rule applies first.
        var rules = Array(configManager.replacements.reversed())
        if let index = rules.firstIndex(where: { $0.id == lastTouchedRuleId }) {
            rules.insert(rules.remove(at: index), at: 0)
        }
        let shown = rulesExpanded ? rules : Array(rules.prefix(Self.collapsedRuleCount))

        return SettingsGroup(title: "自动更正") {
            LinkButton("添加") {
                showNewRuleEditor = true
                newRuleFrom = ""
                newRuleTo = ""
            }
        } content: {
            if showNewRuleEditor {
                RuleEditor(from: $newRuleFrom, to: $newRuleTo,
                           onSave: addRule, onCancel: { showNewRuleEditor = false })
                if !rules.isEmpty { RowDivider() }
            } else if rules.isEmpty {
                Text("添加常见的识别错误，之后自动更正")
                    .font(.vbBody)
                    .foregroundColor(theme.textTertiary)
                    .padding(16)
            }

            LazyVStack(spacing: 0) {
                ForEach(Array(shown.enumerated()), id: \.element.id) { index, rule in
                    if index > 0 { RowDivider() }
                    if editingRuleId == rule.id {
                        RuleEditor(from: $editFrom, to: $editTo,
                                   onSave: { saveEdit(rule) }, onCancel: { editingRuleId = nil })
                    } else {
                        RuleRow(rule: rule) {
                            editingRuleId = rule.id
                            editFrom = rule.from
                            editTo = rule.to
                        } onDelete: {
                            removeRule(rule)
                        }
                    }
                }
            }

            if rules.count > Self.collapsedRuleCount {
                RowDivider()
                LinkButton(rulesExpanded ? "收起" : "展开全部 \(rules.count) 条") { rulesExpanded.toggle() }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
            }
        }
    }
}

private struct RuleRow: View {
    @EnvironmentObject private var theme: ThemeManager
    @State private var isHovering = false
    let rule: ReplacementRule
    let onEdit: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(rule.from).foregroundColor(theme.textSecondary)
            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundColor(theme.textTertiary)
            Text(rule.to).foregroundColor(theme.textPrimary)
            Spacer()
            HStack(spacing: 4) {
                icon("pencil", "修改", onEdit)
                icon("trash", "删除", onDelete)
            }
            .opacity(isHovering ? 1 : 0)
            .allowsHitTesting(isHovering)
        }
        .font(.vbBody)
        .padding(.horizontal, 16)
        .frame(minHeight: 38)
        .background(isHovering ? theme.rowHover : .clear)
        .contentShape(Rectangle())
        .onHover { isHovering = $0 }
        .contextMenu {
            Button("修改", action: onEdit)
            Button("删除", role: .destructive, action: onDelete)
        }
    }

    private func icon(_ name: String, _ label: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: name)
                .font(.system(size: 12))
                .foregroundColor(theme.textSecondary)
                .frame(width: 26, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressStyle())
        .help(label)
        .accessibilityLabel(label)
    }
}

private struct RuleEditor: View {
    @EnvironmentObject private var theme: ThemeManager
    @Binding var from: String
    @Binding var to: String
    let onSave: () -> Void
    let onCancel: () -> Void

    private var isIncomplete: Bool {
        from.trimmingCharacters(in: .whitespaces).isEmpty || to.trimmingCharacters(in: .whitespaces).isEmpty
    }

    var body: some View {
        HStack(spacing: 10) {
            TextField("识别结果", text: $from).fieldStyle()
            Image(systemName: "arrow.right").font(.system(size: 10)).foregroundColor(theme.textTertiary)
            TextField("更正为", text: $to).fieldStyle().onSubmit(onSave)
            LinkButton("保存", action: onSave).disabled(isIncomplete)
            LinkButton("取消", action: onCancel)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }
}
