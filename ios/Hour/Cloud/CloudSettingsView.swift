import SwiftUI
import CloudKit
import UIKit

struct CloudSettingsView: View {
    @EnvironmentObject private var cloud: HourCloudService
    @EnvironmentObject private var store: EventStore
    @State private var confirming = false
    @State private var share: ShareTarget?
    @State private var errorMessage: String?
    @State private var preparing = false
    private struct ShareTarget: Identifiable { let id = UUID(); let share: CKShare }

    var body: some View {
        List {
            Section {
                Text("基本はこのiPhoneに保存します。iCloudを使わなくても、Wish・Calendar・memoryを使えます。")
                if !cloud.configured {
                    Label("iCloudの接続設定を準備中", systemImage: "icloud.slash")
                        .accessibilityIdentifier("cloudConfigurationPending")
                    Text("Apple側の設定と2台のiPhoneでの検証が完了してから、有効にできます。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Toggle("自分のデータを同期", isOn: Binding(get: { cloud.personalSync }, set: { value in
                    if value { confirming = true } else { cloud.stop() }
                })).disabled(!cloud.configured || cloud.busy).accessibilityIdentifier("personalCloudSync")
                if cloud.busy { ProgressView("iCloudを確認しています…") }
                if let date = cloud.lastSync { Text("最終確認 \(HourDateText.date(date)) \(HourTimeText.string(date))").font(.footnote) }
                Button("今すぐ確認") { Task { await cloud.synchronize(store: store) } }
                    .disabled(!cloud.enabled || cloud.busy || !cloud.configured)
                if let message = cloud.message { Text(message).font(.footnote).textSelection(.enabled) }
            } header: { Text("自分のiCloud") }
            Section {
                Text("Wish・memory・記念日と、共有オンの予定を招待した相手に見せます。相手は閲覧のみで、編集・削除はできません。")
                    .font(.footnote)
                Button("招待・共有相手を管理") {
                    preparing = true; errorMessage = nil
                    Task {
                        do { share = ShareTarget(share: try await cloud.prepareInvitation(store: store)) }
                        catch { errorMessage = error.localizedDescription }
                        preparing = false
                    }
                }.disabled(!cloud.personalSync || cloud.busy || preparing || !cloud.configured)
                if preparing { ProgressView("共有を準備しています…") }
                if let errorMessage { Text(errorMessage).foregroundStyle(.red).font(.footnote) }
                Text("相手の招待を受け取っても、自分のデータは自動で送信されません。お互いに見せる場合は、相手からも招待してもらいます。")
                    .font(.footnote).foregroundStyle(.secondary)
                ForEach(cloud.peers) { peer in
                    NavigationLink { CloudSharedLibraryView(peer: peer) } label: {
                        Label("\(peer.state.displayName)の記録 · 閲覧のみ", systemImage: "person.crop.circle")
                    }
                }
            } header: { Text("相手と共有") }
            Section {
                Text("同期は変更や削除も反映します。過去の状態へ戻すバックアップとは異なります。写真を含む手動バックアップは、設定の「バックアップと復元」から保存できます。")
                    .font(.footnote)
                Text("この試作では前面復帰・保存後・手動操作で確認します。写真も含めて転送するため、Wi-Fiでの利用をおすすめします。自動の履歴バックアップと常時バックグラウンド同期は未対応です。")
                    .font(.footnote).foregroundStyle(.secondary)
                if cloud.enabled { Button("iCloudへの接続を停止") { cloud.stop() } }
            }
        }.listStyle(.plain).navigationTitle("iCloudと共有")
            .confirmationDialog("自分のiCloudと同期しますか？", isPresented: $confirming, titleVisibility: .visible) {
                Button("iCloudと同期する") { cloud.enablePersonal(store: store) }
                Button("キャンセル", role: .cancel) { }
            } message: {
                Text("この端末のWish・予定・memory・写真・タグ・記念日を自分のiCloudへ保存し、同じアカウントのデータと同期します。招待するまでは相手に共有しません。")
            }
            .sheet(item: $share) { target in
                if let container = try? cloud.container() { ReadOnlyCloudSharing(share: target.share, container: container) }
            }
    }
}

private struct ReadOnlyCloudSharing: UIViewControllerRepresentable {
    @EnvironmentObject private var cloud: HourCloudService
    let share: CKShare
    let container: CKContainer
    func makeCoordinator() -> Coordinator { Coordinator(cloud: cloud) }
    func makeUIViewController(context: Context) -> UICloudSharingController {
        let controller = UICloudSharingController(share: share, container: container)
        controller.availablePermissions = [.allowPrivate, .allowReadOnly]
        controller.delegate = context.coordinator
        return controller
    }
    func updateUIViewController(_ controller: UICloudSharingController, context: Context) { }
    final class Coordinator: NSObject, UICloudSharingControllerDelegate {
        let cloud: HourCloudService
        init(cloud: HourCloudService) { self.cloud = cloud }
        func itemTitle(for csc: UICloudSharingController) -> String? { "hourの記録（閲覧専用）" }
        func cloudSharingController(_ csc: UICloudSharingController, failedToSaveShareWithError error: Error) { cloud.sharingFailed(error) }
    }
}

/// A distinct view and storage object: received records never enter editors or
/// the personal EventStore. No edit/delete action is exposed here.
private struct CloudSharedLibraryView: View {
    let peer: HourCloudPeer
    var body: some View {
        List {
            Text("閲覧のみ · この内容は相手が編集・削除します。").font(.footnote).foregroundStyle(.secondary)
            Section("Wish") {
                ForEach(peer.state.library.wishes) { wish in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(wish.title).font(.headline)
                        if !wish.place.isEmpty { Label(wish.place, systemImage: "mappin.and.ellipse") }
                        if !wish.note.isEmpty { Text(wish.note) }
                        if let url = HourLink.url(wish.link) { Link("元のリンク", destination: url) }
                        if let name = wish.photoFilename { LocalPhoto(url: peer.storage.photosURL.appendingPathComponent(name)).frame(maxHeight: 180) }
                    }
                }
            }
            Section("予定") {
                ForEach(peer.state.library.events.sorted { $0.start < $1.start }) { event in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(event.title).font(.headline)
                        Text(event.dateCaption())
                        if let place = event.place, !place.isEmpty { Label(place, systemImage: "mappin.and.ellipse") }
                        if let note = event.note, !note.isEmpty { Text(note) }
                    }
                }
            }
            Section("memory") {
                ForEach(peer.state.library.memories.sorted { $0.date > $1.date }) { entry in
                    VStack(alignment: .leading, spacing: 8) {
                        Text(HourDateText.date(entry.date, includeYear: true)).font(.headline)
                        if let source = entry.eventSource { Text(source.title) }
                        if entry.photoFilename != nil { LocalPhoto(url: peer.storage.photoURL(for: entry)).frame(maxHeight: 220) }
                        Text(entry.note).textSelection(.enabled)
                    }
                }
            }
            Section("記念日・誕生日") {
                ForEach(peer.state.milestones) { milestone in Text(milestone.title) }
            }
        }.listStyle(.plain).navigationTitle(peer.state.displayName).navigationBarTitleDisplayMode(.inline)
    }
}
