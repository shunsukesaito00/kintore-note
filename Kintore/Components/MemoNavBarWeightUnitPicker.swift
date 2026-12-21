// File: Components/MemoNavBarWeightUnitPicker.swift
// 記録ナビの重量単位表示（kg固定）

import SwiftUI

/// ダークナビバー上の単位表示。`selection` は互換のため受け取るが常に `kg`。
struct MemoNavBarWeightUnitPicker: View {
    @Binding var selection: String

    private var accent: Color {
        AppTheme.accent
    }

    var body: some View {
        HStack(spacing: 0) {
            Text(String(localized: "weight_unit_symbol_kg"))
                .font(AppTheme.smallCaptionFont.weight(.semibold))
                .foregroundStyle(accent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.white))
        }
        .padding(2)
        .background(Color.white.opacity(0.22))
        .clipShape(Capsule())
        .frame(width: 52)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(String(localized: "settings_picker_weight_unit"))
        .onAppear { selection = "kg" }
    }
}
