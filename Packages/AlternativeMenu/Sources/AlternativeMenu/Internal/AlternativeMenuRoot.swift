//
//  AlternativeMenuRoot.swift
//  AlternativeMenu
//
//  Copyright © 2015-2026 Clipy Project.
//

import AppKit
import SwiftUI

struct AlternativeMenuRoot: View {
    let state: AlternativeMenuViewState
    let header: AlternativeMenuHeader?
    let menuAccessibilityView: AlternativeMenuAccessibilityView

    @Environment(\.colorScheme)
    private var colorScheme

    private let menuItemsCoordinateSpace = "AlternativeMenuRoot.menuItems"

    var body: some View {
        VStack(spacing: 0) {
            if let header {
                // A ViewBuilder may supply zero or several views. Reserve the
                // header height once so drawing and row hit testing agree.
                VStack(spacing: 0) {
                    header.content
                }
                .frame(maxWidth: .infinity)
                .frame(height: header.height)
                .clipped()
                .contentShape(Rectangle())
            } else {
                Color.clear.frame(height: AlternativeMenuStyle.current.padding)
            }
            GeometryReader { geometry in
                menuItems(viewportHeight: geometry.size.height)
            }
        }
        .alternativeMenuBackground(cornerRadius: AlternativeMenuStyle.current.cornerRadius)
    }

    private func menuItems(viewportHeight: CGFloat) -> some View {
        let contentHeight = state.contentHeight
        let topPadding = header == nil ? AlternativeMenuStyle.current.padding : 0
        let upArrowOverride = state.upArrowOverride
        let downArrowThreshold = state.downArrowThreshold
        return ScrollView(showsIndicators: false) {
            // Keep exact positions for every row, including large images.
            // Lazy height estimates can select a different row than the one hit.
            VStack(spacing: 0) {
                // Capture the rows and their columns together so an item
                // replacement cannot mix indices from different layouts.
                let rows = state.rows
                let iconWidths = state.iconWidths
                let trailingColumnWidth = state.trailingColumnWidth
                let keyColumnWidth = state.keyColumnWidth
                let modifierColumnWidth = state.modifierColumnWidth
                let emphasizedIndex = state.isSelectionEmphasized ? state.highlightedRowIndex : nil
                ForEach(rows.indices, id: \.self) { index in
                    AlternativeMenuRow(
                        row: rows[index],
                        isEmphasized: emphasizedIndex == index,
                        iconWidth: iconWidths[index],
                        trailingColumnWidth: trailingColumnWidth,
                        keyColumnWidth: keyColumnWidth,
                        modifierColumnWidth: modifierColumnWidth
                    )
                }
            }
            .padding(.bottom, AlternativeMenuStyle.current.padding)
            .background(alignment: .top) {
                let row = state.highlightedRow
                // Move one material view between rows so its backdrop does not
                // have to be recreated on every hover change.
                AlternativeMenuVisualEffectView(
                    material: AlternativeMenuVisualEffectView.menuSelectionMaterial,
                    cornerRadius: AlternativeMenuStyle.current.selectionCornerRadius,
                    isEmphasized: state.isSelectionEmphasized
                )
                .frame(height: row?.rowHeight ?? 0)
                .padding(.top, row?.verticalRange.lowerBound ?? 0)
                .allowsHitTesting(false)
            }
            .introspectScrollView { scrollView in
                scrollView?.verticalScrollElasticity = .none
                scrollView?.setAccessibilityElement(false)
                state.scrollView = scrollView
            }
            .onGeometryChange(for: AlternativeMenuScrollAvailability.self) { geometry in
                // The wheel correction can move rows into the top padding.
                // Use the same signed offset as row hit testing.
                AlternativeMenuScrollAvailability(
                    offset: -geometry.frame(in: .named(menuItemsCoordinateSpace)).minY,
                    contentHeight: contentHeight,
                    viewportHeight: viewportHeight,
                    topPadding: topPadding,
                    upArrowOverride: upArrowOverride,
                    downArrowThreshold: downArrowThreshold
                )
            } action: {
                state.scrollAvailability = $0
            }
        }
        .coordinateSpace(name: menuItemsCoordinateSpace)
        .mask {
            Rectangle()
                .padding(.top, state.scrollAvailability.topInset)
                .padding(.bottom, state.scrollAvailability.bottomInset)
        }
        .overlay(alignment: .top) {
            if state.scrollAvailability.canScrollUp {
                scrollIndicator("chevron.up")
                    // The menu's top padding belongs to its rows, not the scroll arrow.
                    .offset(y: header == nil ? -AlternativeMenuStyle.current.padding : 0)
            }
        }
        .overlay(alignment: .bottom) {
            if state.scrollAvailability.canScrollDown {
                scrollIndicator("chevron.down")
            }
        }
        .padding(.horizontal, AlternativeMenuStyle.current.padding)
        .alternativeMenuAccessibility(menuAccessibilityView)
    }

    private var scrollIndicatorColor: Color {
        if #available(macOS 26, *) {
            return .secondary
        }
        return colorScheme == .dark ? .white.opacity(0.9) : Color(nsColor: .labelColor)
    }

    private func scrollIndicator(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(scrollIndicatorColor)
            .imageScale(.small)
            .frame(height: AlternativeMenuStyle.current.minimumRowHeight)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
