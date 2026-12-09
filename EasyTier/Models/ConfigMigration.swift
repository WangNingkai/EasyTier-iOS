import Foundation

nonisolated enum ConfigMigrationChange: String, CaseIterable, Hashable, Identifiable {
    case compressionAlgorithm
    case aclEnums
    case magicDNSDomain
    case vpnPortalLegacyCIDR
    case vpnPortalObsoleteCIDR
    case configSourceWebhook
    case encryptionAlgorithmAlias

    var id: String { rawValue }

    var requiresAttention: Bool {
        self == .vpnPortalLegacyCIDR
    }
}

nonisolated struct ConfigMigrationReport: Equatable {
    var changes: [ConfigMigrationChange] = []
    var legacyVPNPortalCIDR: String?
    var generatedVPNPortalKey: Bool = false

    var isEmpty: Bool {
        changes.isEmpty
    }

    var requiresAttention: Bool {
        changes.contains(where: \.requiresAttention)
    }

    var automaticChanges: [ConfigMigrationChange] {
        changes.filter { !$0.requiresAttention }
    }

    var attentionChanges: [ConfigMigrationChange] {
        changes.filter(\.requiresAttention)
    }
}

nonisolated struct ConfigMigrationNotice: Identifiable, Equatable {
    let id = UUID()
    let profileName: String
    let report: ConfigMigrationReport
}

nonisolated struct LegacyConfigMigrationProbe: Decodable {
    let report: ConfigMigrationReport

    private enum CodingKeys: String, CodingKey {
        case flags
        case acl
        case vpnPortalConfig = "vpn_portal_config"
        case source
    }

    private struct FlagsProbe: Decodable {
        let hasNumericCompression: Bool
        let hasLegacyMagicDNSTLD: Bool
        let hasEncryptionAlias: Bool

        private enum CodingKeys: String, CodingKey {
            case dataCompressAlgo = "data_compress_algo"
            case tldDNSZone = "tld_dns_zone"
            case encryptionAlgorithm = "encryption_algorithm"
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            hasNumericCompression = (try? container.decode(Int.self, forKey: .dataCompressAlgo)) != nil
            if let rawTLD = try? container.decode(String.self, forKey: .tldDNSZone) {
                hasLegacyMagicDNSTLD = !rawTLD.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            } else {
                hasLegacyMagicDNSTLD = false
            }
            if let rawAlgo = try? container.decode(String.self, forKey: .encryptionAlgorithm) {
                let normalized = rawAlgo.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                hasEncryptionAlias = [
                    "openssl-aes-gcm",
                    "openssl-aes-256-gcm",
                    "openssl-chacha20",
                    "chacha20-poly1305",
                ].contains(normalized)
            } else {
                hasEncryptionAlias = false
            }
        }
    }

    private struct ACLProbe: Decodable {
        let hasNumericEnums: Bool

        private enum CodingKeys: String, CodingKey {
            case aclV1 = "acl_v1"
        }

        private struct ACLV1Probe: Decodable {
            let chains: [ChainProbe]?
        }

        private struct ChainProbe: Decodable {
            let hasNumericEnums: Bool

            private enum CodingKeys: String, CodingKey {
                case chainType = "chain_type"
                case defaultAction = "default_action"
                case rules
            }

            private struct RuleProbe: Decodable {
                let hasNumericEnums: Bool

                private enum CodingKeys: String, CodingKey {
                    case action
                    case protocolType = "protocol"
                }

                init(from decoder: Decoder) throws {
                    let container = try decoder.container(keyedBy: CodingKeys.self)
                    let hasNumericAction = (try? container.decode(Int.self, forKey: .action)) != nil
                    let hasNumericProtocol = (try? container.decode(Int.self, forKey: .protocolType)) != nil
                    hasNumericEnums = hasNumericAction || hasNumericProtocol
                }
            }

            init(from decoder: Decoder) throws {
                let container = try decoder.container(keyedBy: CodingKeys.self)
                let hasNumericChainType = (try? container.decode(Int.self, forKey: .chainType)) != nil
                let hasNumericDefaultAction = (try? container.decode(Int.self, forKey: .defaultAction)) != nil
                let rules = (try? container.decode([RuleProbe].self, forKey: .rules)) ?? []
                hasNumericEnums = hasNumericChainType
                    || hasNumericDefaultAction
                    || rules.contains(where: \.hasNumericEnums)
            }
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            let v1 = try? container.decode(ACLV1Probe.self, forKey: .aclV1)
            hasNumericEnums = v1?.chains?.contains(where: \.hasNumericEnums) ?? false
        }
    }

    private struct VPNPortalProbe: Decodable {
        let legacyClientCIDR: String?
        let isEnabled: Bool
        let hasPrivateKey: Bool
        let hasClients: Bool

        private struct EmptyElement: Decodable {}

        private enum CodingKeys: String, CodingKey {
            case enabled
            case clientCIDR = "client_cidr"
            case wireguardPrivateKey = "wireguard_private_key"
            case clients
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let raw = try? container.decode(String.self, forKey: .clientCIDR) {
                let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
                legacyClientCIDR = trimmed.isEmpty ? nil : trimmed
            } else {
                legacyClientCIDR = nil
            }
            isEnabled = (try? container.decode(Bool.self, forKey: .enabled)) ?? true
            if let rawKey = try? container.decode(String.self, forKey: .wireguardPrivateKey) {
                hasPrivateKey = !rawKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            } else {
                hasPrivateKey = false
            }
            hasClients = (try? container.decode([EmptyElement].self, forKey: .clients))?.isEmpty == false
        }
    }

    private struct SourceProbe: Decodable {
        let hasLegacyWebhook: Bool

        private enum CodingKeys: String, CodingKey {
            case source
        }

        init(from decoder: Decoder) throws {
            let container = try decoder.container(keyedBy: CodingKeys.self)
            if let raw = try? container.decode(String.self, forKey: .source) {
                hasLegacyWebhook = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() == "webhook"
            } else {
                hasLegacyWebhook = false
            }
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        var changes: [ConfigMigrationChange] = []
        var legacyVPNPortalCIDR: String?
        var generatedVPNPortalKey = false

        func appendUnique(_ change: ConfigMigrationChange) {
            if !changes.contains(change) {
                changes.append(change)
            }
        }

        if let flags = try? container.decodeIfPresent(FlagsProbe.self, forKey: .flags) {
            if flags.hasNumericCompression {
                appendUnique(.compressionAlgorithm)
            }
            if flags.hasLegacyMagicDNSTLD {
                appendUnique(.magicDNSDomain)
            }
            if flags.hasEncryptionAlias {
                appendUnique(.encryptionAlgorithmAlias)
            }
        }

        if let acl = try? container.decodeIfPresent(ACLProbe.self, forKey: .acl),
           acl.hasNumericEnums {
            appendUnique(.aclEnums)
        }

        if let portal = try? container.decodeIfPresent(VPNPortalProbe.self, forKey: .vpnPortalConfig),
           let clientCIDR = portal.legacyClientCIDR {
            legacyVPNPortalCIDR = clientCIDR
            generatedVPNPortalKey = portal.isEnabled && !portal.hasPrivateKey
            if !portal.isEnabled || (portal.hasPrivateKey && portal.hasClients) {
                appendUnique(.vpnPortalObsoleteCIDR)
            } else {
                appendUnique(.vpnPortalLegacyCIDR)
            }
        }

        if let source = try? container.decodeIfPresent(SourceProbe.self, forKey: .source),
           source.hasLegacyWebhook {
            appendUnique(.configSourceWebhook)
        }

        self.report = ConfigMigrationReport(
            changes: changes,
            legacyVPNPortalCIDR: legacyVPNPortalCIDR,
            generatedVPNPortalKey: generatedVPNPortalKey
        )
    }
}
