import Foundation

enum JobSpecialty: String, CaseIterable, Codable {
    case frontend = "Frontend"
    case backend = "Backend"
    case fullStack = "Full Stack"
    case mobile = "Mobile"
    case qa = "QA"
    case devOps = "DevOps"
    case data = "Data"
    case ai = "AI / ML"
    case security = "Security"
    case design = "UX / UI"
    case product = "Product"

    static let storageKey = "jobs.specialties"

    func matches(_ title: String) -> Bool {
        let words = " " + title.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
        func has(_ terms: String...) -> Bool {
            terms.contains { words.contains(" " + $0 + " ") }
        }

        switch self {
        case .frontend:
            return has("frontend", "front end", "ui developer", "ui engineer")
                || (!has("fullstack", "full stack", "react native", "backend", "back end")
                    && has("react", "angular", "vue", "next js", "nextjs"))
        case .backend:
            return has("backend", "back end", "server side", "api developer")
                || (!has("fullstack", "full stack", "frontend", "front end", "android")
                    && has("java developer", "java engineer", "spring boot", "node js", "nodejs", "php developer"))
        case .fullStack: return has("fullstack", "full stack")
        case .mobile: return has("ios", "android", "mobile", "flutter", "react native", "swiftui")
        case .qa: return has("qa", "sdet", "quality assurance", "test engineer", "test automation", "tester")
        case .devOps: return has("devops", "dev ops", "sre", "site reliability", "cloud engineer", "platform engineer", "infrastructure engineer")
        case .data: return has("data", "analytics", "business intelligence", "bi developer", "database")
        case .ai: return has("ai", "ml", "machine learning", "artificial intelligence", "genai", "llm", "mlops")
        case .security: return has("security", "cybersecurity", "infosec", "devsecops")
        case .design: return has("ux", "ui designer", "user experience", "product designer", "interaction designer")
        case .product: return has("product manager", "product owner", "product management", "product analyst", "head of product")
        }
    }
}
