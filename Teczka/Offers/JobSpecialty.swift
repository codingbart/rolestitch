import Foundation

enum JobSpecialty: String, CaseIterable, Codable {
    case technology = "IT & Technology"
    case marketing = "Marketing & Sales"
    case finance = "Finance & Accounting"
    case health = "Healthcare"
    case logistics = "Logistics"
    case construction = "Construction"
    case hospitality = "Hospitality"
    case retail = "Retail"
    case education = "Education"
    case admin = "Administration"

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

    static let fields = Array(allCases.prefix { $0 != .frontend })
    static let technologyRoles = Array(allCases.dropFirst(fields.count))

    // A broad technology filter would otherwise swallow any narrower role selection.
    static func toggle(_ choice: Self, in selection: inout Set<Self>) {
        if selection.remove(choice) != nil { return }
        if choice == .technology {
            selection.subtract(technologyRoles)
        } else if technologyRoles.contains(choice) {
            selection.remove(.technology)
        }
        selection.insert(choice)
    }

    static let storageKey = "jobs.specialties"

    func matches(_ title: String) -> Bool {
        let words = " " + title.lowercased().split { !$0.isLetter && !$0.isNumber }.joined(separator: " ") + " "
        func has(_ terms: String...) -> Bool {
            terms.contains { words.contains(" " + $0 + " ") }
        }

        switch self {
        case .technology:
            return has("software", "it", "technology", "developer", "programmer", "systems engineer", "solutions engineer", "technical support", "technical architect", "engineering manager", "informatyk", "programista") || Self.technologyRoles.contains { $0.matches(title) }
        case .marketing:
            return has("marketing", "sales", "account executive", "account manager", "business development", "growth manager", "copywriter", "commercial manager", "social media", "sprzedaż", "sprzedawca", "handlowiec", "handlowy", "handlowa")
        case .finance:
            return has("finance", "financial", "accounting", "accountant", "audit", "auditor", "tax", "payroll", "treasury", "controller", "accounts payable", "accounts receivable", "banking", "credit", "księgowy", "księgowa", "finanse")
        case .health:
            return has("healthcare", "medical", "nurse", "doctor", "physician", "clinical", "therapist", "physiotherapist", "psychologist", "pharmacist", "médecin", "infirmier", "lekarz", "pielęgniarka")
        case .logistics:
            return has("logistics", "supply chain", "warehouse", "fulfillment", "freight", "customs", "delivery driver", "courier", "fleet", "transportation", "procurement", "shipping", "magazynier", "logistyka", "kurier", "kierowca")
        case .construction:
            return has("construction", "civil engineer", "site manager", "site engineer", "building engineer", "electrician", "carpenter", "plumber", "surveyor", "estimator", "budowa", "budowy", "elektryk")
        case .hospitality:
            return has("hospitality", "hotel", "restaurant", "chef", "cook", "barista", "bartender", "front desk", "waiter", "waitress", "housekeeping", "kitchen", "concierge", "food and beverage", "sous chef", "kelner", "kucharz", "recepcjonista", "recepcjonistka")
        case .retail:
            return has("retail", "store manager", "store associate", "sales associate", "keyholder", "key holder", "cashier", "merchandiser", "sklep", "kasjer", "kasjerka", "sprzedawca", "sprzedawczyni", "hali")
        case .education:
            return has("education", "teacher", "teaching", "educator", "tutor", "instructor", "pedagogy", "curriculum", "instructional designer", "nauczyciel", "lektor")
        case .admin:
            return has("administration", "administrative", "executive assistant", "office manager", "office coordinator", "personal assistant", "receptionist", "office assistant", "administracja", "asystent", "asystentka")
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
