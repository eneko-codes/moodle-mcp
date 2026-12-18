import Foundation

public struct SiteInfo: Decodable, Sendable {
    public let fullname: String?
    public let userid: Int
    public let release: String?
    public let functions: [Function]?

    public struct Function: Decodable, Sendable {
        public let name: String
    }

    public var missingFunctions: [String] {
        let granted = Set((functions ?? []).map(\.name))
        return WebServiceFunction.allCases.map(\.rawValue).filter { !granted.contains($0) }.sorted()
    }
}

public struct EnrolledCourse: Decodable, Sendable {
    public let id: Int
    public let shortname: String?
    public let fullname: String?
    public let category: Int?
}
