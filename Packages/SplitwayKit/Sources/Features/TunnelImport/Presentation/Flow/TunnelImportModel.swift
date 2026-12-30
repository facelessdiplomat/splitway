import Foundation
import Observation
import TunnelImport
import TunnelLibrary

@MainActor
@Observable
public final class TunnelImportModel {
    public var preview: ImportPreviewModel?
    public var isPickingFiles = false
    private(set) var pickerFormat: ImportFileFormat?
    public private(set) var alert: TunnelImportAlert?
    public var qrScanner: QRScannerModel?
    private var scannedTexts: [String] = []

    private let actions: TunnelImportActions
    private let didImport: @MainActor () async -> Void

    public static var fallbackNames: ImportFallbackNames {
        ImportFallbackNames(
            pastedText: (try? TunnelName(String(localized: "Pasted tunnel", bundle: .module))) ?? .untitled,
            scannedCode: (try? TunnelName(String(localized: "Scanned tunnel", bundle: .module))) ?? .untitled
        )
    }

    public init(actions: TunnelImportActions, didImport: @escaping @MainActor () async -> Void) {
        self.actions = actions
        self.didImport = didImport
    }

    public func pickFiles(for format: ImportFileFormat? = nil) {
        pickerFormat = format
        isPickingFiles = true
    }

    public func importFiles(_ files: [URL], format: ImportFileFormat? = nil) async {
        let batch = await actions.fileReader.read(files)
        await showPreview(of: batch.payloads, unreadableFileNames: batch.unreadableFileNames, format: format)
    }

    #if os(macOS)
        public func pasteOutlineKey() async {
            do {
                guard let text = await actions.clipboard.text(),
                    let prepared = try await actions.prepareImport.outlineKey(text)
                else {
                    alert = .invalidOutlineClipboard
                    return
                }
                present(prepared)
            } catch {
                alert = .library(error)
            }
        }
    #endif

    public func importClipboard() async {
        let text = await actions.clipboard.text()
        await importPastedTexts(text.map { [$0] } ?? [])
    }

    public func importPastedTexts(_ texts: [String]) async {
        let payloads =
            texts
            .filter { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
            .map(ImportPayload.text)
        guard !payloads.isEmpty else {
            alert = .emptyClipboard
            return
        }
        await showPreview(of: payloads)
    }

    public func importDropped(_ payloads: [ImportPayload]) async {
        await showPreview(of: payloads)
    }

    public func scanQRCode() {
        qrScanner = QRScannerModel(
            cameraAccess: actions.cameraAccess,
            decoder: actions.qrCodeDecoder
        ) { [weak self] texts in
            self?.finishScanning(with: texts)
        }
    }

    public func previewScannedCodes() async {
        let texts = scannedTexts
        scannedTexts = []
        guard !texts.isEmpty else { return }
        await showPreview(of: texts.map(ImportPayload.qrCode))
    }

    public func dismissAlert() {
        alert = nil
    }

    private func finishScanning(with texts: [String]) {
        scannedTexts = texts
        qrScanner = nil
    }

    private func showPreview(
        of payloads: [ImportPayload], unreadableFileNames: [String] = [], format: ImportFileFormat? = nil
    ) async {
        do {
            let prepared = try await actions.prepareImport.execute(
                payloads, unreadableFileNames: unreadableFileNames, format: format)
            present(prepared)
        } catch {
            alert = .library(error)
        }
    }

    private func present(_ prepared: ImportPreview) {
        preview = ImportPreviewModel(preview: prepared, confirmImport: actions.confirmImport, didImport: didImport)
    }
}
