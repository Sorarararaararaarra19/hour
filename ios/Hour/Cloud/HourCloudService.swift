import SwiftUI
import CloudKit
import UIKit

struct HourCloudPeer: Identifiable {
    let origin: HourCloudOrigin
    let state: HourCloudState
    let storage: LibraryStorage
    var id: String { origin.id }
}

@MainActor
final class HourCloudService: ObservableObject {
    static let containerID = "iCloud.com.sorarararaararaarra19.hour"
    // Same atomic zone, unrelated roots. Only the shared-library hierarchy is
    // shared, never this whole zone or the private-library root.
    static let privateZone = "hour-library-v1"
    static let sharedZone = "hour-library-v1"
    @Published private(set) var enabled = HourPreferences.defaults.bool(forKey: "hour.cloud.enabled")
    @Published private(set) var personalSync = HourPreferences.defaults.bool(forKey: "hour.cloud.personal")
    @Published private(set) var busy = false
    @Published private(set) var message: String?
    @Published private(set) var lastSync: Date?
    @Published private(set) var peers: [HourCloudPeer] = []
    @Published var invitation: CKShare.Metadata?
    private var scheduled: Task<Void, Never>?
    private var queued = false
    private var generation = UUID()
    private var connection: CKContainer?

    var configured: Bool { Bundle.main.object(forInfoDictionaryKey: "HourCloudReady") as? Bool == true }
    private var isUITest: Bool {
        #if DEBUG
        ProcessInfo.processInfo.environment["HOUR_UI_TESTING"] == "1"
        #else
        false
        #endif
    }
    func container() throws -> CKContainer {
        guard configured, !isUITest else { throw HourCloudError.configurationRequired }
        if let connection { return connection }
        let container = CKContainer(identifier: Self.containerID)
        connection = container
        return container
    }
    func enablePersonal(store: EventStore) {
        guard configured, !isUITest else { message = HourCloudError.configurationRequired.localizedDescription; return }
        enabled = true; personalSync = true
        HourPreferences.defaults.set(true, forKey: "hour.cloud.enabled")
        HourPreferences.defaults.set(true, forKey: "hour.cloud.personal")
        schedule(store: store)
    }
    func stop() {
        generation = UUID(); scheduled?.cancel(); queued = false
        enabled = false; personalSync = false; peers = []
        HourPreferences.defaults.set(false, forKey: "hour.cloud.enabled")
        HourPreferences.defaults.set(false, forKey: "hour.cloud.personal")
        message = "iCloudへの接続を停止しました。端末内の記録とiCloud上のコピーは削除しません。"
    }
    func accountChanged() {
        stop(); connection = nil
        message = HourCloudError.changedAccount.localizedDescription
    }
    func schedule(store: EventStore) {
        guard enabled, configured, !isUITest else { return }
        if busy { queued = true; return }
        scheduled?.cancel()
        scheduled = Task {
            do { try await Task.sleep(nanoseconds: 1_500_000_000) } catch { return }
            await synchronize(store: store)
        }
    }
    private func verifiedOwner(_ container: CKContainer) async throws -> String {
        guard try await container.accountStatus() == .available else { throw HourCloudError.unavailableAccount }
        let owner = try await container.userRecordID().recordName
        let prior = HourPreferences.defaults.string(forKey: "hour.cloud.owner")
        guard prior == nil || prior == owner else { throw HourCloudError.changedAccount }
        HourPreferences.defaults.set(owner, forKey: "hour.cloud.owner")
        return owner
    }
    private func check(_ token: UUID) throws {
        guard generation == token, enabled, !Task.isCancelled else { throw CancellationError() }
    }
    private func zone(_ name: String) -> CKRecordZone.ID { CKRecordZone.ID(zoneName: name, ownerName: CKCurrentUserDefaultName) }
    private func root(_ name: String, zoneID: CKRecordZone.ID) -> CKRecord.ID { CKRecord.ID(recordName: name, zoneID: zoneID) }

    private func fetch(_ id: CKRecord.ID, database: CKDatabase) async throws -> (CKRecord, HourCloudSnapshot)? {
        let record: CKRecord
        do { record = try await database.record(for: id) }
        catch let error as CKError where error.code == .unknownItem { return nil }
        guard record.recordType == "HourArchive", let asset = record["payload"] as? CKAsset,
              let url = asset.fileURL, let revision = record["revision"] as? String,
              UUID(uuidString: revision) != nil else { throw HourCloudError.invalidSnapshot }
        let snapshot = try await Task.detached(priority: .utility) { try HourCloudSnapshot.read(url) }.value
        return (record, snapshot)
    }
    private func save(_ records: [CKRecord], database: CKDatabase) async throws -> [CKRecord] {
        let result = try await database.modifyRecords(saving: records, deleting: [], savePolicy: .ifServerRecordUnchanged, atomically: true)
        return try records.map { record in
            guard let item = result.saveResults[record.recordID] else { throw HourCloudError.invalidSnapshot }
            return try item.get()
        }
    }
    private func upload(_ snapshot: HourCloudSnapshot, record: CKRecord?, id: CKRecord.ID,
                        revision: String, database: CKDatabase, token: UUID, sharedRecord: CKRecord? = nil) async throws -> CKRecord {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".hour-cloud")
        let sharedURL = url.appendingPathExtension("shared")
        let hasSharedRecord = sharedRecord != nil
        defer { try? FileManager.default.removeItem(at: url); try? FileManager.default.removeItem(at: sharedURL) }
        try await Task.detached(priority: .utility) {
            try snapshot.encoded().write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            if hasSharedRecord {
                try snapshot.projectedForSharing().encoded().write(to: sharedURL, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
        }.value
        try check(token)
        let update = record ?? CKRecord(recordType: "HourArchive", recordID: id)
        update["payload"] = CKAsset(fileURL: url)
        update["revision"] = revision as CKRecordValue
        update["name"] = snapshot.state.displayName as CKRecordValue
        var records = [update]
        if let sharedRecord {
            sharedRecord["payload"] = CKAsset(fileURL: sharedURL)
            sharedRecord["revision"] = revision as CKRecordValue
            sharedRecord["name"] = snapshot.state.displayName as CKRecordValue
            records.append(sharedRecord)
        }
        guard let saved = try await save(records, database: database).first else { throw HourCloudError.invalidSnapshot }
        return saved
    }
    @discardableResult func synchronize(store: EventStore) async -> Bool {
        guard enabled, configured, !isUITest else { return false }
        guard !busy else { queued = true; return false }
        busy = true; message = nil
        let token = generation
        defer {
            busy = false
            if queued { queued = false; schedule(store: store) }
        }
        do {
            let container = try container()
            let owner = try await verifiedOwner(container)
            try check(token)
            let localDisk = try store.cloudDisk()
            if personalSync {
                let database = container.privateCloudDatabase
                _ = try await database.save(CKRecordZone(zoneID: zone(Self.privateZone)))
                try check(token)
                var anchor = try localDisk.loadAnchor(owner: owner)
                let local = try await store.cloudSnapshot()
                let id = root("private-library", zoneID: zone(Self.privateZone))
                let remote = try await fetch(id, database: database)
                try check(token)
                guard store.cloudState == local.state else { queued = true; return false }
                let revision = remote?.0["revision"] as? String
                let base = revision == anchor.pendingRevision && revision != nil ? anchor.pendingState : anchor.baseline
                if remote == nil && base != nil { throw HourCloudError.conflict }
                let merged: HourCloudSnapshot
                if let remote {
                    let state = try HourCloudState.merging(base: base, local: local.state, remote: remote.1.state)
                    merged = try HourCloudSnapshot.combining(state: state, local: local, remote: remote.1)
                } else { merged = local }
                // Apply before upload. Subsequent local edits then descend from
                // this exact state; no network callback overwrites those edits.
                try store.applyCloud(merged, expected: local.state)
                anchor.baseline = remote?.1.state
                anchor.pendingState = merged.state
                anchor.pendingRevision = UUID().uuidString
                try localDisk.saveAnchor(anchor)
                try check(token)
                let sharedID = root("shared-library", zoneID: zone(Self.sharedZone))
                let shared = try await fetch(sharedID, database: database)
                try check(token)
                let projected = try merged.projectedForSharing()
                let sharedChanged = shared != nil && (shared?.1.state != projected.state || shared?.1.photos != projected.photos)
                if remote?.1.state != merged.state || remote?.1.photos != merged.photos || sharedChanged {
                    // Both copies commit atomically against their server change
                    // tags; a stale device cannot republish an older private flag.
                    _ = try await upload(merged, record: remote?.0, id: id, revision: anchor.pendingRevision!, database: database, token: token,
                                         sharedRecord: shared?.0)
                }
                try check(token)
                anchor.baseline = merged.state; anchor.pendingState = nil; anchor.pendingRevision = nil
                try localDisk.saveAnchor(anchor)
            }
            try check(token)
            try await refreshPeers(container: container, disk: localDisk, token: token)
            try check(token)
            lastSync = Date()
            message = "iCloudの確認が完了しました。"
            return true
        } catch is CancellationError { }
        catch let error as CKError where error.code == .serverRecordChanged { message = HourCloudError.conflict.localizedDescription }
        catch {
            if case HourCloudError.changedAccount = error { stop() }
            message = error.localizedDescription
        }
        return false
    }
    func prepareInvitation(store: EventStore) async throws -> CKShare {
        guard enabled, personalSync, !busy else { throw HourCloudError.configurationRequired }
        guard await synchronize(store: store) else { throw HourCloudError.conflict }
        busy = true; defer {
            busy = false
            if queued { queued = false; schedule(store: store) }
        }
        let token = generation
        let container = try container()
        _ = try await verifiedOwner(container); try check(token)
        let snapshot = try await store.cloudSnapshot()
        try check(token)
        let database = container.privateCloudDatabase
        let privateID = root("private-library", zoneID: zone(Self.privateZone))
        guard let personal = try await fetch(privateID, database: database), personal.1.state == snapshot.state else {
            throw HourCloudError.conflict
        }
        let sharedID = root("shared-library", zoneID: zone(Self.sharedZone))
        let existing = try await fetch(sharedID, database: database)
        try check(token)
        if existing == nil {
            let sharedRoot = CKRecord(recordType: "HourArchive", recordID: sharedID)
            _ = try await upload(snapshot, record: personal.0, id: privateID, revision: UUID().uuidString,
                                 database: database, token: token, sharedRecord: sharedRoot)
        }
        try check(token)
        let record = try await database.record(for: root("shared-library", zoneID: zone(Self.sharedZone)))
        let share: CKShare
        if let reference = record.share {
            guard let found = try await database.record(for: reference.recordID) as? CKShare else { throw HourCloudError.invalidSnapshot }
            share = found
        } else { share = CKShare(rootRecord: record) }
        share.publicPermission = .none
        for participant in share.participants where participant.role != .owner { participant.permission = .readOnly }
        share[CKShare.SystemFieldKey.title] = "hour · \(snapshot.state.displayName)" as CKRecordValue
        try check(token)
        let saved = try await save([record, share], database: database)
        guard let result = saved.last as? CKShare else { throw HourCloudError.invalidSnapshot }
        return result
    }
    func acceptInvitation(store: EventStore) async {
        guard let metadata = invitation else { return }
        invitation = nil
        do {
            guard metadata.containerIdentifier == Self.containerID else { throw HourCloudError.invalidSnapshot }
            let container = try container()
            _ = try await verifiedOwner(container)
            let share = try await container.accept(metadata)
            guard share.currentUserParticipant?.permission == .readOnly else { throw HourCloudError.readOnly }
            // Accepting a partner's invitation never enables personal uploads.
            enabled = true; HourPreferences.defaults.set(true, forKey: "hour.cloud.enabled")
            await synchronize(store: store)
        } catch { message = error.localizedDescription }
    }
    private func refreshPeers(container: CKContainer, disk: CloudLocalStorage, token: UUID) async throws {
        let database = container.sharedCloudDatabase
        let zones = try await database.allRecordZones()
        try check(token)
        var next: [HourCloudPeer] = []
        for zone in zones where zone.zoneID.zoneName == Self.sharedZone {
            try check(token)
            let origin = HourCloudOrigin(owner: zone.zoneID.ownerName, zone: zone.zoneID.zoneName)
            let id = root("shared-library", zoneID: zone.zoneID)
            guard let remote = try await fetch(id, database: database) else { continue }
            // A shared-root payload must itself satisfy the privacy projection.
            let projected = try remote.1.projectedForSharing()
            guard projected.state == remote.1.state, projected.photos == remote.1.photos else { throw HourCloudError.invalidSnapshot }
            try check(token)
            let cache = disk.cache(for: origin)
            _ = try cache.applyingCloudSnapshot(projected)
            next.append(HourCloudPeer(origin: origin, state: projected.state, storage: cache))
        }
        try check(token)
        peers = next
    }
    func sharingFailed(_ error: Error) { message = error.localizedDescription }
}

/// Routes both a running scene and cold-launch invitations to the same prompt.
@MainActor
final class HourCloudInvitations: ObservableObject {
    static let shared = HourCloudInvitations()
    @Published var pending: CKShare.Metadata?
}

final class HourCloudSceneDelegate: UIResponder, UIWindowSceneDelegate {
    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        if let metadata = connectionOptions.cloudKitShareMetadata { HourCloudInvitations.shared.pending = metadata }
    }
    func windowScene(_ windowScene: UIWindowScene, userDidAcceptCloudKitShareWith metadata: CKShare.Metadata) {
        HourCloudInvitations.shared.pending = metadata
    }
}

final class HourCloudAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: session.role)
        configuration.delegateClass = HourCloudSceneDelegate.self
        return configuration
    }
}
