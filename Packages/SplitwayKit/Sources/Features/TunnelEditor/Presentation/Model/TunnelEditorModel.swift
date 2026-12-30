import AppRouting
import AppRoutingPresentation
import ApplicationCatalogPresentation
import Observation
import ServiceCatalogPresentation
import TunnelConfiguration
import TunnelEditor
import TunnelLibrary

@MainActor
@Observable
public final class TunnelEditorModel: Identifiable {
    public private(set) var draft: TunnelDraft
    public private(set) var mode = TunnelEditorMode.form
    public private(set) var rawText = "" {
        didSet { parsedText = TunnelProfile.parse(rawText) }
    }
    private var parsedText = TunnelProfile.parse("")
    public private(set) var isPrivateKeyRevealed = false
    public private(set) var isSaving = false
    public private(set) var isConfirmingRestart = false
    public private(set) var failure: TunnelEditorFailure?
    public internal(set) var applicationPicker: ApplicationPickerModel?
    public internal(set) var servicePicker: ServicePickerModel?
    public let routing: RoutingSectionModel

    private let editedTunnel: Tunnel?
    private let actions: TunnelEditorActions
    let applicationPickerActions: ApplicationPickerActions?
    let servicePickerActions: ServicePickerActions?
    private let didSave: @MainActor (Tunnel) async -> Void

    public init(
        newTunnelNamed name: String,
        routingPlatform: RoutingPlatform = .current,
        actions: TunnelEditorActions,
        applicationPicker: ApplicationPickerActions? = nil,
        servicePicker: ServicePickerActions? = nil,
        didSave: @escaping @MainActor (Tunnel) async -> Void
    ) {
        var draft = TunnelDraft(name: name, text: "")
        draft.generatePrivateKey()
        self.draft = draft
        editedTunnel = nil
        routing = RoutingSectionModel(policy: .default, platform: routingPlatform)
        self.actions = actions
        applicationPickerActions = applicationPicker
        servicePickerActions = servicePicker
        self.didSave = didSave
        isPrivateKeyRevealed = true
    }

    public init(
        editing tunnel: Tunnel,
        routingPlatform: RoutingPlatform = .current,
        actions: TunnelEditorActions,
        applicationPicker: ApplicationPickerActions? = nil,
        servicePicker: ServicePickerActions? = nil,
        didSave: @escaping @MainActor (Tunnel) async -> Void
    ) {
        draft = TunnelDraft(name: tunnel.name.description, text: tunnel.profile.text)
        editedTunnel = tunnel
        routing = RoutingSectionModel(policy: tunnel.routingPolicy, platform: routingPlatform)
        self.actions = actions
        applicationPickerActions = applicationPicker
        servicePickerActions = servicePicker
        self.didSave = didSave
    }

    public var isNewTunnel: Bool {
        editedTunnel == nil
    }

    public var validation: TunnelDraftValidation {
        switch mode {
        case .form: draft.validation
        case .text: .validating(name: draft.name, profile: parsedText.profile)
        }
    }

    public var canSave: Bool {
        let validation = validation
        return validation.problems.isEmpty && validation.profile != nil && !isSaving
    }

    public var textIssues: [ConfigurationIssue] {
        parsedText.issues
    }

    public func text(for field: TunnelDraftField) -> String {
        draft.text(for: field)
    }

    public func setText(_ text: String, for field: TunnelDraftField) {
        draft.setText(text, for: field)
    }

    public func problems(for field: TunnelDraftField) -> [TunnelDraftProblemReason] {
        validation.problems(for: field).map(\.reason)
    }

    @discardableResult
    public func addPeer() -> PeerDraftID {
        draft.addPeer()
    }

    public func removePeer(_ id: PeerDraftID) {
        draft.removePeer(id)
    }

    public func generatePrivateKey() {
        draft.generatePrivateKey()
        isPrivateKeyRevealed = true
    }

    public func revealPrivateKey() {
        isPrivateKeyRevealed = true
    }

    public func privateNetworkChoice() -> PrivateNetworkChoice {
        draft.privateNetworkChoice()
    }

    public func setExcludesPrivateNetworks(_ excludesPrivateNetworks: Bool) {
        draft.setExcludesPrivateNetworks(excludesPrivateNetworks)
    }

    public func showText() {
        guard mode == .form else { return }
        rawText = draft.text
        mode = .text
    }

    public func showForm() {
        guard mode == .text, canShowForm else { return }
        replaceForm(with: rawText)
    }

    func replaceForm(with text: String) {
        draft.replaceConfiguration(withText: text)
        rawText = ""
        mode = .form
    }

    public func setRawText(_ text: String) {
        rawText = text
    }

    public func save() async {
        guard canSave else { return }
        if let editedTunnel, await actions.activityProbe.isActive(editedTunnel.id) {
            if LiveRoutingChange.isPossible(from: editedTunnel, to: validation.profile, routedBy: routing.policy) {
                await performSave(.applyingRoutingPolicy)
            } else {
                isConfirmingRestart = true
            }
            return
        }
        await performSave(.keepingConnection)
    }

    public func confirmRestart() async {
        isConfirmingRestart = false
        await performSave(.restartingConnection)
    }

    public func cancelRestart() {
        isConfirmingRestart = false
    }

    public func dismissFailure() {
        failure = nil
    }

    private func performSave(_ connectionChange: TunnelEditorConnectionChange) async {
        let validation = validation
        guard let name = validation.name, let profile = validation.profile, !isSaving else { return }
        isSaving = true
        defer { isSaving = false }
        do {
            let saved: Tunnel
            if let editedTunnel {
                let proposed = Tunnel(id: editedTunnel.id, name: name, profile: profile, routingPolicy: routing.policy)
                guard try await actions.prepare(connectionChange, for: proposed) else {
                    isConfirmingRestart = true
                    return
                }
                saved = try await actions.save(proposed, replacing: editedTunnel, change: connectionChange)
            } else {
                saved = try await createTunnel(named: name, profile: profile)
            }
            await didSave(saved)
        } catch {
            failure = error
        }
    }

    private func createTunnel(named name: TunnelName, profile: TunnelProfile) async throws(TunnelEditorFailure)
        -> Tunnel
    {
        do {
            return try await actions.createTunnel.execute(name: name, profile: profile, routingPolicy: routing.policy)
        } catch {
            throw .saving(error)
        }
    }
}
