import Foundation

/// The steps of the introduction in which people try out edges and a corner.
public struct Tour: Equatable, Sendable {
    public enum Step: Hashable, Sendable {
        case edge(Edge)
        case corner(Corner)
    }
    public let steps: [Step]
    public private(set) var done: Set<Step> = []

    /// Only what is really assigned. The easiest one to notice comes first.
    public init(mapping: Mapping) {
        let edges = [Edge.top, .right, .left, .bottom].filter { mapping.activeEdges.contains($0) }
        let corner = [Corner.topRight, .topLeft, .bottomRight, .bottomLeft].first { mapping.activeCorners.contains($0) }
        steps = edges.map(Step.edge) + (corner.map { [.corner($0)] } ?? [])
    }
    /// What to try next, `nil` once everything has been tried.
    public var current: Step? { steps.first { !done.contains($0) } }
    public var isFinished: Bool { current == nil }

    /// Returns `true` if this was something new. The order does not matter.
    public mutating func didUse(_ step: Step) -> Bool {
        steps.contains(step) && done.insert(step).inserted
    }
}
