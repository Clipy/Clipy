//
//  SnippetMacroPicker.swift
//
//  Clipy
//  GitHub: https://github.com/clipy
//  HP: https://clipy-app.com
//
//  Created by Shunsuke Furubayashi on 2026/12/18.
//
//  Copyright © 2015-2026 Clipy Project.
//

import SwiftUI

struct SnippetMacroPicker: View {
    private typealias Group = SnippetMacroCatalog.Group<SnippetMacroCatalog.Example>

    let insert: (String) -> Void
    @State private var query = ""
    @State private var selection: Category? = .all
    @State private var numbers: [String: Int] = [:]

    private enum Category: Hashable {
        case all
        case group(String)
    }

    var body: some View {
        let matches = SnippetMacroCatalog.groups(matching: query)
        VStack(spacing: 0) {
            HStack {
                Text(.SnippetsEditor.insertMacro)
                    .font(.headline)
                Spacer()
                MacroSearchField(query: $query)
                    .frame(width: 240)
                    .onChange(of: query) {
                        selection = .all
                    }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            Divider()
            HStack(spacing: 0) {
                categories(matches)
                Divider()
                results(matches)
                    .background(Color(nsColor: .controlBackgroundColor).opacity(0.55))
            }
        }
        .frame(width: 620, height: 456)
    }

    private func categories(_ matches: [Group]) -> some View {
        List(selection: $selection) {
            Label(.SnippetsEditor.allMacros, systemImage: Symbol.squareGrid2x2.rawValue)
                .badge(matches.reduce(0) { $0 + $1.entries.count })
                .tag(Category.all)
            ForEach(SnippetMacroCatalog.Kind.allCases, id: \.self) { kind in
                let groups = matches.filter { $0.kind == kind }
                if !groups.isEmpty {
                    Section {
                        ForEach(groups) { group in
                            Label(group.title, systemImage: group.symbol.rawValue)
                                .tag(Category.group(group.id))
                        }
                    } header: {
                        Text(kind.title)
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .frame(width: 212)
        .background(.quaternary.opacity(0.35))
    }

    private func results(_ matches: [Group]) -> some View {
        let groups = matches.filter {
            guard case .group(let id) = selection else { return true }
            return $0.id == id
        }
        let firstModifier = groups.first { $0.kind == .modifier }
        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                ForEach(groups) { group in
                    section(group, hint: group.id == firstModifier?.id ? .SnippetsEditor.conversionHelp : group.hint)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .id(selection)
        .id(query)
        .overlay {
            if groups.isEmpty {
                Text(.SnippetsEditor.noMatchingMacros)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func section(_ group: Group, hint: LocalizedStringResource?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                Text(group.title)
                    .font(.title3.weight(.semibold))
                    .accessibilityAddTraits(.isHeader)
                if let hint {
                    Text(hint)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .padding(.bottom, 8)

            ForEach(group.entries) { example in
                Divider()
                row(example, kind: group.kind)
            }
        }
    }

    private func row(_ example: SnippetMacroCatalog.Example, kind: SnippetMacroCatalog.Kind) -> some View {
        let code = example.parameter.code(number: numbers[example.id])
        let token = "{{" + kind.insertionCode(code) + "}}"
        return HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(example.title)
                Text(verbatim: token)
                    .font(.system(.callout, design: .monospaced))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .contentShape(Rectangle())
            .onTapGesture { insert(token) }
            parameter(example)
            Button(.SnippetsEditor.insertMacro, systemImage: Symbol.plusCircle.rawValue) { insert(token) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(Color.accentColor)
                .accessibilityLabel(Text(example.title))
                .accessibilityValue(Text(verbatim: token))
        }
        .padding(.vertical, 9)
    }

    @ViewBuilder
    private func parameter(_ example: SnippetMacroCatalog.Example) -> some View {
        if case let .number(initial, range, _) = example.parameter {
            let value = Binding(
                get: { numbers[example.id] ?? initial },
                set: { numbers[example.id] = min(max($0, range.lowerBound), range.upperBound) }
            )
            HStack(spacing: 3) {
                TextField(example.title, value: value, format: .number.grouping(.never))
                    .multilineTextAlignment(.trailing)
                    .monospacedDigit()
                    .frame(width: 52)
                Stepper(example.title, value: value, in: range).labelsHidden()
            }
            .controlSize(.small)
        }
    }
}

private struct MacroSearchField: NSViewRepresentable {
    @Binding var query: String

    func makeNSView(context: Context) -> NSSearchField {
        let field = NSSearchField()
        field.placeholderString = String(localized: .SnippetsEditor.searchMacros)
        field.delegate = context.coordinator
        return field
    }

    func updateNSView(_ field: NSSearchField, context: Context) {
        if field.stringValue != query {
            field.stringValue = query
        }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(query: $query)
    }

    final class Coordinator: NSObject, NSSearchFieldDelegate {
        let query: Binding<String>

        init(query: Binding<String>) { self.query = query }

        func controlTextDidChange(_ notification: Notification) {
            guard let field = notification.object as? NSSearchField else { return }
            query.wrappedValue = field.stringValue
        }
    }
}
