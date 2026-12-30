#if os(macOS)
    import Foundation
    import TunnelConfiguration
    import TunnelCoreFramework
    import TunnelEngine

    public struct TunnelCoreProfileEngine: ProfileEngine {
        private static let queue = DispatchQueue(
            label: "Splitway.ProfileHandshake", qos: .userInitiated, attributes: .concurrent)

        public init() {}

        public func prepare(_ profile: TunnelProfile) async throws(TunnelEngineError) -> any PreparedProfile {
            guard !Task.isCancelled else { throw .deviceNotRunning }
            let result: Result<TunnelCorePreparedProfile, TunnelEngineError> = await withCheckedContinuation { reply in
                Self.queue.async {
                    reply.resume(returning: Result { () throws(TunnelEngineError) in try Self.connect(profile) })
                }
            }
            guard !Task.isCancelled else { throw .deviceNotRunning }
            return try result.get()
        }

        private static func connect(_ profile: TunnelProfile) throws(TunnelEngineError) -> TunnelCorePreparedProfile {
            let request = try ProfileRequest(profile)
            guard let document = try? JSONEncoder().encode(request), let json = String(bytes: document, encoding: .utf8)
            else { throw .configurationRejected }
            var handle: Int32 = 0
            var settings: UnsafeMutablePointer<CChar>?
            let status = json.withCString { text in
                tc_profile_prepare(text, &handle, &settings)
            }
            try TunnelEngineError.check(status)
            guard let settings else {
                _ = tc_profile_discard(handle)
                throw .internalFailure
            }
            defer { tc_free(settings) }
            do {
                return try TunnelCorePreparedProfile(handle: handle, settings: String(cString: settings))
            } catch {
                _ = tc_profile_discard(handle)
                throw .internalFailure
            }
        }
    }
#endif
