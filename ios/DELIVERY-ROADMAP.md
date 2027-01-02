# hour: connected experience and optional iCloud

## Accepted direction

- Wish → Calendar → memory is the primary journey. Do not add participant, destination-group or per-event notification fields.
- Local storage is the default and must work without an account, iCloud, network or invitation.
- First target: iPhone users. iCloud can be enabled explicitly; no independent server or paid service is being contracted.
- Sharing permissions: a person may edit/delete only their own Wish, events and memories. Invited recipients may read shared content but may not modify/delete it.
- Enabling iCloud sync, sharing with another person, and retaining a restorable backup are different operations. Do not label one as another.
- Preserve v1 archives, photo files and IDs. Keep Web/dist, main and existing TestFlight users intact.
- This document is a delivery plan, not a claim that the listed cloud/integration features already work.

## Parallel tracks and completion criteria

| Track | This working change | Still required to finish |
|---|---|---|
| 1. Connected journey | Event → memory with title/date/place snapshot; links back to event/Wish; existing Wish → event handoff; duplicate guard | Automated persistence/UI results and physical iPhone check, including a recurring occurrence and deleting a source plan |
| 2. Sharing/sync | iCloud boundary and storage design below | CloudKit container/capability/profile preparation, local journal and reconciliation, invite UI and acceptance, access revocation, tests using two Apple Accounts |
| 3. Integrations | System calendar editor exports one occurrence on explicit save | Instagram/Maps share extension into a Wish draft; read/import and two-way calendar reconciliation; Google API connection if the system calendar route is insufficient |
| 4. Notifications | Opt-in local reminders with one global timing setting; all-day 09:00; refresh on launch/edit/foreground | Native permission/delivery check, rapid edits/off/on and denied permission; birthday/anniversary reminders are not in this first implementation |
| 5. Backup/recovery | Existing manual photo-inclusive archive remains usable; linked metadata included | Optional private iCloud backup snapshots, quota/error/restore UX, recovery test on a second device; retention must be decided before automatic cleanup |
| 6. Release preparation | Factual data-flow inventory and store draft in release/APP-STORE-DRAFT.md | Real support/privacy URLs, cloud implementation reflected in disclosures, real screenshots, review information and final user review before submission |

## Device-first iCloud design (not enabled yet)

### Modes and UI

The app opens in local-only mode. A future Settings → iCloud screen shows account availability, last successful sync, pending local changes and failures. It offers independent explicit actions to enable personal sync, configure backup, and invite a person. Merely opening Settings does not upload any existing data or prompt for a new app account.

All three tabs remain usable offline. Save to the local archive first. Network failure leaves a visible retryable pending change, not an unsaved editor. Turning sync off stops further uploads/downloads and preserves local files; do not silently delete the cloud copy, shared records or other participants' data. Offer any destructive cloud removal as a separate confirmed action.

### Separate private and shared records

Use CloudKit private records for the person's own sync/backup. Use a separate shared hierarchy/zone for material explicitly shared with invitees. Never place the whole HourLibrary archive in a shared zone: an event with shared=false must not be readable by another participant, and a personal photo backup must not become a group album.

Shared event payloads include their details only when shared=true. Do not follow event.wishID or memory.eventSource references by automatically uploading otherwise-private records. Participant permissions are confirmed as read-only; Wish/memory sharing scope and leaving/revocation UX still need a concrete specification before upload is enabled. The app still has one visible space; no space switcher is introduced.

### Ownership and read-only enforcement (confirmed)

Each person owns the shared records they publish from their own private CloudKit database. Grant invited participants CKShare.ParticipantPermission.readOnly, and keep publicPermission=.none. Do not put both people's editable content under one owner and give the recipient readWrite: CloudKit grants that permission over the share, not an app-level author label.

Store incoming shared records in a separate read-only cache. Identify a remote record by its database/zone owner, zone ID and record ID; a matching local UUID or editable display name never makes a received record locally owned. Existing EventStore save/delete functions operate on the personal HourLibrary only. Views for received records must not hand them to the personal editors or backup-restoration path. UI hides edit/delete, and a service write gate plus CloudKit read-only permission rejects modification even if an editor is reached accidentally. A personal cross-device copy under the same iCloud owner remains editable by that owner.

Mutual viewing needs an owner-issued read-only share in each direction. Accepting A's share does not let B write their own records into A's zone. The connection flow must guide B through explicitly sharing B's own collection back to A, and must not silently grant write access to avoid that step. Both collections appear together in one app view without a space switcher. With multiple family members, invitations and revocation remain owner-controlled for each collection.

Required two-account acceptance cases: A creates/edits/deletes owned content and B receives the changes; B cannot edit/delete A's content in the UI or through a CloudKit write; B can create/edit/delete B's own content and share it read-only back to A; a non-shared event is absent from the recipient payload and cache; disabling sync/offline mode does not make received content editable; leaving/revocation stops future access and does not delete the owner's library. Use synthetic records/photos, not private user content, for these checks.

Use a separate local sync journal keyed by stable record UUID with last acknowledged server change tag, pending upload/deletion and retry state. Existing library-v1.json remains the local application data; a successful sync does not reseed or replace it with a sample library. Keep a recoverable copy for a conflict rather than applying last-writer-wins to a user's photo or note without explanation. Unsharing and deleting are distinct journal operations.

An accepted invitation must handle cold launch and a running app. Revocation and a participant leaving must stop future access; disclose that copies previously saved by a recipient cannot be recalled. Do not enable public-link access as the default. Test with two different iCloud accounts, not only two simulators using the same account.

CloudKit implementation also requires a container, matching entitlements/profiles, and production schema verification before TestFlight. This change does not add credentials, enable a capability or upload personal content. Do not advertise unlimited/free photo storage; check the applicable quota and actual capacity/error responses.

### Backup is separate from sync

Sync propagates edits/deletions and does not by itself provide restoration history. An optional backup should be a versioned, validated snapshot with its required photo bytes, completion marker, creation date and readable size. A partial upload is never offered as a complete restore point. Manual export/restore remains available with iCloud off. Use the existing merge/ID-preservation behavior for an initial restore; an overwrite/reset operation is a separate future feature requiring explicit confirmation.

## Calendar and link handoff boundaries

The system calendar editor exposes calendars configured on that iPhone. The person chooses where to save and can cancel. This implementation writes one selected occurrence, does not read all calendars, does not create a Google OAuth grant and does not promise two-way sync. Repeated exports can create duplicates; automatic duplicate detection is not claimed. Exports contain the selected title, dates, location, note and first related link. No hour notification preference is copied as a per-event alarm.

For Instagram and Google Maps, plan an iOS share extension that accepts a provided URL/text, opens a small Wish draft and asks the person to save. Never scrape private Instagram content or assume that an Instagram post identifies a unique business/location. Preserve the original link; only fill fields reliably present in the shared payload. New extension signing/App Group membership and URL validation need testing before distribution.

Full calendar read/write sync is a later step within track 3, not a synonym for this export. Specify direction, target calendars, origin mapping and deletions/conflicts before requesting broader permissions. Google direct API scopes and verification must be reviewed if a separate Google login is chosen.

## Combined validation and distribution

Run the existing complete unit/UI suite once per combined app change; add focused diagnostics only after a failure or a meaningful test change. Report executed results, not declaration counts. The Windows source/project check does not prove Xcode builds or actual notifications.

Before distribution: preserve old memories/photos, make a memory from a plan, verify links after relaunch, edit/reschedule/delete the source, verify recurring occurrences do not merge, cancel system calendar save, explicitly save a fake event to a test calendar, check notification opt-in/denial/global off and actual delivery while the app is closed. Cloud tracks require offline/quota/conflict/revocation and a second real iCloud account before being marked complete.

Continue through the existing draft PR and internal TestFlight flow. No main merge or public App Store submission is authorized by this preparation document.

## Technical references

- [CloudKit sharing](https://developer.apple.com/documentation/cloudkit/sharing-cloudkit-data-with-other-icloud-users)
- [CloudKit shared records and zone access](https://developer.apple.com/documentation/cloudkit/shared-records)
- [CloudKit participant read-only permissions](https://developer.apple.com/documentation/cloudkit/ckshare/participantpermission)
- [Local notification scheduling](https://developer.apple.com/documentation/usernotifications/scheduling-a-notification-locally-from-your-app)
- [EventKit access and the system editor](https://developer.apple.com/documentation/eventkit/accessing-calendar-using-eventkit-and-eventkitui)
- [Google Calendar API scopes](https://developers.google.com/workspace/calendar/api/auth)
- [Apple review preparation](https://developer.apple.com/app-store/review/)

