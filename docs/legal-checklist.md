# Legal and store checklist

Where LenDen stands on the usual privacy points (India's DPDP Act, Google Play). A working list, not legal advice.

| Point | LenDen |
| --- | --- |
| Data security | Encrypted database, key in the Android keystore, PIN with limited tries, no phone backup |
| Why is each piece of data collected | Privacy policy, in the app (first screen and Settings) |
| Only needed data | Name, friends and entries; phone numbers are optional |
| Data sharing | Only what the AdMob SDK collects; nothing from the ledger |
| Deletion | Settings, Delete all data. There is no account |
| Withdrawing consent | Contacts: Settings, Contacts access. Ads: never personalised; Ad choices appears where the law asks for it |
| Retention | On the phone until the user deletes it |
| Tracking | No advertising ID, no Topics; the permissions are removed in AndroidManifest.xml |
| Third-party SDKs | Google Mobile Ads and its consent form |
| Free trial, renewal, subscription price | Nothing is sold in the app |
| Open source licences | Settings, Open source licences |

Before publishing:

- Host `docs/privacy-policy.md` on a public page and give the link to Play Console.
- Fill in Data safety from `docs/play-data-safety.md`; set the target audience to 18 and over.
- In AdMob, under Privacy & messaging, publish the message for the EEA and UK if the app is offered there.
