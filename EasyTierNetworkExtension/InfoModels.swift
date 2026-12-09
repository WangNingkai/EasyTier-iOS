import Foundation

struct RunningInfo: Decodable {
    var myNodeInfo: RunningNodeInfo?
    var routes: [RunningRoute]

    enum CodingKeys: String, CodingKey {
        case myNodeInfo = "my_node_info"
        case routes
    }
}

extension RunningInfo {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        myNodeInfo = try container.decodeIfPresent(RunningNodeInfo.self, forKey: .myNodeInfo)
        // Protobuf JSON omits the route list when no peers are known yet.
        routes = try container.decodeIfPresent([RunningRoute].self, forKey: .routes) ?? []
    }
}

struct RunningNodeInfo: Decodable {
    var virtualIPv4: RunningIPv4CIDR?
    var virtualIPv6: RunningIPv6CIDR?

    enum CodingKeys: String, CodingKey {
        case virtualIPv4 = "virtual_ipv4"
        case virtualIPv6 = "virtual_ipv6"
    }
}

struct RunningRoute: Decodable {
    var proxyCIDRs: [String]

    enum CodingKeys: String, CodingKey {
        case proxyCIDRs = "proxy_cidrs"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // Protobuf JSON omits empty lists for peers without advertised subnets.
        proxyCIDRs = try container.decodeIfPresent([String].self, forKey: .proxyCIDRs) ?? []
    }
}

struct RunningIPv4CIDR: Decodable, Hashable {
    var address: RunningIPv4Addr
    var networkLength: Int

    init?(from string: String) {
        // Expect CIDR notation like "192.168.1.10/24"
        let toParsed = string.contains("/") ? string : string + "/32"
        let parts = toParsed.split(separator: "/")
        guard parts.count == 2,
              let addr = RunningIPv4Addr(from: String(parts[0])),
              let length = Int(parts[1]),
              (0...32).contains(length) else {
            return nil
        }
        self.address = addr
        self.networkLength = length
    }
    
    init(address: RunningIPv4Addr, length: Int) {
        self.address = address
        networkLength = length
    }

    enum CodingKeys: String, CodingKey {
        case address
        case networkLength = "network_length"
    }
}

struct RunningIPv4Addr: Decodable, Hashable {
    var addr: UInt32
    
    init(addr: UInt32) {
        self.addr = addr
    }

    init?(from string: String) {
        // Expect dotted-quad IPv4, e.g., "192.168.1.10"
        let parts = string.split(separator: ".")
        guard parts.count == 4 else { return nil }
        var bytes = [UInt32]()
        bytes.reserveCapacity(4)
        for p in parts {
            guard let val = UInt32(p), val <= 255 else { return nil }
            bytes.append(val)
        }
        // Pack into network-order (big-endian) 32-bit integer
        self.addr = (bytes[0] << 24) | (bytes[1] << 16) | (bytes[2] << 8) | bytes[3]
    }

    var description: String {
        let ip = addr
        return "\((ip >> 24) & 0xFF).\((ip >> 16) & 0xFF).\((ip >> 8) & 0xFF).\(ip & 0xFF)"
    }
}

// Restore omitted protobuf scalar defaults, matching the main app's status models.
extension RunningIPv4CIDR {
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        address = try container.decode(RunningIPv4Addr.self, forKey: .address)
        networkLength = try container.decodeIfPresent(Int.self, forKey: .networkLength) ?? 0
    }
}

extension RunningIPv4Addr {
    private enum CodingKeys: String, CodingKey { case addr }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        addr = try container.decodeIfPresent(UInt32.self, forKey: .addr) ?? 0
    }
}

struct RunningIPv6Addr: Decodable, Hashable {
    var part1: UInt32
    var part2: UInt32
    var part3: UInt32
    var part4: UInt32

    private enum CodingKeys: String, CodingKey { case part1, part2, part3, part4 }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        part1 = try container.decodeIfPresent(UInt32.self, forKey: .part1) ?? 0
        part2 = try container.decodeIfPresent(UInt32.self, forKey: .part2) ?? 0
        part3 = try container.decodeIfPresent(UInt32.self, forKey: .part3) ?? 0
        part4 = try container.decodeIfPresent(UInt32.self, forKey: .part4) ?? 0
    }

    var description: String {
        var addr = in6_addr()
        let p1 = part1.bigEndian
        let p2 = part2.bigEndian
        let p3 = part3.bigEndian
        let p4 = part4.bigEndian

        withUnsafeMutableBytes(of: &addr) { ptr in
            ptr.storeBytes(of: p1, toByteOffset: 0, as: UInt32.self)
            ptr.storeBytes(of: p2, toByteOffset: 4, as: UInt32.self)
            ptr.storeBytes(of: p3, toByteOffset: 8, as: UInt32.self)
            ptr.storeBytes(of: p4, toByteOffset: 12, as: UInt32.self)
        }

        var buffer = [UInt8](repeating: 0, count: Int(INET6_ADDRSTRLEN))
        if inet_ntop(AF_INET6, &addr, &buffer, socklen_t(INET6_ADDRSTRLEN)) != nil {
            return String(decoding: buffer.prefix(while: { $0 != 0 }), as: UTF8.self)
        }
        let parts = [part1, part2, part3, part4]
        let segments = parts.flatMap { part -> [UInt16] in
            [UInt16(part >> 16), UInt16(part & 0xFFFF)]
        }
        return segments.map { String(format: "%04x", $0) }.joined(separator: ":")
    }
}

struct RunningIPv6CIDR: Decodable, Hashable {
    var address: RunningIPv6Addr
    var networkLength: Int

    enum CodingKeys: String, CodingKey {
        case address
        case networkLength = "network_length"
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        address = try container.decode(RunningIPv6Addr.self, forKey: .address)
        networkLength = try container.decodeIfPresent(Int.self, forKey: .networkLength) ?? 0
    }
}

