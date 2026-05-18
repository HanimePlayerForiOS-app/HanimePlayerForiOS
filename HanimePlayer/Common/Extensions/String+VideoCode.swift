import Foundation

extension String {
    // Already defined in HTMLParser.swift; here for shared use from views.
    func hanimeWatchURL() -> String {
        "\(hanimeBaseURL)watch?v=\(self)"
    }
}
