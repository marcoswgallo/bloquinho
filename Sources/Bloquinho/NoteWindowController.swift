import AppKit
import UniformTypeIdentifiers

/// Uma aba = uma janela com o editor. As abas são as abas nativas de janela do macOS.
final class NoteWindowController: NSWindowController, NSWindowDelegate, NSTextViewDelegate, NSTextStorageDelegate {
    let id: String
    private(set) var fileURL: URL?
    private var changedSinceFileSave = false
    private var saveTimer: Timer?
    private weak var app: AppDelegate?
    let textView: NoteTextView
    private var lineNumbers: LineNumberView!
    private let status = NSTextField(labelWithString: "")
    private var docCounts = (chars: 0, words: 0)
    private var countTimer: Timer?
    private weak var savePanel: NSSavePanel?
    private var fittingWidth = false

    init(id: String, text: NSAttributedString?, fileURL: URL?, app: AppDelegate) {
        self.id = id
        self.fileURL = fileURL
        self.app = app

        // TextKit 1: os números de linha (LineNumbers.swift) medem as linhas pelo layoutManager,
        // então o editor precisa desenhar com o mesmo motor.
        textView = NoteTextView(usingTextLayoutManager: false)
        textView.autoresizingMask = [.width]
        textView.isVerticallyResizable = true
        textView.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: .greatestFiniteMagnitude)
        textView.textContainer?.widthTracksTextView = true
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.allowsMagnification = true  // zoom (⌘+ ⌘− e pinça no trackpad)
        scroll.minMagnification = 0.5
        scroll.maxMagnification = 3
        scroll.documentView = textView

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 720, height: 520),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable],
                              backing: .buffered, defer: false)
        window.tabbingMode = .preferred
        window.tabbingIdentifier = "Bloquinho"
        window.isRestorable = false
        window.minSize = NSSize(width: 360, height: 240)
        super.init(window: window)
        window.delegate = self
        // O botão vermelho fecha o app guardando tudo (as abas voltam ao reabrir).
        window.standardWindowButton(.closeButton)?.target = NSApp
        window.standardWindowButton(.closeButton)?.action = #selector(NSApplication.terminate(_:))

        textView.isRichText = true
        textView.allowsUndo = true
        textView.importsGraphics = false
        textView.usesAdaptiveColorMappingForDarkAppearance = true
        textView.drawsBackground = true
        textView.backgroundColor = .white
        textView.textContainerInset = NSSize(width: 12, height: 12)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.usesFindBar = true
        textView.isIncrementalSearchingEnabled = true
        textView.delegate = self
        textView.textStorage?.delegate = self
        textView.onDropFiles = { [weak app] urls in app?.open(urls) }
        if let text { textView.textStorage?.setAttributedString(text) }
        if textView.string.isEmpty { textView.typingAttributes = NoteFormat.defaultAttributes }

        let toolbar = makeToolbar()
        let separator = NSBox()
        separator.boxType = .separator
        let bottomSeparator = NSBox()
        bottomSeparator.boxType = .separator
        status.font = .systemFont(ofSize: NSFont.smallSystemFontSize)
        status.textColor = .secondaryLabelColor
        let content = NSView()
        for v in [toolbar, separator, scroll, bottomSeparator, status] {
            v.translatesAutoresizingMaskIntoConstraints = false
            content.addSubview(v)
        }
        NSLayoutConstraint.activate([
            toolbar.topAnchor.constraint(equalTo: content.topAnchor),
            toolbar.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            toolbar.trailingAnchor.constraint(lessThanOrEqualTo: content.trailingAnchor),
            separator.topAnchor.constraint(equalTo: toolbar.bottomAnchor),
            separator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            separator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: separator.bottomAnchor),
            scroll.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomSeparator.topAnchor),
            bottomSeparator.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            bottomSeparator.trailingAnchor.constraint(equalTo: content.trailingAnchor),
            status.topAnchor.constraint(equalTo: bottomSeparator.bottomAnchor, constant: 4),
            status.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 12),
            status.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -4),
        ])
        window.contentView = content
        window.initialFirstResponder = textView
        lineNumbers = LineNumberView(textView: textView)
        NotificationCenter.default.addObserver(self, selector: #selector(zoomChanged),
                                               name: NSScrollView.didEndLiveMagnifyNotification, object: scroll)
        scroll.contentView.postsBoundsChangedNotifications = true
        scroll.contentView.postsFrameChangedNotifications = true
        for name in [NSView.boundsDidChangeNotification, NSView.frameDidChangeNotification] {
            NotificationCenter.default.addObserver(self, selector: #selector(fitTextWidth), name: name, object: scroll.contentView)
        }
        updateTitle()
        recount()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Aba vazia que nunca veio de arquivo (pode ser reaproveitada ao abrir um arquivo).
    var isBlank: Bool { textView.string.isEmpty && fileURL == nil }

    func load(_ text: NSAttributedString, from url: URL) {
        textView.textStorage?.setAttributedString(text)
        if textView.string.isEmpty { textView.typingAttributes = NoteFormat.defaultAttributes }
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        fileURL = url
        changedSinceFileSave = false
        updateTitle()
        lineNumbers.textChanged()
        recount()
        saveNow()
    }

    func saveNow() {
        saveTimer?.invalidate()
        saveTimer = nil
        app?.store.saveText(textView.attributedString(), id: id)
        app?.saveState()
    }

    // MARK: Toolbar

    private func makeToolbar() -> NSView {
        let bold = NSButton(image: NSImage(systemSymbolName: "bold", accessibilityDescription: "Negrito")!,
                            target: self, action: #selector(toggleBold(_:)))
        bold.toolTip = "Negrito (⌘B)"
        let list = NSButton(image: NSImage(systemSymbolName: "list.bullet", accessibilityDescription: "Marcadores")!,
                            target: self, action: #selector(toggleBullets(_:)))
        list.toolTip = "Marcadores (⇧⌘L)"

        var views: [NSView] = [bold, list]
        for (i, entry) in NoteFormat.palette.enumerated() {
            // O "Padrão" aparece com a cor do texto do sistema, pra bater com o editor no modo escuro.
            let shown = i == 0 ? NSColor.labelColor : entry.color
            let button = NSButton(image: Self.swatch(shown), target: self, action: #selector(applyColor(_:)))
            button.isBordered = false
            button.tag = i
            button.toolTip = entry.name
            views.append(button)
        }
        let stack = NSStackView(views: views)
        stack.spacing = 8
        stack.setCustomSpacing(18, after: list)
        stack.edgeInsets = NSEdgeInsets(top: 6, left: 10, bottom: 6, right: 10)
        return stack
    }

    private static func swatch(_ color: NSColor) -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            let circle = NSBezierPath(ovalIn: rect.insetBy(dx: 2, dy: 2))
            color.setFill()
            circle.fill()
            NSColor.separatorColor.setStroke()
            circle.stroke()
            return true
        }
    }

    // MARK: Ações (menus e botões)

    @objc func toggleBold(_ sender: Any?) { textView.toggleBoldFormatting() }
    @objc func toggleBullets(_ sender: Any?) { textView.toggleBullets() }

    @objc func applyColor(_ sender: NSButton) {
        textView.applyTextColor(NoteFormat.palette[sender.tag].color)
        window?.makeFirstResponder(textView)
    }

    /// ⌘W. Não usa performClose, que "aperta" o botão vermelho e fecharia o app.
    @objc func closeTab(_ sender: Any?) {
        guard let window, windowShouldClose(window) else { return }
        window.close()
    }

    @objc func saveNote(_ sender: Any?) {
        guard let url = fileURL else { return saveNoteAs(sender) }
        write(to: url)
    }

    @objc func saveNoteAs(_ sender: Any?) {
        guard let window else { return }
        let panel = NSSavePanel()
        let popup = NSPopUpButton(frame: .zero, pullsDown: false)
        popup.addItems(withTitles: Self.saveFormats.map(\.title))
        let ext = textView.attributedString().hasImages ? "rtfd" : fileURL?.pathExtension.lowercased()
        popup.selectItem(at: ext == "rtfd" ? 2 : ext == "txt" ? 1 : 0)
        popup.target = self
        popup.action = #selector(saveFormatChanged(_:))
        let accessory = NSStackView(views: [NSTextField(labelWithString: "Formato:"), popup])
        accessory.edgeInsets = NSEdgeInsets(top: 8, left: 8, bottom: 8, right: 8)
        panel.accessoryView = accessory
        let format = Self.saveFormats[popup.indexOfSelectedItem]
        panel.allowedContentTypes = [format.type]
        let base = fileURL?.deletingPathExtension().lastPathComponent ?? firstLineTitle() ?? "Nota"
        panel.nameFieldStringValue = base.replacingOccurrences(of: "/", with: "-")
            .replacingOccurrences(of: ":", with: "-") + "." + format.type.preferredFilenameExtension!
        savePanel = panel
        panel.beginSheetModal(for: window) { [weak self] response in
            guard response == .OK, let url = panel.url else { return }
            self?.write(to: url)
        }
    }

    /// RTF guarda a formatação; .txt é texto puro; RTFD guarda a formatação e as imagens.
    private static let saveFormats: [(title: String, type: UTType)] = [
        ("RTF (com formatação)", .rtf), ("Texto puro (.txt), sem formatação", .plainText),
        ("RTFD (com formatação e imagens)", .rtfd),
    ]

    @objc private func saveFormatChanged(_ popup: NSPopUpButton) {
        guard let panel = savePanel else { return }
        let type = Self.saveFormats[popup.indexOfSelectedItem].type
        panel.allowedContentTypes = [type]
        let name = (panel.nameFieldStringValue as NSString).deletingPathExtension
        panel.nameFieldStringValue = name + "." + type.preferredFilenameExtension!
    }

    /// .rtfd guarda tudo; .rtf guarda a formatação; qualquer outra extensão (.txt) é salva como texto puro.
    private func write(to url: URL) {
        var text = textView.attributedString()
        let ext = url.pathExtension.lowercased()
        let losesImages = ext != "rtfd" && text.hasImages
        if losesImages {
            guard confirmSavingWithoutImages(ext) else { return }
            text = text.withoutImages
        }
        do {
            if ext == "rtfd" {
                try text.writeRTFD(to: url)
            } else if ext == "rtf" {
                let data = try text.data(from: NSRange(location: 0, length: text.length),
                                         documentAttributes: [.documentType: NSAttributedString.DocumentType.rtf])
                try data.write(to: url, options: .atomic)
            } else {
                try text.string.write(to: url, atomically: true, encoding: .utf8)
            }
            fileURL = url
            changedSinceFileSave = losesImages  // fechar a aba ainda perderia as imagens, então continua pedindo confirmação
            updateTitle()
            saveNow()
        } catch {
            if let window { NSAlert(error: error).beginSheetModal(for: window) }
        }
    }

    private func confirmSavingWithoutImages(_ ext: String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Salvar sem as imagens?"
        alert.informativeText = "Arquivos .\(ext) não guardam imagens. Para levar as imagens junto, use “Salvar como…” "
            + "e escolha RTFD. Nesta aba, elas continuam."
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Salvar sem imagens")
        return alert.runModal() == .alertSecondButtonReturn
    }

    // MARK: Zoom

    @objc func zoomIn(_ sender: Any?) { setZoom(zoom + 0.1) }
    @objc func zoomOut(_ sender: Any?) { setZoom(zoom - 0.1) }
    @objc func zoomReset(_ sender: Any?) { setZoom(1) }

    private var zoom: CGFloat { textView.enclosingScrollView?.magnification ?? 1 }

    private func setZoom(_ value: CGFloat) {
        textView.enclosingScrollView?.magnification = (value * 10).rounded() / 10
        zoomChanged()
    }

    @objc private func zoomChanged() { updateStatus() }

    /// Com zoom, a área visível muda de largura sem a janela mudar; o editor acompanha essa largura
    /// para o texto continuar quebrando dentro da tela. Mudar a largura faz a área visível avisar de novo,
    /// e com zoom quebrado (110%) o AppKit arredonda a largura para o pixel; daí a tolerância e a trava.
    @objc private func fitTextWidth() {
        guard !fittingWidth, let width = textView.enclosingScrollView?.contentView.bounds.width,
              abs(textView.frame.width - width) > 0.5 else { return }
        fittingWidth = true
        defer { fittingWidth = false }
        textView.setFrameSize(NSSize(width: width, height: textView.frame.height))
    }

    // MARK: Contagem (rodapé)

    /// Caracteres (sem contar as quebras de linha e as imagens) e palavras.
    static func counts(_ s: String) -> (chars: Int, words: Int) {
        var words = 0
        s.enumerateSubstrings(in: s.startIndex..., options: [.byWords, .substringNotRequired]) { _, _, _, _ in words += 1 }
        return (s.lazy.filter { !$0.isNewline && String($0) != NoteImage.placeholder }.count, words)
    }

    private func recount() {
        countTimer?.invalidate()
        countTimer = nil
        docCounts = Self.counts(textView.string)
        updateStatus()
    }

    /// "1.234 caracteres · 210 palavras"; com texto selecionado, conta só a seleção.
    private func updateStatus() {
        func plural(_ n: Int, _ one: String, _ many: String) -> String { "\(n.formatted()) \(n == 1 ? one : many)" }
        let selection = textView.selectedRange()
        let c = selection.length > 0 ? Self.counts((textView.string as NSString).substring(with: selection)) : docCounts
        var parts = [plural(c.chars, "caractere", "caracteres"), plural(c.words, "palavra", "palavras")]
        if selection.length > 0 { parts[0] = "Seleção: " + parts[0] }
        if abs(zoom - 1) > 0.01 { parts.append("Zoom \(Int((zoom * 100).rounded()))%") }
        status.stringValue = parts.joined(separator: " · ")
    }

    // MARK: Título

    private func firstLineTitle() -> String? {
        let line = textView.string.split(whereSeparator: \.isNewline).lazy
            .map { $0.replacingOccurrences(of: NoteImage.placeholder, with: "").trimmingCharacters(in: .whitespaces) }
            .first { !$0.isEmpty && $0 != NoteFormat.bullet.trimmingCharacters(in: .whitespaces) }
        guard var line else { return nil }
        if line.hasPrefix(NoteFormat.bullet) { line.removeFirst(NoteFormat.bullet.count) }
        return String(line.prefix(40))
    }

    private func updateTitle() {
        window?.title = fileURL?.lastPathComponent ?? firstLineTitle() ?? "Nova nota"
        window?.isDocumentEdited = fileURL != nil && changedSinceFileSave
    }

    // MARK: NSTextViewDelegate

    func textDidChange(_ notification: Notification) {
        changedSinceFileSave = true
        updateTitle()
        lineNumbers.textChanged()
        // Recontar a nota inteira a cada tecla pesaria em notas grandes; espera uma pausa curta.
        countTimer?.invalidate()
        countTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: false) { [weak self] _ in self?.recount() }
        saveTimer?.invalidate()
        saveTimer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: false) { [weak self] _ in self?.saveNow() }
    }

    func textViewDidChangeSelection(_ notification: Notification) { updateStatus() }

    func textView(_ textView: NSTextView, doCommandBy selector: Selector) -> Bool {
        guard selector == #selector(NSResponder.insertNewline(_:)) else { return false }
        return textView.handleNewlineInBulletList()
    }

    /// O "Colar" do menu de contexto também cola sem a formatação de fora (igual ao ⌘V).
    func textView(_ view: NSTextView, menu: NSMenu, for event: NSEvent, at charIndex: Int) -> NSMenu? {
        menu.items.first { $0.action == #selector(NSText.paste(_:)) }?.action = #selector(NSTextView.pasteAsPlainText(_:))
        if let index = textView.imageIndex(at: event) {
            let copy = NSMenuItem(title: "Copiar imagem", action: #selector(copyImage(_:)), keyEquivalent: "")
            let save = NSMenuItem(title: "Salvar imagem…", action: #selector(saveImage(_:)), keyEquivalent: "")
            for item in [copy, save] {
                item.target = self
                item.tag = index
            }
            menu.items.insert(contentsOf: [copy, save, .separator()], at: 0)
        }
        return menu
    }

    @objc private func copyImage(_ sender: NSMenuItem) {
        textView.setSelectedRange(NSRange(location: sender.tag, length: 1))
        textView.copy(sender)
    }

    /// Salva o arquivo da imagem exatamente como entrou na nota.
    @objc private func saveImage(_ sender: NSMenuItem) {
        guard let window, let image = textView.image(at: sender.tag),
              let data = image.fileWrapper?.regularFileContents else { return }
        let panel = NSSavePanel()
        panel.nameFieldStringValue = NoteImage.fileName(image)
        panel.beginSheetModal(for: window) { response in
            guard response == .OK, let url = panel.url else { return }
            do { try data.write(to: url, options: .atomic) } catch { NSAlert(error: error).beginSheetModal(for: window) }
        }
    }

    // MARK: NSTextStorageDelegate

    /// Todo texto que entra (colado, arrastado, aberto de arquivo) fica só com negrito, cores da paleta e imagens.
    func textStorage(_ textStorage: NSTextStorage, willProcessEditing editedMask: NSTextStorageEditActions,
                     range editedRange: NSRange, changeInLength delta: Int) {
        guard editedMask.contains(.editedCharacters) else { return }
        textStorage.enumerateAttributes(in: editedRange) { attrs, range, _ in
            textStorage.setAttributes(NoteFormat.clean(attrs), range: range)
            if let attachment = attrs[.attachment] as? NSTextAttachment, !(attachment.attachmentCell is NoteImageCell),
               let image = attachment.fileWrapper?.regularFileContents.flatMap(NSImage.init(data:)) {
                attachment.attachmentCell = NoteImageCell(imageCell: image)
            }
        }
    }

    // MARK: NSWindowDelegate

    /// Fechar a aba (⌘W ou o x da aba) apaga a nota; pede confirmação se houver texto que não está salvo em arquivo.
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        let hasText = !textView.string.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard hasText, fileURL == nil || changedSinceFileSave else { return true }
        let alert = NSAlert()
        alert.messageText = "Fechar esta aba?"
        alert.informativeText = fileURL == nil
            ? "O conteúdo desta aba não foi salvo em arquivo e será apagado."
            : "As alterações desde o último salvamento serão perdidas."
        alert.addButton(withTitle: "Cancelar")
        alert.addButton(withTitle: "Apagar").hasDestructiveAction = true
        return alert.runModal() == .alertSecondButtonReturn
    }

    func windowWillClose(_ notification: Notification) {
        saveTimer?.invalidate()
        app?.noteClosed(self)
    }
}

/// O editor. Soltar arquivos .txt/.rtf/.rtfd nele abre cada um numa aba (em vez de colar o caminho no texto);
/// imagens coladas ou soltas entram na nota.
final class NoteTextView: NSTextView {
    var onDropFiles: (([URL]) -> Void)?
    var pasteboard = NSPasteboard.general

    /// Trecho com imagens copiado do próprio Bloquinho. Sem isso, recortar e colar perderia as imagens.
    private static let noteType = NSPasteboard.PasteboardType("com.bloquinho.nota")
    /// O NSTextView ainda usa o nome antigo do tipo de texto.
    private static let oldStringType = NSPasteboard.PasteboardType("NSStringPboardType")

    // MARK: Colar

    /// ⌘V: imagens entram na nota; texto entra limpo.
    override func pasteAsPlainText(_ sender: Any?) {
        if pasteboard.availableType(from: [Self.noteType]) != nil {
            _ = readSelection(from: pasteboard, type: Self.noteType)
        } else if let images = NoteImage.read(from: pasteboard) {
            insert(images, at: selectedRange())
        } else {
            super.pasteAsPlainText(sender)
        }
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(pasteAsPlainText(_:)), NoteImage.canRead(from: pasteboard) { return true }
        return super.validateUserInterfaceItem(item)
    }

    private func insert(_ text: NSAttributedString, at range: NSRange) {
        guard shouldChangeText(in: range, replacementString: text.string) else { return }
        textStorage?.replaceCharacters(in: range, with: text)
        didChangeText()
        setSelectedRange(NSRange(location: range.location + text.length, length: 0))
        scrollRangeToVisible(selectedRange())
    }

    // MARK: Copiar (⌘C, ⌘X e arrastar)

    private var selectedText: NSAttributedString { attributedString().attributedSubstring(from: selectedRange()) }

    /// Uma imagem sozinha é copiada como imagem, para colar em qualquer app.
    override var writablePasteboardTypes: [NSPasteboard.PasteboardType] {
        guard selectedText.hasImages else { return super.writablePasteboardTypes }
        return [Self.noteType] + (selectedRange().length == 1 ? [.png] : super.writablePasteboardTypes)
    }

    override func writeSelection(to pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        let text = selectedText
        guard text.hasImages else { return super.writeSelection(to: pboard, type: type) }
        switch type {
        case Self.noteType:
            guard let data = text.rtfd(from: NSRange(location: 0, length: text.length), documentAttributes: [:])
            else { return false }
            return pboard.setData(data, forType: type)
        case .png:
            guard let image = image(at: selectedRange().location), let data = image.fileWrapper?.regularFileContents,
                  let png = NoteImage.fileName(image).lowercased().hasSuffix(".png")
                    ? data : NSImage(data: data)?.tiffRepresentation.flatMap(NoteImage.png)
            else { return false }
            return pboard.setData(png, forType: type)
        case .string, Self.oldStringType:
            return pboard.setString(text.withoutImages.string, forType: type)
        default:
            return super.writeSelection(to: pboard, type: type)
        }
    }

    override var readablePasteboardTypes: [NSPasteboard.PasteboardType] { [Self.noteType] + super.readablePasteboardTypes }

    override func readSelection(from pboard: NSPasteboard, type: NSPasteboard.PasteboardType) -> Bool {
        guard type == Self.noteType else { return super.readSelection(from: pboard, type: type) }
        guard let data = pboard.data(forType: type), let text = NSAttributedString(rtfd: data, documentAttributes: nil)
        else { return false }
        insert(text, at: selectedRange())
        return true
    }

    // MARK: Soltar

    override var acceptableDragTypes: [NSPasteboard.PasteboardType] {
        super.acceptableDragTypes + [Self.noteType, .fileURL, .png, .tiff]
    }

    /// O NSTextView recusa imagem que não seja arquivo (arrastada de um navegador, por exemplo).
    private func accepting(_ operation: NSDragOperation, _ sender: NSDraggingInfo) -> NSDragOperation {
        operation.isEmpty && NoteImage.canRead(from: sender.draggingPasteboard) ? .copy : operation
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepting(super.draggingEntered(sender), sender)
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        accepting(super.draggingUpdated(sender), sender)
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let dragged = sender.draggingPasteboard
        guard dragged.availableType(from: [Self.noteType]) == nil else { return super.performDragOperation(sender) }
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true,
            .urlReadingContentsConformToTypes: [UTType.plainText, .rtf, .rtfd].map(\.identifier),
        ]
        let urls = dragged.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        let images = NoteImage.read(from: dragged)
        guard !urls.isEmpty || images != nil else { return super.performDragOperation(sender) }
        if let images {
            let index = characterIndexForInsertion(at: convert(sender.draggingLocation, from: nil))
            insert(images, at: NSRange(location: index, length: 0))
        }
        if !urls.isEmpty { onDropFiles?(urls) }
        return true
    }

    // MARK: Imagem sob o mouse

    func image(at index: Int) -> NSTextAttachment? {
        guard let storage = textStorage, index < storage.length else { return nil }
        return storage.attribute(.attachment, at: index, effectiveRange: nil) as? NSTextAttachment
    }

    func imageIndex(at event: NSEvent) -> Int? {
        guard let lm = layoutManager, let container = textContainer, lm.numberOfGlyphs > 0 else { return nil }
        let origin = textContainerOrigin
        var point = convert(event.locationInWindow, from: nil)
        point.x -= origin.x
        point.y -= origin.y
        let glyph = lm.glyphIndex(for: point, in: container)
        let index = lm.characterIndexForGlyph(at: glyph)
        let rect = lm.boundingRect(forGlyphRange: NSRange(location: glyph, length: 1), in: container)
        return rect.contains(point) && image(at: index) != nil ? index : nil
    }
}
