import Foundation

enum Side: String, Codable, CaseIterable {
    case top, right, bottom, left
}

struct Edge: Codable, Equatable, Hashable {
    var display: Int
    var side: Side
    var start: Double = 0
    var end: Double = 1
}

struct Link: Codable, Equatable {
    var a: Edge
    var b: Edge
    var color: String
    var inverted: Bool = false
}

struct Monitor: Codable, Equatable {
    var id: Int
    var bounds: CGRect
}

struct Profile: Codable, Equatable {
    var name: String
    var monitors: [Monitor]
    var links: [Link]
}
