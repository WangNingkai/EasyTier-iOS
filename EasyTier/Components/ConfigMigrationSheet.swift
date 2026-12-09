import SwiftUI

struct ConfigMigrationSheet: View {
    @Environment(\.dismiss) private var dismiss
    let notice: ConfigMigrationNotice

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: notice.report.requiresAttention
                            ? "exclamationmark.triangle.fill"
                            : "arrow.triangle.2.circlepath.circle.fill")
                            .font(.title2)
                            .foregroundStyle(notice.report.requiresAttention ? Color.orange : Color.accentColor)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(notice.profileName)
                                .font(.headline)
                            Text("config_migration.summary")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                if !notice.report.attentionChanges.isEmpty {
                    Section("config_migration.attention_section") {
                        ForEach(notice.report.attentionChanges) { change in
                            changeRow(for: change)
                        }
                    }
                }

                if !notice.report.automaticChanges.isEmpty {
                    Section("config_migration.automatic_section") {
                        ForEach(notice.report.automaticChanges) { change in
                            changeRow(for: change)
                        }
                    }
                }
            }
            .formStyle(.grouped)
            .navigationTitle("config_migration.title")
            .adaptiveNavigationBarTitleInline()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("config_migration.done") {
                        dismiss()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }
#if os(macOS)
            .frame(minWidth: 420, minHeight: 320)
#endif
        }
    }

    @ViewBuilder
    private func changeRow(for change: ConfigMigrationChange) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: change.requiresAttention
                ? "exclamationmark.triangle.fill"
                : "checkmark.circle.fill")
                .foregroundStyle(change.requiresAttention ? Color.orange : Color.green)
                .padding(.top, 2)
            VStack(alignment: .leading, spacing: 4) {
                Text(titleKey(for: change))
                    .font(.body.weight(.medium))
                detailText(for: change)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }

    private func titleKey(for change: ConfigMigrationChange) -> LocalizedStringKey {
        switch change {
        case .compressionAlgorithm:
            return "config_migration.compression.title"
        case .aclEnums:
            return "config_migration.acl.title"
        case .magicDNSDomain:
            return "config_migration.magic_dns.title"
        case .encryptionAlgorithmAlias:
            return "config_migration.encryption_alias.title"
        case .configSourceWebhook:
            return "config_migration.source_webhook.title"
        case .vpnPortalLegacyCIDR:
            return "config_migration.vpn_portal.title"
        case .vpnPortalObsoleteCIDR:
            return "config_migration.vpn_portal_obsolete.title"
        }
    }

    private func detailText(for change: ConfigMigrationChange) -> Text {
        switch change {
        case .compressionAlgorithm:
            return Text("config_migration.compression.detail")
        case .aclEnums:
            return Text("config_migration.acl.detail")
        case .magicDNSDomain:
            return Text("config_migration.magic_dns.detail")
        case .encryptionAlgorithmAlias:
            return Text("config_migration.encryption_alias.detail")
        case .configSourceWebhook:
            return Text("config_migration.source_webhook.detail")
        case .vpnPortalLegacyCIDR:
            let hasCIDR = notice.report.legacyVPNPortalCIDR.map { !$0.isEmpty } ?? false
            if hasCIDR, let legacyCIDR = notice.report.legacyVPNPortalCIDR {
                let key = notice.report.generatedVPNPortalKey
                    ? String(localized: "config_migration.vpn_portal.detail_with_cidr")
                    : String(localized: "config_migration.vpn_portal.detail_preserved_key_with_cidr")
                return Text(String(format: key, legacyCIDR))
            }
            return Text(notice.report.generatedVPNPortalKey
                ? "config_migration.vpn_portal.detail"
                : "config_migration.vpn_portal.detail_preserved_key")
        case .vpnPortalObsoleteCIDR:
            if let legacyCIDR = notice.report.legacyVPNPortalCIDR, !legacyCIDR.isEmpty {
                return Text(String(
                    format: String(localized: "config_migration.vpn_portal_obsolete.detail_with_cidr"),
                    legacyCIDR
                ))
            }
            return Text("config_migration.vpn_portal_obsolete.detail")
        }
    }
}
