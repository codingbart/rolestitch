import Foundation

struct CareerProfileItem: Encodable {
    let id: String
    let text: String
}

extension ResumeDocument {
    var careerProfileItems: [CareerProfileItem] {
        var items: [CareerProfileItem] = []
        var remainingLength = 9600

        func add(_ id: String, _ values: [String?]) {
            let text = values.compactMap { $0 }
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            guard !text.isEmpty, items.count < 60 else { return }
            let bounded = String(decoding: text.utf16.prefix(min(900, remainingLength)), as: UTF16.self)
            guard !bounded.isEmpty else { return }
            items.append(CareerProfileItem(id: id, text: bounded))
            remainingLength -= bounded.utf16.count
        }

        for (index, item) in records("projects").enumerated() {
            guard let project = item as? [String: Any] else { continue }
            let tools = (project["keywords"] as? [String])?.joined(separator: ", ")
            add("projects.\(index)", [project["name"] as? String, project["description"] as? String, tools])
        }
        for (index, item) in records("work").enumerated() {
            guard let work = item as? [String: Any] else { continue }
            if let summary = work["summary"] as? String {
                add("work.\(index).summary", [summary, work["position"] as? String])
            }
            for (line, highlight) in (work["highlights"] as? [Any] ?? []).enumerated() {
                guard let text = highlight as? String,
                      !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { continue }
                add("work.\(index).highlights.\(line)", [text, work["position"] as? String])
            }
        }
        for (index, item) in records("skills").enumerated() {
            guard let skill = item as? [String: Any] else { continue }
            let name = skill["name"] as? String
            let keywords = skill["keywords"] as? [Any] ?? []
            let validKeywords = keywords.enumerated().compactMap { offset, item -> (Int, String)? in
                guard let text = item as? String, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                else { return nil }
                return (offset, text)
            }
            if validKeywords.isEmpty {
                add("skills.\(index)", [name])
            } else {
                for (offset, keyword) in validKeywords {
                    add("skills.\(index).keywords.\(offset)", [keyword, name])
                }
            }
        }
        return items
    }

    func tailoredResume(selectedIDs: [String]) throws -> ResumeDocument {
        let eligible = Set(careerProfileItems.map(\.id))
        let selected = selectedIDs.filter { eligible.contains($0) }
        guard !selected.isEmpty, selected.count == selectedIDs.count,
              Set(selected).count == selected.count else { throw GenerationError.invalidSelection }

        var result = fields
        let projects = records("projects")
        let rankedProjects = selected.compactMap { id -> Any? in
            guard id.hasPrefix("projects."), let index = Int(id.dropFirst("projects.".count)),
                  projects.indices.contains(index) else { return nil }
            return projects[index]
        }
        if eligible.contains(where: { $0.hasPrefix("projects.") }) {
            result["projects"] = rankedProjects
        }

        let skills = rankedSkills(selected)
        if eligible.contains(where: { $0.hasPrefix("skills.") }) {
            result["skills"] = skills
        }

        if let work = fields["work"] as? [Any] {
            result["work"] = work.enumerated().map { index, item -> Any in
                guard var role = item as? [String: Any], let highlights = role["highlights"] as? [Any] else {
                    return item
                }
                let prefix = "work.\(index).highlights."
                let ranked = selected.compactMap { id -> Any? in
                    guard id.hasPrefix(prefix), let line = Int(id.dropFirst(prefix.count)),
                          highlights.indices.contains(line) else { return nil }
                    return highlights[line]
                }
                if !ranked.isEmpty { role["highlights"] = ranked }
                return role
            }
        }

        let data = try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys])
        return try ResumeDocument(data: data)
    }

    private func rankedSkills(_ selected: [String]) -> [[String: Any]] {
        let groups = records("skills")
        var groupOrder: [Int] = []
        var keywordsByGroup: [Int: [Int]] = [:]
        for id in selected where id.hasPrefix("skills.") {
            let path = id.split(separator: ".")
            guard path.count >= 2, let group = Int(path[1]), groups.indices.contains(group) else { continue }
            if keywordsByGroup[group] == nil {
                groupOrder.append(group)
                keywordsByGroup[group] = []
            }
            if path.count == 4, let keyword = Int(path[3]) {
                keywordsByGroup[group, default: []].append(keyword)
            }
        }
        return groupOrder.compactMap { group in
            guard var skill = groups[group] as? [String: Any] else { return nil }
            if let keywords = skill["keywords"] as? [Any], let ranked = keywordsByGroup[group], !ranked.isEmpty {
                skill["keywords"] = ranked.compactMap { keywords.indices.contains($0) ? keywords[$0] : nil }
            }
            return skill
        }
    }

    func records(_ key: String) -> [Any] {
        fields[key] as? [Any] ?? []
    }

    private enum GenerationError: Error {
        case invalidSelection
    }
}
