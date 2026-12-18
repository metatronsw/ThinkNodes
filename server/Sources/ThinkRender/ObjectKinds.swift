import Foundation

/// A lap objektumai fajta szerint: az MCP `find_objects` eszköze és a szerkesztő `/összeskijelölése` parancsa
/// (Public/commands.js `objectKinds`, `objectsOfKind` a párja: a fajták és a szabályok egyezzenek).
package enum ObjectKind: String, CaseIterable, Sendable {
    case lines, boxes, junctions, containers, tables, images, web, code
    case textFiles = "text_files"
    case charts, audio, documents, links, elevated

    /// A fajta rövid leírása az AI-nak (angolul).
    package var summary: String {
        switch self {
        case .lines: "every line"
        case .boxes: "plain boxes (no container, no link, no web page)"
        case .junctions: "line junctions"
        case .containers: "boxes that hold other objects"
        case .tables: "tables and CSV files"
        case .images: "images"
        case .web: ".web pages"
        case .code: "code files"
        case .textFiles: "text and Markdown files"
        case .charts: "charts"
        case .audio: "audio files"
        case .documents: "PDF, Office and other documents"
        case .links: "boxes linking to a sheet or an external address"
        case .elevated: "elevated boxes"
        }
    }
}

extension Worksheet {
    /// A lap adott fajtájú objektumai a lap sorrendjében: dobozok (`nodes`), illetve vonalak (`edges`).
    package func objects(of kind: ObjectKind) -> (nodes: [Idea], edges: [Connection]) {
        if kind == .lines { return ([], edges) }
        let containers = Set(nodes.compactMap(\.parent))
        let test: (Idea) -> Bool
        switch kind {
        case .lines: test = { _ in false }
        case .boxes: test = { $0.isBox && $0.link == nil && !containers.contains($0.id) }
        case .junctions: test = { $0.isJunction }
        case .containers: test = { containers.contains($0.id) }
        case .tables: test = { $0.type == "table" || $0.type == "csv" || $0.type == "xlsx" }
        case .images: test = { $0.type == "image" }
        case .web: test = { $0.isBox && $0.link?.kind == .web }
        case .code: test = { $0.type == "code" }
        case .textFiles: test = { $0.type == "text" }
        case .charts: test = { $0.type == "chart" }
        case .audio: test = { $0.type == "audio" }
        case .documents: test = { $0.type == "document" }
        case .links: test = { $0.isBox && $0.link != nil && $0.link?.kind != .web }
        case .elevated: test = { $0.elevated == true }
        }
        return (nodes.filter(test), [])
    }
}
