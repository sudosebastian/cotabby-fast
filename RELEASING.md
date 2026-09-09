# Releasing Tabfast

Tabfast uses the same two-stage release setup as the other local macOS projects:

1. Apple Developer ID signing makes the app acceptable to macOS.
2. Sparkle Ed25519 signing lets installed copies verify an update before installing it.

These are separate trust systems. Never substitute one for the other, and never commit the Sparkle
private key.

## Active update channel

- Feed: `https://sebastians-macbook-pro.tail76545e.ts.net/updates/Tabfast/stable/appcast.xml`
- Public key: committed as `SUPublicEDKey` in `CotabbyInfo.plist`
- Private key: `~/.macdeploy/secrets/Tabfast-sparkle-ed25519` on the deploy Mac only
- Mac Deploy config: `~/.macdeploy/config/apps/Tabfast.yaml` on the deploy Mac only
- Local shared builds: `/Volumes/site06-vault/builds/Tabfast`

The production target checks the stable feed every 24 hours and exposes a manual **Check for
Updates** action. The `Cotabby Dev` target deliberately compiles the updater out because it has a
separate bundle identifier and TCC permission identity; a production update must not replace it.

## Local Developer ID build

Create the production archive, export it with Developer ID, copy it to the shared build location,
and create versioned plus `Tabfast.zip` archives:

```sh
make share
```

Validate an existing shared build without rebuilding:

```sh
make verify-share
```

Open a freshly rebuilt shared copy:

```sh
make open
```

The share script rejects Apple Development and ad-hoc signatures. It also checks the embedded
Sparkle framework, feed metadata, development-only entitlements, and the ZIP after a clean
round-trip extraction.

## Publish a Sparkle release

Mac Deploy builds from a clean checkout of `origin/main`, not from the current working tree. Commit
and push the intended release first, then run:

```sh
make deploy-sparkle
```

The equivalent direct command is:

```sh
~/.macdeploy/venv/bin/python ~/.macdeploy/bin/macdeploy.py deploy Tabfast --channel stable
```

Mac Deploy checks out the configured branch, regenerates the Xcode project, creates and exports a
Developer ID archive, verifies its signature, creates a ZIP, signs the appcast with the deploy-only
key, and publishes the release under `~/.macdeploy/releases/Tabfast/`. The Tailnet web server exposes
that tree at the feed URL above.

No deployment occurs as part of an ordinary build or `make share`.

## Versioning

Set `MARKETING_VERSION` and `CURRENT_PROJECT_VERSION` in `project.yml`, regenerate the project, and
commit both files before deploying. Mac Deploy refuses to overwrite an artifact with the same
marketing version, so version bumps are required for every release.

## Key recovery and rotation

The public key in `CotabbyInfo.plist` must always match the private key used by Mac Deploy. To inspect
the Tabfast public key stored in Keychain:

```sh
~/.macdeploy/bin/generate_keys --account Tabfast -p
```

To restore the Keychain entry from the deploy-only backup:

```sh
~/.macdeploy/bin/generate_keys --account Tabfast \
  -f ~/.macdeploy/secrets/Tabfast-sparkle-ed25519
```

Do not rotate the key casually. Existing installations accept updates signed by the public key
embedded in their copy of the app, so an unplanned rotation strands those installations.

## Rollback

Sparkle follows the appcast rather than a GitHub release page. To point the stable channel back to a
previously retained version:

```sh
~/.macdeploy/venv/bin/python ~/.macdeploy/bin/macdeploy.py \
  rollback Tabfast <version> --channel stable
```

Keep the bad artifact for diagnosis unless there is a security reason to remove it.
