import AppKit

/// Estado das abas: ordem, aba selecionada e arquivo de origem de cada nota (se houver).
struct NoteState: Codable {
    var order: [String] = []
    var selected: String?
    var files: [String: String] = [:]
}

/// Guarda as notas em ~/Library/Application Support/Bloquinho (uma .rtfd por aba + state.json).
final class NoteStore {
    let dir: URL
    private var notesDir: URL { dir.appendingPathComponent("notes") }
    private var stateURL: URL { dir.appendingPathComponent("state.json") }

    init() {
        dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Bloquinho")
        try? FileManager.default.createDirectory(at: notesDir, withIntermediateDirectories: true)
    }

    func loadState() -> NoteState {
        guard let data = try? Data(contentsOf: stateURL),
              let state = try? JSONDecoder().decode(NoteState.self, from: data) else { return NoteState() }
        return state
    }

    func saveState(_ state: NoteState) {
        try? JSONEncoder().encode(state).write(to: stateURL, options: .atomic)
    }

    func loadText(id: String) -> NSAttributedString? {
        if let text = NSAttributedString(rtfdAt: noteURL(id)) { return text }
        guard let data = try? Data(contentsOf: oldNoteURL(id)) else { return nil }
        return NSAttributedString(rtf: data, documentAttributes: nil)
    }

    func saveText(_ text: NSAttributedString, id: String) {
        // Com o endereço da versão anterior, as imagens que não mudaram não são gravadas de novo.
        let url = noteURL(id)
        let previous = FileManager.default.fileExists(atPath: url.path) ? url : nil
        guard (try? text.writeRTFD(to: url, replacing: previous)) != nil else { return }
        try? FileManager.default.removeItem(at: oldNoteURL(id))
    }

    func delete(id: String) {
        try? FileManager.default.removeItem(at: noteURL(id))
        try? FileManager.default.removeItem(at: oldNoteURL(id))
    }

    private func noteURL(_ id: String) -> URL { notesDir.appendingPathComponent("\(id).rtfd") }
    /// Até a versão 1.3 as notas eram .rtf, que não guarda imagens.
    private func oldNoteURL(_ id: String) -> URL { notesDir.appendingPathComponent("\(id).rtf") }
}
