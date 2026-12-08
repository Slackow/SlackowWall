//
//  Behavior.swift
//  SlackowWall
//
//  Created by Kihron on 5/4/25.
//

import DefaultCodable
import SwiftUI

extension Preferences {
    @DefaultCodable
    struct BehaviorSection: Codable, Hashable {
        var utilityMode: Bool = true
        var f1OnJoin: Bool = false
        var shouldHideWindows: Bool = true
        var onlyOnFocus: Bool = true
        var fixControlClick: Bool = false
        var fixShiftScroll: Bool = false
        var standardFunctionKeys: Bool = false

        var resetMode: ResetMode = .wall

        init() {}
    }
}
