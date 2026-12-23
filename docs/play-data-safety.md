# Play Console: Data safety answers

Draft, based on how the app works now. The old plan's answer, "no data collected or shared", is no
longer true, because the AdMob SDK collects data. Before you submit, compare with Google's current list:
https://developers.google.com/admob/android/privacy/play-data-disclosure

| Question | Answer |
| --- | --- |
| Does the app collect or share user data? | Yes (only through the ads SDK) |
| Encrypted in transit? | Yes |
| Can users ask for deletion? | No account or server; app data is deleted in Settings |
| Contains ads? | Yes |
| Uses the advertising ID? | No; the permission is removed in AndroidManifest.xml |

Collected and shared by the ads SDK, for advertising, analytics and fraud prevention:

- Location: approximate (from the IP address)
- App activity: app interactions
- App info and performance: diagnostics
- Device or other IDs (such as the app set ID, not the advertising ID)

Not collected, because it never leaves the phone: contacts, names, phone numbers, amounts,
entries, notes. Play counts data as collected only when it is sent off the device.

Contacts permission: used to pick a friend from the phone's list; read only, on the device.
