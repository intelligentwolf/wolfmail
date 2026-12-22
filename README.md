# WolfMail

[![Sponsor on GitHub](https://img.shields.io/badge/Sponsor-%E2%9D%A4-red?style=for-the-badge&logo=github)](https://github.com/sponsors/intelligentwolf)

**A fast, private desktop email client for all your accounts — Windows, macOS and Linux.**

WolfMail puts every inbox you have — Gmail, Outlook, and any IMAP mailbox — in one window, keeps your mail on your
own computer, and gets out of your way. Free and open source.

![WolfMail](docs/screenshots/wolfmail.png)

## What you get

- **Every inbox in one place** — Gmail and Google Workspace, Outlook and Microsoft 365, and any IMAP/SMTP mailbox.
  An "All inboxes" view, or every inbox side by side.
- **Moving from Thunderbird or Betterbird?** WolfMail finds your accounts and imports them in one step.
- **Private by default** — your mail and passwords stay on your computer (in your system keychain, or an encrypted
  vault). Remote images and tracking pixels are blocked until you choose to load them.
- **Built for speed** — conversations, keyboard shortcuts for everything (press `?`), instant search with
  `from:` `subject:` `has:attachment` `is:unread` `after:` `before:`, snooze, filters, tags and undo send.
- **Calendar and contacts** alongside your mail.

## What is IntelligentWolf?

**[IntelligentWolf](https://intelligentwolf.com) — an AI team for your business. You just ask.**

New leads, every enquiry answered, social media and your website. Just ask Alex — nothing goes out without your yes.

IntelligentWolf gives your business a team of AI staff, led by **Alex**, working on your business's *floor*: finding
and following up leads, answering enquiries, keeping your customers and pipeline in one CRM, running your social media
and your website, booking pages and business email. You tell Alex what you want in plain English; the staff do the
work, and you approve what goes out.

| Plan | Who it's for |
|---|---|
| **Solo** | Just you, unlimited floors. The staff work; you approve. |
| **Consultant** | Up to 5 people, unlimited floors — run your own business and your clients' from one place. |
| **Team** | A whole team together — shared pipeline, shared staff, one bill. |
| **Enterprise** | Custom contract. SSO, SLAs, bespoke integrations. |

Prices and sign-up: **[intelligentwolf.com](https://intelligentwolf.com)**.

## Better with IntelligentWolf

Connect your IntelligentWolf account and WolfMail becomes the front desk of your business:

- **Your customers, highlighted** — emails from your leads and contacts are marked in the list, with their record,
  pipeline stage and history beside every email.
- **Update a contact from an email** — right-click: the email goes on their history, and Alex picks out the new phone
  number, job title or address for you to confirm.
- **Alex in the corner** — your IntelligentWolf assistant, right in your inbox: ask about an email, draft a reply,
  make a task. (Give him any name you like.)
- **Ask** — find an email by describing it: *"the quote Sarah sent last week"*.

![Ask](docs/screenshots/ask.png)

WolfMail never sends your mail anywhere on its own. To mark your contacts it checks senders' addresses; an email's
content goes to IntelligentWolf only when you choose to send it. Details: [docs/IW-INTEGRATION.md](docs/IW-INTEGRATION.md).

**Don't have an account?** Visit [intelligentwolf.com](https://intelligentwolf.com).

## Download

Installers for Windows, macOS and Linux are on the [Releases](../../releases) page. WolfMail updates itself.

- **Windows (x64):** NSIS Setup installer (`WolfMail_<ver>_x64-setup.exe`), `.msi`, and portable `.zip` — Authenticode-signed by **IntelligentWolf Ltd**.
- **macOS:** Apple Silicon (`aarch64`) and Intel (`x64`) `.dmg` disk images.
- **Linux (x86_64) signed, content-hashed package repositories** (`apt` with `Acquire-By-Hash`, `dnf`, `zypper`, `pacman`, and an AUR `makepkg` bundle):

  ```sh
  sudo bash -c "$(curl -fsSL https://intelligentwolf.github.io/wolfmail/linux/setup.sh)"
  ```

  GPG repository signing key fingerprint: `D77C96008E151FCFDB86C5EDC79D31C5C2B3E293`.
  Standalone `.deb`, `.rpm`, `.pkg.tar.zst`, `.flatpak`, `.AppImage`, and portable `.tar.gz` downloads are also attached to every release.

### Verify your download

Every release publishes a `SHA256SUMS` file, a [Sigstore cosign](https://docs.sigstore.dev/) signature for each file
(`<file>.cosign.bundle`, keyless — the signer is this repository's release workflow) and a
[SLSA build provenance](https://slsa.dev/spec/v1.0/provenance) attestation, as WolfStack's releases do.

```sh
sha256sum -c SHA256SUMS --ignore-missing                                   # Linux
shasum -a 256 -c SHA256SUMS --ignore-missing                               # macOS
Get-FileHash .\<file> -Algorithm SHA256                                   # Windows: compare with SHA256SUMS

gh attestation verify <file> --repo intelligentwolf/wolfmail           # built by this repo's workflow

cosign verify-blob --bundle <file>.cosign.bundle \
  --certificate-identity-regexp 'https://github.com/intelligentwolf/wolfmail/\.github/workflows/release\.yml@.*' \
  --certificate-oidc-issuer 'https://token.actions.githubusercontent.com' <file>
```

## Build from source

You need Node.js 22 and Rust (the version is pinned in `rust-toolchain.toml`; `rustup` installs it). On Linux you also
need the [Tauri system packages](https://v2.tauri.app/start/prerequisites/).

```sh
npm ci
npx tauri dev          # run it
npx tauri build        # build an installer
```

Signing in with Google or Microsoft needs your own OAuth client IDs at build time (`WOLFMAIL_GOOGLE_CLIENT_ID`,
`WOLFMAIL_GOOGLE_CLIENT_SECRET`, `WOLFMAIL_MS_CLIENT_ID`); without them that sign-in says it isn't available in the
build and offers an app password instead. IMAP accounts work as normal. Tests: `cargo test --workspace` and `npx tsc --noEmit`.

The app's engine ↔ interface contract is in [docs/API.md](docs/API.md).

## Support WolfMail

WolfMail is free. If it's useful to you, sponsoring funds its development:
[github.com/sponsors/intelligentwolf](https://github.com/sponsors/intelligentwolf).

## Contributing

WolfMail is open source, but **we don't accept outside contributions** — pull requests from outside IntelligentWolf
Ltd are closed automatically. Bug reports and ideas are welcome as [issues](../../issues). Security problems: please
report privately (see [SECURITY.md](SECURITY.md)), not in a public issue.

## Licence

WolfMail is free software under the [GNU General Public License v3.0 or later](LICENSE): you may use, study, change
and share it; if you distribute a changed version, you must share its source under the same licence.

"WolfMail", "IntelligentWolf", "Alex" and the wolf logos and artwork are trademarks of IntelligentWolf Ltd and are not
covered by the licence — please use your own name and branding for a modified version.

© IntelligentWolf Ltd
