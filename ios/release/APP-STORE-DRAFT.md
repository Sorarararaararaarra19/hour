# App Store preparation — working draft, not published

## Product message

hour connects places you want to go, plans you make, and memories you keep. Designed for couples and families, with Wish, Calendar and memory in one iPhone app.

Do not advertise remote sharing, automatic backup or bidirectional external-calendar sync until their separate acceptance tests pass. The presently distributed 0.1.0 (21.2) uses local storage. The connected-memory/local-notification/system-calendar changes in the current working tree have not yet been distributed.

## Data-flow inventory for the eventual privacy document

| Feature | Data | Destination/trigger | Current status |
|---|---|---|---|
| Local library | Wish, events, memories, selected photo copies | App container after explicit save | Implemented |
| Settings | Appearance, tags, milestone dates, preferences | Device UserDefaults; limited widget snapshot in App Group | Implemented |
| Photo picker | A selected image, copied/resized by hour | Local photo directory | Implemented; no claim to upload the full photo library |
| Place search | Search terms; current position only when requested and permitted | Apple's map service | Implemented |
| Open map | Selected destination | Apple Maps or Google Maps after selection | Implemented |
| Manual backup | Archive and included photos | User-selected Files destination | Implemented; destination may itself be iCloud Drive if the person chooses it |
| Local reminders | Event title and delivery time | iPhone notification system after opt-in | Added in this working change; native verification pending |
| System calendar export | One occurrence's title, date, location, note and first link | Calendar selected in Apple's editor; may be an external account | Added in this working change; person performs final save |
| Optional private iCloud sync/backup | Explicitly selected library records/photos | Person's CloudKit private storage | Planned; not uploading now |
| Invited sharing | Explicitly shared records and allowed details | Authorized participants via CloudKit sharing | Planned; not active now |

Notification titles may be visible on the lock screen according to iPhone settings. Calendar export moves a copy into the chosen calendar/account and hour does not manage removal of that exported copy. A manual backup saved outside the app is not removed by deleting the app. No advertising/analytics SDK has been added by this working change; recheck all dependencies before making the store's data-collection declaration.

## Assets and information to prepare

- [ ] Final app description matching enabled features, in Japanese.
- [ ] Screenshots from the actual accepted build using fictitious names, dates and photos; no private TestFlight data.
- [ ] Production support URL and current contact details.
- [ ] Public privacy-policy URL plus in-app access; cover actual data flows, permissions, retention/deletion and opt-out behavior.
- [ ] If an app account is later introduced, prepare and validate its deletion flow; do not advertise an account system merely because iCloud is used.
- [ ] Cloud sharing review instructions, two-account test route, offline/permission-denied route.
- [ ] App Store privacy answers verified against the final enabled implementation and any third-party services.
- [ ] Age rating, supported locales/devices, category and review notes completed in App Store Connect.
- [ ] No trial/paid subscription copy unless a separate billing scope is approved and implemented.
- [ ] Final screenshots, text and destination URLs reviewed before any public submission.

These are preparation notes, not adopted terms, a published privacy policy or an App Store submission. Do not fill missing operator details, URLs or service behavior with invented values.

References: [Apple review preparation](https://developer.apple.com/app-store/review/), [review guidelines](https://developer.apple.com/app-store/review/guidelines/), [account deletion when applicable](https://developer.apple.com/help/app-review/guideline-reference/5-1-1-account-deletion).
