import SwiftUI

struct DNSSettingsView: View {
    @Binding var profile: NetworkProfile

    var body: some View {
        Form {
            Section {
                Toggle("common_text.enable", isOn: $profile.enableMagicDNS)
                if profile.enableMagicDNS {
                    LabeledContent("tld_dns_zone") {
                        TextField(
                            "example.tld_dns_zone",
                            text: $profile.magicDNSTLD,
                            prompt: Text("example.tld_dns_zone")
                        )
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .adaptiveNoTextInputAutocapitalization()
                        .autocorrectionDisabled()
                    }
                }
            } header: {
                Text("magic_dns")
            } footer: {
                Text("magic_dns_help")
            }

            Section {
                ListEditor(
                    newItemTitle: "dns.add_zone",
                    items: $profile.dnsZones,
                    addItemFactory: { NetworkConfig.DNSConfig.Zone() },
                    rowContent: { $zone in
                        NavigationLink {
                            DNSZoneEditorView(zone: $zone)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(zone.origin.isEmpty ? String(localized: "dns.zone_origin_placeholder") : zone.origin)
                                        .foregroundStyle(zone.origin.isEmpty ? .secondary : .primary)
                                        .font(.body.monospaced())
                                    HStack(spacing: 6) {
                                        Text("\(zone.records?.count ?? 0)")
                                        Text("dns.records")
                                        if let ttl = zone.ttl {
                                            Text(verbatim: "•")
                                            Text(verbatim: "TTL \(ttl)s")
                                        }
                                    }
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                }
                                Spacer()
                            }
                        }
                    }
                )
            } header: {
                Text("dns.static_zones")
            } footer: {
                Text("dns.static_zones_help")
            }

            Section {
                Toggle("common_text.enable", isOn: $profile.enableOverrideDNS)
                if profile.enableOverrideDNS {
                    ListEditor(
                        newItemTitle: "common_text.add_dns",
                        items: $profile.overrideDNS,
                        addItemFactory: { "" },
                        rowContent: { dns in
                            HStack {
                                Text("address")
                                    .foregroundStyle(.secondary)
                                Spacer()
                                IPv4Field(ip: dns.text)
                            }
                        }
                    )
                }
            } header: {
                Text("override_dns")
            } footer: {
                Text("override_dns_help")
            }
        }
        .navigationTitle("dns_settings")
        .scrollDismissesKeyboard(.immediately)
        .formStyle(.grouped)
        .listEditingToolbar(
            isVisible: !profile.dnsZones.isEmpty || (profile.enableOverrideDNS && !profile.overrideDNS.isEmpty)
        )
    }
}

private struct DNSZoneEditorView: View {
    @Binding var zone: NetworkConfig.DNSConfig.Zone
    @State private var editingContext: RecordEditContext?

    private struct RecordEditContext: Identifiable {
        let id = UUID()
        let isNew: Bool
        let record: NetworkConfig.DNSConfig.Record
    }

    private var recordsBinding: Binding<[NetworkConfig.DNSConfig.Record]> {
        Binding(
            get: { zone.records ?? [] },
            set: { zone.records = $0.isEmpty ? nil : $0 }
        )
    }

    var body: some View {
        Form {
            Section {
                LabeledContent("dns.zone_origin") {
                    TextField(
                        "dns.zone_origin_placeholder",
                        text: $zone.origin,
                        prompt: Text("dns.zone_origin_placeholder")
                    )
                    .labelsHidden()
                    .font(.body.monospaced())
                    .multilineTextAlignment(.trailing)
                    .adaptiveNoTextInputAutocapitalization()
                    .autocorrectionDisabled()
                }
                LabeledContent("dns.zone_ttl") {
                    TextField(
                        "common_text.default",
                        text: optionalUInt32Binding($zone.ttl),
                        prompt: Text("common_text.default")
                    )
                    .labelsHidden()
                    .multilineTextAlignment(.trailing)
                    .numberKeyboardType()
                }
            }

            Section("dns.records") {
                ListEditor(
                    newItemTitle: "dns.add_record",
                    items: recordsBinding,
                    addItemFactory: { NetworkConfig.DNSConfig.Record() },
                    addItemAction: {
                        editingContext = RecordEditContext(isNew: true, record: .init())
                    },
                    rowContent: { $record in
                        Button {
                            editingContext = RecordEditContext(isNew: false, record: record)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 6) {
                                        Text(record.type.rawValue)
                                            .font(.caption.bold().monospaced())
                                            .padding(.horizontal, 6)
                                            .padding(.vertical, 2)
                                            .background(.secondary.opacity(0.15))
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                        Text(record.name.isEmpty ? "@" : record.name)
                                            .font(.body.monospaced())
                                            .foregroundStyle(.primary)
                                    }
                                    if let value = record.value, !value.isEmpty {
                                        Text(value)
                                            .font(.caption.monospaced())
                                            .foregroundStyle(.secondary)
                                            .lineLimit(2)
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
        }
        .navigationTitle(zone.origin.isEmpty ? String(localized: "dns.static_zones") : zone.origin)
        .scrollDismissesKeyboard(.immediately)
        .formStyle(.grouped)
        .listEditingToolbar(isVisible: !(zone.records ?? []).isEmpty)
        .sheet(item: $editingContext) { context in
            DNSRecordEditorSheet(
                record: context.record,
                isNew: context.isNew
            ) { savedRecord in
                var list = zone.records ?? []
                if context.isNew {
                    list.append(savedRecord)
                } else if let index = list.firstIndex(where: { $0.id == savedRecord.id }) {
                    list[index] = savedRecord
                }
                zone.records = list.isEmpty ? nil : list
            }
        }
    }
}

private struct DNSRecordEditorSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var record: NetworkConfig.DNSConfig.Record
    let isNew: Bool
    let onSave: (NetworkConfig.DNSConfig.Record) -> Void

    init(
        record: NetworkConfig.DNSConfig.Record,
        isNew: Bool,
        onSave: @escaping (NetworkConfig.DNSConfig.Record) -> Void
    ) {
        _record = State(initialValue: record)
        self.isNew = isNew
        self.onSave = onSave
    }

    private var trimmedName: String {
        record.name.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var trimmedValue: String {
        (record.value ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var valueBinding: Binding<String> {
        Binding(
            get: { record.value ?? "" },
            set: { record.value = $0.isEmpty ? nil : $0 }
        )
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    LabeledContent("dns.record_name") {
                        TextField(
                            "dns.record_name_placeholder",
                            text: $record.name,
                            prompt: Text("dns.record_name_placeholder")
                        )
                        .labelsHidden()
                        .font(.body.monospaced())
                        .multilineTextAlignment(.trailing)
                        .adaptiveNoTextInputAutocapitalization()
                        .autocorrectionDisabled()
                    }
                    LabeledContent("dns.record_type") {
                        Picker("dns.record_type", selection: $record.type) {
                            ForEach(NetworkConfig.DNSRecordType.configurableCases) { recordType in
                                Text(recordType.rawValue).tag(recordType)
                            }
                        }
                        .labelsHidden()
                    }
                    LabeledContent("dns.record_ttl") {
                        TextField(
                            "common_text.default",
                            text: optionalUInt32Binding($record.ttl),
                            prompt: Text("common_text.default")
                        )
                        .labelsHidden()
                        .multilineTextAlignment(.trailing)
                        .numberKeyboardType()
                    }
                }

                Section("dns.record_value") {
                    TextField(
                        "dns.record_value_placeholder",
                        text: valueBinding,
                        prompt: Text("dns.record_value_placeholder"),
                        axis: .vertical
                    )
                    .font(.body.monospaced())
                    .lineLimit(2...4)
                    .adaptiveNoTextInputAutocapitalization()
                    .autocorrectionDisabled()
                }
            }
            .formStyle(.grouped)
            .navigationTitle(isNew ? "dns.add_record" : "dns.edit_record")
            .adaptiveNavigationBarTitleInline()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("common.cancel") {
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button {
                        record.name = trimmedName
                        record.value = trimmedValue
                        onSave(record)
                        dismiss()
                    } label: {
                        Image(systemName: "checkmark")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(trimmedName.isEmpty || trimmedValue.isEmpty)
                }
            }
        }
    }
}

private func optionalUInt32Binding(_ binding: Binding<UInt32?>) -> Binding<String> {
    Binding(
        get: { binding.wrappedValue.map(String.init) ?? "" },
        set: { newValue in
            let trimmed = newValue.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.isEmpty {
                binding.wrappedValue = nil
            } else if let parsed = UInt32(trimmed) {
                binding.wrappedValue = parsed
            }
        }
    )
}
