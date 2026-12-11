# RemCTL 2.8.1

RemCTL 2.8.1 fixes two problems in the download: its Capability Host lacked the entitlement macOS can require before it shows the Reminders permission prompt, and its bundled Python shipped pip with an outdated list of trusted certificate authorities.

**Fixes**

- **The Reminders permission prompt can appear again (#92).** The download's Capability Host runs with macOS's hardened runtime, which can refuse to show a Reminders prompt to an app whose signature lacks the calendars entitlement. On some Macs, guided setup waited at "Waiting for macOS" and the system log said the entitlement was missing. The host and its two Reminders helpers now carry it. Macs that already granted Reminders access weren't affected.
- **The bundled Python no longer includes pip (#91).** pip 26.2.1 came with its own list of trusted certificate authorities, which still included the compromised eMudhra emSign ECC Root CA G3. RemCTL never uses pip, so the build now removes it, along with the copy of pip that Python keeps for `ensurepip`.

Thanks to the reporters of #91 and #92.

See the [changelog](https://github.com/viticci/remctl/blob/main/CHANGELOG.md) for details.

Download `RemCTL-arm64.dmg`, open it, and run **Install RemCTL**. Existing installs keep their macOS permission grants. Because the protected Python changed, installing this update asks for your administrator password once. AI apps that had RemCTL open keep running the old version until you quit and reopen them or start a new session.
