# Optional iCloud foundation — not enabled for users yet

## What is implemented

- `HourCloudState`: typed snapshots and a three-way merge. Independent edits merge; edit/edit and edit/delete conflicts stop without choosing a winner. Existing v1 records/IDs stay intact.
- `CloudLocalStorage`: owner-bound sync anchors, isolated received caches, staged photo writes and a pre-apply recovery JSON. Previously referenced photo files are retained for recovery.
- `HourCloudService`: account verification, private snapshot synchronization, an owner-issued private/read-only CKShare, invitation handling on cold/running scenes, and received-record fetching. Receiving a share does not enable personal uploads.
- `CloudSettingsView`: explicit personal-sync consent, stop, manual refresh, share management and a separate read-only received-content view. No recipient record is passed to a personal editor or merged into the personal library.
- Sync is foreground-only in this first implementation: on local saves, frontmost activation and manual request. It is not an always-running background sync. Received records are currently browsed from Settings → iCloud; combining them into all three main tabs is a later integration step.

The CloudKit transport uses a bounded binary snapshot (the existing app limit: 96 MiB total photo bytes and 128 MiB encoded file), not a photo-delta transfer. A save can resend the snapshot. This is a prototype tradeoff, not a production photo-library sync or an automatic historical backup. Validate duration, cellular behavior and quota handling before enabling for ordinary use.

## Safety gate and current signing

`Hour/Info.plist` has `HourCloudReady=false`. No CKContainer is created, permission/account lookup is attempted, or snapshot uploaded while that gate is false. UI test fixtures are also blocked from CloudKit even if a future build turns the gate on.

`Config/HourCloud.entitlements` is an inactive template. The app and Widget still use their existing App Group entitlements/profiles. There has been no container creation, iCloud capability update, profile replacement, production schema deployment or personal-data upload as part of this source preparation.

Do not flip the gate merely to get a test to pass. First finish the Apple setup below, validate signed entitlements, and run two-account tests with synthetic data.

## Server-side ownership boundary

Container proposed for the existing bundle: `iCloud.com.sorarararaararaarra19.hour`.

One custom zone, `hour-library-v1`, contains two unrelated roots:

- `private-library`: the person's complete snapshot. It has no share parent and is never shared.
- `shared-library`: only the sanitized projection. Its record hierarchy is the sole root of `CKShare(rootRecord:)`.

Never use `CKShare(recordZoneID:)` with this zone: that would expose the unrelated private root. `publicPermission` is none; the sharing controller only permits private, read-only participants. Publishing updates both roots atomically against server change tags, so an older device cannot independently republish stale sharing flags after a newer private update.

The shared projection includes Wish/memory and milestones, and only events with `shared=true`. It removes a memory's inherited event snapshot if its source event is not shared/present and filters unused tag definitions. Shared records live in the recipient's shared database and a separate local received directory. Record identity includes the CloudKit zone owner, not a display name or a bare UUID.

Each owner shares their own collection. Mutual viewing needs each owner to issue a read-only invitation. This is presented as sharing back, not as granting write permission over someone else's records. Account changes stop the connection and hide received records; there is deliberately no automatic reassignment of an existing library/anchor to a different account. An explicit account-change/recovery flow is still required.

## Apple connection checklist (not completed)

1. In the existing Apple Developer team, find bundle `com.sorarararaararaarra19.hour`. Confirm the App Group already in use. Do not create a replacement App ID or a new certificate merely to enable CloudKit.
2. Enable iCloud/CloudKit for the main app and create/associate the exact container above if it is not already present. The existing API key did not return a matching bundle identifier during the read-only preparation check; current portal state has not been verified. Do not infer that a new identifier is needed from that response.
3. Generate a main-app distribution profile containing the App Group and this iCloud container. Keep Widget signing on its existing group-only profile; do not give the Widget cloud access or reuse its profile for the main app.
4. Select the cloud-entitlements template for the main app's Debug/Release configurations only after profile availability is verified. Preserve bundle IDs, certificate and existing Widget target configuration. Validate actual signed entitlements and the iCloud environment used by Debug/TestFlight.
5. In CloudKit development, prepare `HourArchive` with `payload` (Asset), `revision` (String), `name` (String). Validate `CKShare` hierarchy permissions. Prepare/review the production schema before a TestFlight cloud test. Production schema deployment is a distinct step, not an App Store release.
6. Then enable `HourCloudReady` in a reviewed build and perform the acceptance matrix below using fake records/photos and two different Apple Accounts. Merely compiling the code does not verify CloudKit behavior.

## Acceptance matrix before enabling

- Default off/cancel: no network/container initialization and no data changes.
- Existing personal data → first iCloud sync → second same-account device; tags, milestone settings, photos and IDs retained.
- First sync with existing data on both devices; independent additions preserved. Concurrent edits and edit/delete conflict without overwriting.
- Network interruption before/after commit; retry without duplicating records. A local edit during transfer stays local and is queued for the next sync.
- Permission denied, no account, account switch, quota/full disk, corrupt/missing asset, cloud root unexpectedly removed: preserve local data and show a retryable/explicit error.
- A → B invitation cold/running; B has read-only access, and a direct attempted write fails on the server. B's own contents are still editable only by B. A private event and inherited private event metadata never appear in B's payload/cache.
- B shares back to A; no automatic personal upload occurs just by receiving A's invitation.
- Stop/resume, leave/revoke via system sharing UI, offline received cache and deleted memberships. Previously received copies cannot be remotely recalled; do not promise otherwise.
- Native launch after adding scene delegates, old memory edit/photo picker, Dynamic Type and all existing Calendar/Wish/memory regression cases.

Remaining beyond this foundation: integration of received content into the three main tabs, explicit account-change/conflict-resolution UI, refresh optimization/photo deltas, persistent offline received-list indexing, iCloud backup history/restore UI, and confirmed background/near-real-time delivery. Do not label these complete.

References: [CloudKit sharing](https://developer.apple.com/documentation/cloudkit/shared-records), [participant permissions](https://developer.apple.com/documentation/cloudkit/ckshare/participantpermission), [SwiftUI invitation lifecycle](https://developer.apple.com/documentation/coredata/accepting-share-invitations-in-a-swiftui-app), [atomic record modifications](https://developer.apple.com/documentation/cloudkit/ckdatabase/modifyrecords(saving:deleting:savepolicy:atomically:completionhandler:)).
