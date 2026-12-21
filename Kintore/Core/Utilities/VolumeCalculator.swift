// File: Core/Utilities/VolumeCalculator.swift
// 1 セットあたりの負荷値（重量）の計算ユーティリティ。

import Foundation

enum VolumeCalculator {

    /// 1 セットの負荷値。無効（nil または 0 以下）の場合は 0。
    static func volume(weight: Double?) -> Double {
        max(0, weight ?? 0)
    }
}
