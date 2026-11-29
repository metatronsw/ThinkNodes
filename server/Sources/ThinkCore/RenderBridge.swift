import Foundation
import Vapor
import ThinkRender

// A Vapor-független rajzmodul (ThinkRender) szerveroldali kiegészítései.

/// A munkalap kérés- és választörzsként (a modell maga csak Codable).
extension Worksheet: Content {}
extension VisualTheme: Content {}

/// A rajzmodell hibái HTTP-hibaként: érvénytelen adat 422, ismeretlen útvonal 404, túl nagy 413.
extension RenderError: AbortError {
    package var status: HTTPResponseStatus {
        switch kind {
        case .invalid: .unprocessableEntity
        case .notFound: .notFound
        case .tooLarge: .payloadTooLarge
        }
    }
}
