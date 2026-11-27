# Releasing Jobsley

Not released yet. The name is waiting on a final pick; nothing that can't be renamed (App Store
Connect record, bundle ID registration, iCloud container, domains) is registered until then.

When it is confirmed, follow the house procedure in app-factory `references/ship-builds.md`, copying
Bucksley's `scripts/release-mac.sh`, `scripts/release-ios.sh`, `scripts/asc.py` and the workflows:

1. Register `com.protomota.jobsley` and the App Store Connect record; TestFlight internal group.
2. Mac: Developer ID signed and notarized DMG; Sparkle key pair (private key in the release Mac's
   Keychain and a GitHub secret); set `JOBSLEY_UPDATE_FEED` and `JOBSLEY_UPDATE_PUBLIC_KEY` in
   `project.yml`; installer in the R2 bucket `jobsley-downloads` bound as `DOWNLOADS` on the site;
   `appcast.xml` on the site; switch /download/ from "Coming soon".
3. iPhone: archive, upload to TestFlight, make it available to the internal group.
4. Stop at a ready App Store draft. Never submit for review.
