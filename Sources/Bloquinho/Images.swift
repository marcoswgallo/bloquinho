import AppKit
import UniformTypeIdentifiers

/// Imagens dentro da nota. Cada uma é um anexo com o arquivo original, que nunca é alterado; só o desenho encolhe.
enum NoteImage {
    /// O caractere que ocupa o lugar da imagem no texto.
    static let placeholder = "\u{FFFC}"

    static func attachment(data: Data, name: String) -> NSAttributedString? {
        guard NSImage(data: data) != nil else { return nil }
        let file = FileWrapper(regularFileWithContents: data)
        file.preferredFilename = name
        return NSAttributedString(attachment: NSTextAttachment(fileWrapper: file))
    }

    /// As imagens da área de transferência (ou do que foi arrastado): arquivos de imagem ou uma imagem copiada.
    /// Se vier junto com texto de verdade, vale o texto. (Navegadores mandam o endereço junto com a imagem.)
    static func read(from pasteboard: NSPasteboard) -> NSAttributedString? {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        let files = pasteboard.readObjects(forClasses: [NSURL.self], options: options) as? [URL] ?? []
        let images = NSMutableAttributedString()
        for url in files {
            guard let data = try? Data(contentsOf: url),
                  let image = attachment(data: data, name: url.lastPathComponent) else { continue }
            images.append(image)
        }
        if images.length > 0 { return images }

        guard canReadImageData(from: pasteboard) else { return nil }
        let png = pasteboard.data(forType: .png) ?? pasteboard.data(forType: .tiff).flatMap(Self.png)
        return png.flatMap { attachment(data: $0, name: "Imagem.png") }
    }

    /// Diz se há imagem para colar, sem ler os arquivos (usado para habilitar o "Colar").
    static func canRead(from pasteboard: NSPasteboard) -> Bool {
        let options: [NSPasteboard.ReadingOptionKey: Any] = [
            .urlReadingFileURLsOnly: true, .urlReadingContentsConformToTypes: [UTType.image.identifier],
        ]
        return pasteboard.canReadObject(forClasses: [NSURL.self], options: options) || canReadImageData(from: pasteboard)
    }

    private static func canReadImageData(from pasteboard: NSPasteboard) -> Bool {
        guard pasteboard.availableType(from: [.png, .tiff]) != nil else { return false }
        let text = (pasteboard.string(forType: .string) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let isAddress = !text.contains(where: \.isWhitespace) && URL(string: text)?.scheme != nil
        return text.isEmpty || isAddress
    }

    static func png(_ data: Data) -> Data? {
        NSBitmapImageRep(data: data)?.representation(using: .png, properties: [:])
    }

    /// Nome para salvar. Ao guardar duas imagens de mesmo nome, o macOS põe "1__#$!@%!#__" na frente de uma.
    static func fileName(_ attachment: NSTextAttachment) -> String {
        let name = attachment.fileWrapper?.preferredFilename ?? "Imagem.png"
        return name.replacingOccurrences(of: #"^(\d+__#\$!@%!#__)+"#, with: "", options: .regularExpression)
    }
}

/// Desenha a imagem no tamanho dela ou, se não couber, reduzida à largura do texto.
final class NoteImageCell: NSTextAttachmentCell {
    override func cellFrame(for textContainer: NSTextContainer, proposedLineFragment lineFrag: NSRect,
                            glyphPosition position: NSPoint, characterIndex charIndex: Int) -> NSRect {
        guard let size = image?.size, size.width > 0 else { return .zero }
        let available = max(1, textContainer.size.width - 2 * textContainer.lineFragmentPadding)
        let scale = min(1, available / size.width)
        return NSRect(x: 0, y: 0, width: size.width * scale, height: size.height * scale)
    }

    override func draw(withFrame cellFrame: NSRect, in controlView: NSView?, characterIndex charIndex: Int,
                       layoutManager: NSLayoutManager) {
        image?.draw(in: cellFrame, from: .zero, operation: .sourceOver, fraction: 1, respectFlipped: true, hints: nil)
        // A imagem cobre o fundo da seleção, então a marca de selecionada vai por cima.
        if let selection = (controlView as? NSTextView)?.selectedRange(), NSLocationInRange(charIndex, selection) {
            NSColor.selectedContentBackgroundColor.withAlphaComponent(0.3).setFill()
            cellFrame.fill(using: .sourceOver)
        }
    }
}

extension NSAttributedString {
    /// Lê um .rtfd já com as imagens na memória: o arquivo é regravado enquanto a nota está aberta, e desfazer
    /// precisa conseguir trazer de volta uma imagem que já saiu do disco.
    convenience init?(rtfdAt url: URL) {
        guard let package = try? FileWrapper(url: url, options: [.immediate, .withoutMapping]), package.isDirectory
        else { return nil }
        self.init(rtfdFileWrapper: package, documentAttributes: nil)
    }

    func writeRTFD(to url: URL, replacing original: URL? = nil) throws {
        guard let package = rtfdFileWrapper(from: NSRange(location: 0, length: length), documentAttributes: [:])
        else { throw CocoaError(.fileWriteUnknown) }
        try package.write(to: url, options: .atomic, originalContentsURL: original)
    }

    var hasImages: Bool { containsAttachments(in: NSRange(location: 0, length: length)) }

    var withoutImages: NSAttributedString {
        let copy = NSMutableAttributedString(attributedString: self)
        copy.mutableString.replaceOccurrences(of: NoteImage.placeholder, with: "",
                                              range: NSRange(location: 0, length: copy.length))
        return copy
    }
}
