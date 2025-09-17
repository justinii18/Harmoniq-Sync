//
//  Item.swift
//  Harmoniq Sync
//
//  Created by Justin Adjei on 18/09/2025.
//

import Foundation
import SwiftData

@Model
final class Item {
    var timestamp: Date
    
    init(timestamp: Date) {
        self.timestamp = timestamp
    }
}
