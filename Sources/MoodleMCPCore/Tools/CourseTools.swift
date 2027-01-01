import CryptoKit
import Foundation

extension MoodleTools {

    func courseContents(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let courseID = try arguments.requiredIdentifier("courseid")
        let moduleID = try arguments.optionalIdentifier("cmid")
        let sectionID = try arguments.optionalIdentifier("sectionid")
        let page = try arguments.page(
            defaultLimit: moduleID == nil ? ToolCatalog.defaultEntryLimit : ToolCatalog.defaultFileLimit,
            limits: ToolCatalog.entryLimitRange)
        let window = try arguments.window()
        guard moduleID == nil || sectionID == nil else {
            throw .badArgument(name: "sectionid", reason: "pass cmid or sectionid, not both.")
        }
        try session.scope.validate(courseID)
        let courseObject = try await courseObject(courseID)
        concerning(courseObject)
        let sections = try await session.contents(of: courseID, refresh: true)
        let heading: Out = .object(["id": .int(courseID), "fullname": .string(courseObject.name)])

        if let sectionID {
            guard let section = sections.array.first(where: { $0["id"].int == sectionID }) else {
                throw .badArgument(name: "sectionid", reason: "course \(courseID) has no section \(sectionID). Call moodle_list_course_contents.")
            }
            let text = Rows.one(
                Self.section(section), characterOffset: window.characterOffset, maxCharacters: window.maxCharacters,
                notices: arguments.notices
            ) { .object(["course": heading, "section": $0]) }
            let named = section["name"].string.flatMap { $0.isEmpty ? nil : $0 } ?? "Section \(section["section"].int ?? 0)"
            return Answer(text, objects: [courseObject, TouchedObject(name: named, identifier: String(sectionID))])
        }

        if let moduleID {
            for section in sections.array {
                guard let module = section["modules"].array.first(where: { $0["id"].int == moduleID }) else { continue }
                let text = Self.oneModule(
                    module, section: section, heading: heading, page: page, window: window, notices: arguments.notices)
                return Answer(
                    text,
                    objects: [courseObject, TouchedObject(name: module["name"].string ?? "Module \(moduleID)", identifier: String(moduleID))])
            }
            throw .badArgument(name: "cmid", reason: "course \(courseID) has no module \(moduleID). Call moodle_list_course_contents.")
        }

        var entries: [Out?] = []
        for section in sections.array {
            entries.append(Self.section(section))
            for module in section["modules"].array {
                entries.append(Self.module(module, section: section, files: ToolCatalog.filesPerModule))
            }
        }
        let text = Rows.page(
            Array(entries.dropFirst(page.offset)), offset: page.offset, limit: page.limit,
            extent: .total(entries.count), things: "entries", notices: arguments.notices,
            readOne: [
                "summary": "moodle_list_course_contents, passing its sectionid", "summary_html": "moodle_list_course_contents, passing its sectionid",
                "description": "moodle_list_course_contents, passing its cmid", "description_html": "moodle_list_course_contents, passing its cmid",
            ],
            extra: { shown in
                let unshown = shown.reduce(0) { sum, entry in
                    guard case .object(let fields) = entry, case .int(let count)? = fields["file_count"],
                        case .array(let files)? = fields["files"]
                    else { return sum }
                    return sum + count - files.count
                }
                return unshown > 0
                    ? [Notice.notShown(count: unshown, things: "files of the modules on this page", pass: "cmid=<the module's id>")]
                    : []
            }
        ) { .object(["course": heading, "entries": .array($0)]) }
        return Answer(text, objects: [courseObject])
    }

    private static func oneModule(
        _ module: JSON, section: JSON, heading: Out, page: (limit: Int, offset: Int),
        window: (characterOffset: Int, maxCharacters: Int), notices: [String]
    ) -> String {
        let files = module["contents"].array.map(file)
        return ToolStandard.fitting(page.limit) { size in
            let shown = Array(files.dropFirst(page.offset).prefix(size))
            var lines = notices
            if let position = Notice.page(offset: page.offset, count: shown.count, total: files.count, things: "files") {
                lines.append(position)
            }
            var row = Self.moduleFields(module, section: section)
            row["file_count"] = .int(files.count)
            row["files"] = .array(shown)
            return Rows.one(
                .object(row), characterOffset: window.characterOffset, maxCharacters: window.maxCharacters,
                notices: lines
            ) { .object(["course": heading, "module": $0]) }
        }
    }

    static func section(_ section: JSON) -> Out {
        var row: [String: Out] = [
            "kind": .string("section"), "id": .int(section["id"]), "section": .int(section["section"]),
            "name": .str(section["name"]), "visible": .bool(section["visible"]),
            "module_count": .int(section["modules"].array.count),
        ]
        Out.html(section["summary"], into: &row, key: "summary")
        return .object(row)
    }

    static let completionStates = [0: "incomplete", 1: "complete", 2: "complete_pass", 3: "complete_fail"]

    static func module(_ module: JSON, section: JSON, files limit: Int) -> Out {
        var row = moduleFields(module, section: section)
        let files = module["contents"].array
        row["file_count"] = .int(files.count)
        row["files"] = .array(files.prefix(limit).map(file))
        return .object(row)
    }

    static func moduleFields(_ module: JSON, section: JSON) -> [String: Out] {
        var row: [String: Out] = [
            "kind": .string("module"), "section": .int(section["section"]),
            "id": .int(module["id"]), "instance": .int(module["instance"]), "type": .str(module["modname"]),
            "name": .str(module["name"]), "visible": .bool(module["visible"]),
            "available_to_you": .bool(module["uservisible"]), "url": .url(module["url"]),
            "dates": .array(module["dates"].array.map { date in
                .object(["label": .str(date["label"]), "date": .date(date["timestamp"])])
            }),
        ]
        Out.html(module["description"], into: &row, key: "description")
        let completion = module["completiondata"]
        if completion.isNull {
            row["completion"] = .null
        } else {
            row["completion"] = .object([
                "state": completion["state"].int.flatMap { completionStates[$0] }.map(Out.string) ?? .null,
                "completed_at": .date(completion["timecompleted"]),
                "automatic": .bool(completion["isautomatic"]),
            ])
        }
        return row
    }

    static func file(_ content: JSON) -> Out {
        .object([
            "kind": .str(content["type"]), "filename": .str(content["filename"]),
            "size_bytes": .int(content["filesize"]), "modified": .date(content["timemodified"]),
            "mimetype": .str(content["mimetype"]), "url": .url(content["fileurl"]),
        ])
    }

    func fileDownload(_ arguments: Arguments) async throws(MoodleError) -> Answer {
        let courseID = try arguments.requiredIdentifier("courseid")
        let raw = try arguments.requiredString("url")
        try session.scope.validate(courseID)
        guard let folder = folders.destination else {
            throw .configuration(ChosenFolders.noneChosen(prefix: ToolCatalog.prefix))
        }
        let courseObject = try await courseObject(courseID)
        concerning(courseObject)
        guard let url = URL(string: raw) else {
            throw .badArgument(name: "url", reason: "'\(ToolStandard.echo(Redaction.scrub(raw)))' is not a URL.")
        }

        guard let contextID = MoodleClient.pluginfileContext(of: url, site: session.client.siteURL) else {
            throw .badArgument(name: "url", reason: "only file URLs of this Moodle site (…/pluginfile.php/…) can be downloaded.")
        }
        guard try await Self.hasModule(withContext: contextID, in: courseID, session: session) else {
            throw .badArgument(name: "url", reason: "that file does not belong to a module of course \(courseID).")
        }

        let wanted = Self.safeName(url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent) ?? "file"
        concerning(courseObject, TouchedObject(name: Redaction.scrub(wanted)))
        let part = try await session.client.downloadFile(url, into: folder)
        defer { MoodleClient.discard(part) }
        let file = try Self.measure(part)
        let saved = try Self.save(part, named: wanted, in: folder)
        let text = try Output.json(Out.object([
            "course": .object(["id": .int(courseID), "fullname": .string(courseObject.name)]),
            "name": .string(saved.name), "path": .string(saved.path), "size_bytes": .int(file.size),
            "sha256": .string(file.sha256),
        ]))
        return Answer(text, objects: [courseObject, TouchedObject(name: saved.name, identifier: saved.path)])
    }

    private static func hasModule(
        withContext contextID: Int, in courseID: Int, session: MoodleSession
    ) async throws(MoodleError) -> Bool {
        func holds(_ sections: JSON) -> Bool {
            sections.array.contains { $0["modules"].array.contains { $0["contextid"].int == contextID } }
        }
        if holds(try await session.contents(of: courseID)) { return true }
        return holds(try await session.contents(of: courseID, refresh: true))
    }

    static func safeName(_ raw: String) -> String? {
        let cleaned = raw.unicodeScalars.map { scalar -> Character in
            if scalar == "/" || scalar == ":" || scalar == "\\" || scalar.properties.generalCategory == .control { return "_" }
            return Character(scalar)
        }
        var name = String(cleaned).trimmingCharacters(in: .whitespacesAndNewlines)
        while name.hasPrefix(".") { name.removeFirst() }
        while name.utf8.count > 200 { name.removeLast() }
        return name.isEmpty ? nil : name
    }

    static func measure(_ file: URL) throws(MoodleError) -> (size: Int, sha256: String) {
        do {
            let handle = try FileHandle(forReadingFrom: file)
            defer { try? handle.close() }
            var hash = SHA256()
            var size = 0
            while let slice = try handle.read(upToCount: 1 << 20), !slice.isEmpty {
                hash.update(data: slice)
                size += slice.count
            }
            return (size, hash.finalize().map { String(format: "%02x", $0) }.joined())
        } catch {
            throw .configuration("\(file.path) could not be read.")
        }
    }

    static func save(
        _ part: URL, named name: String, in folder: URL
    ) throws(MoodleError) -> (name: String, path: String) {
        for number in 1...mostNumbers {
            let candidate = numbered(name, number)
            let target = folder.appendingPathComponent(candidate)
            switch renameExclusively(part, to: target) {
            case 0: return (candidate, target.path)
            case EEXIST: continue
            case EPERM, EACCES: throw refusal(of: target)
            default: throw .configuration("The file could not be saved as \(target.path).")
            }
        }
        throw .configuration("Too many files named \(name) in \(folder.path).")
    }

    static let mostNumbers = 1000

    static func refusal(of file: URL, folders: ChosenFolders = .shared) -> MoodleError {
        .configuration(folders.refusal(path: file.path, prefix: ToolCatalog.prefix))
    }

    static func numbered(_ name: String, _ number: Int) -> String {
        guard number > 1 else { return name }
        let base = (name as NSString).deletingPathExtension
        let ext = (name as NSString).pathExtension
        return ext.isEmpty ? "\(base) \(number)" : "\(base) \(number).\(ext)"
    }

    private static func renameExclusively(_ part: URL, to target: URL) -> Int32 {
        if renamex_np(part.path, target.path, UInt32(RENAME_EXCL)) == 0 { return 0 }
        guard errno == ENOTSUP else { return errno }
        guard link(part.path, target.path) == 0 else { return errno }
        unlink(part.path)
        return 0
    }
}
