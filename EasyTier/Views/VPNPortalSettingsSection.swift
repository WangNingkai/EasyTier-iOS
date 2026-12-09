import SwiftUI

struct VPNPortalSettingsSection: View {
    @Binding var profile: NetworkProfile
    @State private var editingContext: ClientEditContext?

    private struct ClientEditContext: Identifiable {
        let id = UUID()
        let isNew: Bool
        let client: NetworkProfile.VPNPortalClient
    }

    private var groupNames: [String] {
        profile.acl?.aclV1.group.declares
            .map(\.groupName)
            .filter { !$0.isEmpty } ?? []
    }

    var body: some View {
        Section {
            Toggle(
                "vpn_portal_enable",
                isOn: Binding(
                    get: { profile.enableVPNPortal },
                    set: { enabled in
                        profile.enableVPNPortal = enabled
                        if enabled {
                            profile.ensureVPNPortalPrivateKey()
                        }
                    }
                )
            )

            if profile.enableVPNPortal {
                DisclosureGroup("vpn_portal_advanced") {
                    LabeledContent("vpn_portal_wireguard_listen") {
                        TextField(
                            "vpn_portal_wireguard_listen_placeholder",
                            text: $profile.vpnPortalWireguardListen,
                            prompt: Text("vpn_portal_wireguard_listen_placeholder")
                        )
                        .labelsHidden()
                        .font(.body.monospaced())
                        .multilineTextAlignment(.trailing)
                        .adaptiveNoTextInputAutocapitalization()
                        .autocorrectionDisabled()
                    }

                    LabeledContent("vpn_portal_wireguard_private_key") {
                        HStack(spacing: 8) {
                            TextField(
                                "vpn_portal_wireguard_private_key_placeholder",
                                text: $profile.vpnPortalWireguardPrivateKey,
                                prompt: Text("vpn_portal_wireguard_private_key_placeholder"),
                                axis: .vertical
                            )
                            .labelsHidden()
                            .font(.body.monospaced())
                            .multilineTextAlignment(.trailing)
                            .adaptiveNoTextInputAutocapitalization()
                            .autocorrectionDisabled()

                            Button {
                                profile.vpnPortalWireguardPrivateKey = NetworkProfile.generateCurve25519PrivateKey()
                            } label: {
                                Image(systemName: "arrow.clockwise")
                            }
                            .help("vpn_portal_regenerate_key")
#if os(macOS)
                            .buttonStyle(.borderless)
#endif
                        }
                    }
                }

                if profile.vpnPortalClients.isEmpty {
                    Text("vpn_portal_no_clients")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                ListEditor(
                    newItemTitle: "vpn_portal_add_client",
                    items: $profile.vpnPortalClients,
                    addItemFactory: {
                        NetworkProfile.VPNPortalClient(
                            name: "device-\(UUID().uuidString.prefix(8).lowercased())",
                            virtualIP: .init(ip: "", length: "24")
                        )
                    },
                    addItemAction: beginAddingClient,
                    showsAddButton: profile.vpnPortalClients.count < 64,
                    rowContent: { $client in
                        Button {
                            beginEditingClient(client)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(client.name)
                                        .foregroundStyle(.primary)
                                    if !client.virtualIP.cidrString.isEmpty {
                                        Text(client.virtualIP.cidrString)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                    }
                                    if !client.groups.isEmpty {
                                        Text(client.groups.joined(separator: ", "))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.caption.bold())
                                    .foregroundStyle(.tertiary)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                )
            }
        } header: {
            Text("vpn_portal_config")
        } footer: {
            Text("vpn_portal_setup_help")
        }
        .sheet(item: $editingContext) { context in
            let excludedID = context.isNew ? nil : context.client.id
            VPNPortalClientEditorSheet(
                client: context.client,
                isNew: context.isNew,
                existingNames: existingNames(excluding: excludedID),
                existingIPv4Addresses: existingIPv4Addresses(excluding: excludedID),
                hostStaticIPv4: hostStaticIPv4,
                groupNames: groupNames
            ) { savedClient in
                if context.isNew {
                    profile.vpnPortalClients.append(savedClient)
                } else if let index = profile.vpnPortalClients.firstIndex(where: { $0.id == savedClient.id }) {
                    profile.vpnPortalClients[index] = savedClient
                }
            }
        }
    }

    private func beginAddingClient() {
        let client = NetworkProfile.VPNPortalClient(
            name: "device-\(UUID().uuidString.prefix(8).lowercased())",
            virtualIP: .init(ip: "", length: "24")
        )
        editingContext = ClientEditContext(isNew: true, client: client)
    }

    private func beginEditingClient(_ client: NetworkProfile.VPNPortalClient) {
        editingContext = ClientEditContext(isNew: false, client: client)
    }

    private func existingNames(excluding id: UUID?) -> Set<String> {
        Set(
            profile.vpnPortalClients
                .filter { $0.id != id }
                .map { $0.name.trimmingCharacters(in: .whitespacesAndNewlines) }
        )
    }

    private func existingIPv4Addresses(excluding id: UUID?) -> Set<UInt32> {
        Set(
            profile.vpnPortalClients
                .filter { $0.id != id }
                .compactMap { NetworkProfile.VPNPortalClient.parseIPv4Address($0.virtualIP.ip) }
        )
    }

    private var hostStaticIPv4: UInt32? {
        profile.dhcp ? nil : NetworkProfile.VPNPortalClient.parseIPv4Address(profile.virtualIPv4.ip)
    }
}

private struct VPNPortalClientEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var client: NetworkProfile.VPNPortalClient
    let isNew: Bool
    let existingNames: Set<String>
    let existingIPv4Addresses: Set<UInt32>
    let hostStaticIPv4: UInt32?
    let groupNames: [String]
    let onSave: (NetworkProfile.VPNPortalClient) -> Void

    init(
        client: NetworkProfile.VPNPortalClient,
        isNew: Bool,
        existingNames: Set<String>,
        existingIPv4Addresses: Set<UInt32>,
        hostStaticIPv4: UInt32?,
        groupNames: [String],
        onSave: @escaping (NetworkProfile.VPNPortalClient) -> Void
    ) {
        _client = State(initialValue: client)
        self.isNew = isNew
        self.existingNames = existingNames
        self.existingIPv4Addresses = existingIPv4Addresses
        self.hostStaticIPv4 = hostStaticIPv4
        self.groupNames = groupNames
        self.onSave = onSave
    }

    private var trimmedName: String {
        client.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var validationError: NetworkProfile.VPNPortalClientValidationError? {
        client.validate(
            existingNames: existingNames,
            existingIPv4Addresses: existingIPv4Addresses,
            hostStaticIPv4: hostStaticIPv4
        )
    }

    private var visibleValidationMessage: LocalizedStringKey? {
        switch validationError {
        case .invalidName:
            return "vpn_portal_invalid_client_name"
        case .duplicateName:
            return "vpn_portal_duplicate_client"
        case .invalidVirtualIP:
            let ip = client.virtualIP.ip.trimmingCharacters(in: .whitespacesAndNewlines)
            let length = client.virtualIP.length.trimmingCharacters(in: .whitespacesAndNewlines)
            if !ip.isEmpty || (!length.isEmpty && NetworkProfile.VPNPortalClient.parseIPv4PrefixLength(length) == nil) {
                return "vpn_portal_invalid_virtual_ip"
            }
            return nil
        case .unusableVirtualIP:
            return "vpn_portal_unusable_virtual_ip"
        case .duplicateVirtualIP:
            return "vpn_portal_duplicate_virtual_ip"
        case .conflictsWithHostIP:
            return "vpn_portal_host_ip_conflict"
        case .emptyName, nil:
            return nil
        }
    }

    private var canSave: Bool {
        validationError == nil
    }

    private var groupOptions: [String] {
        Array(Set(groupNames + client.groups)).sorted()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("vpn_portal_client_name") {
                        TextField(
                            "vpn_portal_client_name_placeholder",
                            text: $client.name,
                            prompt: Text("vpn_portal_client_name_placeholder")
                        )
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .adaptiveNoTextInputAutocapitalization()
                        .autocorrectionDisabled()
                    }
                    LabeledContent("vpn_portal_client_virtual_ip") {
                        IPv4Field(ip: $client.virtualIP.ip, length: $client.virtualIP.length)
                    }
                } footer: {
                    if let visibleValidationMessage {
                        Text(visibleValidationMessage)
                            .foregroundStyle(.red)
                    }
                }

                if !groupOptions.isEmpty {
                    Section("vpn_portal_client_groups") {
                        ForEach(groupOptions, id: \.self) { groupName in
                            Toggle(
                                groupName,
                                isOn: Binding(
                                    get: { client.groups.contains(groupName) },
                                    set: { selected in
                                        if selected {
                                            if !client.groups.contains(groupName) {
                                                client.groups.append(groupName)
                                            }
                                        } else {
                                            client.groups.removeAll { $0 == groupName }
                                        }
                                    }
                                )
                            )
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "vpn_portal_add_client" : "vpn_portal_edit_client")
            .adaptiveNavigationBarTitleInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        client.name = trimmedName
                        client.virtualIP.ip = client.virtualIP.ip.trimmingCharacters(in: .whitespacesAndNewlines)
                        client.virtualIP.length = client.virtualIP.length.trimmingCharacters(in: .whitespacesAndNewlines)
                        onSave(client)
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(!canSave)
                }
            }
        }
    }
}
