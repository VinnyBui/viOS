# viOS

viOS is a personal Android app for everyday life. It keeps money and workouts in one place.

I built it for myself. A few family members use it too. Each person has their own private account. There is no public sign-up, and it is not on the Play Store.

## What's inside

| Module | What it does |
| --- | --- |
| **Finance** | Set a monthly budget by category, log spending in a few seconds, and see what's left and what's due. It can also add your tap-to-pay purchases for you from Google Wallet and Samsung Wallet (turn it on under the gear icon, then Wallet payments). |
| **Split** | Scan a receipt or type it in, assign items to people, and see who pays whom. Save the bill to a group. |
| **Fitness** | Named workouts, record your sets, and see your progress over time. |

## Install on your phone

You need an account first. Ask me to make one for you.

1. Install [Obtainium](https://github.com/ImranR98/Obtainium) on your Android phone.
2. In Obtainium, add this app: `https://github.com/VinnyBui/viOS`
3. Obtainium installs viOS and keeps it up to date.

Each new version is posted on the [Releases](https://github.com/VinnyBui/viOS/releases) page. You can also download the APK from there and install it yourself.

## For development

viOS is built with Flutter, Supabase and Riverpod. See [AGENTS.md](AGENTS.md) for the project layout, commands and rules.

```bash
flutter run --dart-define-from-file=env/dev.json
```

## License

All rights reserved. The code is public for viewing only; see [LICENSE](LICENSE).
