# dotfiles

Personal dotfiles for macOS: installation scripts and the configs they install.
The installer is idempotent — re-running it changes nothing if there is nothing
to change.

The repository contains no secrets and never downloads anything to pipe
directly into a shell: clone first, then verify the tag signature, then run.

## Installation

```bash
git clone --branch v1.0.0 --depth 1 git@github.com:kirill-zak/dotfiles.git
bash dotfiles/tools/install.sh
```

`tools/install.sh` verifies the SSH signature of tag `v1.0.0` against
`config/ssh/allowed_signers` from the clone itself — no global git config is
needed — switches the clone to that tag, and runs `scripts/setup.sh`.
To update, run the same `bash dotfiles/tools/install.sh` command from an
existing clone: the script fetches tags, verifies the signature, and installs
the version pinned in the `DOTFILES_REF` constant.

One-off installation of another version:

```bash
bash dotfiles/tools/install.sh --ref v1.1.0
```

`tools/install.sh` flags:

| Flag | What it does |
| --- | --- |
| `--ref <tag>` | verify and install the specified tag instead of `DOTFILES_REF` |
| `--allow-unverified` | skip signature verification; local debugging only |
| `--remove-legacy-clone` | remove the old `~/Projects/.../dotfiles` clone (asks for confirmation) |
| `--dry-run` | check and show the plan without switching the clone; setup steps are dry-run too |
| `--yes` | do not ask for confirmation when removing the legacy clone |
| `--skip-brew` | do not touch Homebrew packages |
| `--no-chsh` | do not change the login shell |

## Verifying the key fingerprint

The root of trust is the fingerprint of the key that signs the tag. It is
hardcoded in `tools/install.sh` in the `DOTFILES_SIGNING_FPR` constant:

```
SHA256:7HIK457c6WcbYG9GTOmdfUinEFDMzWPGUKmRfdjOSjo
```

(before the first release this was a placeholder; when `v1.0.0` was released,
the real fingerprint was substituted). The value is duplicated verbatim in this
file — CI compares both places. Verify it yourself:

```bash
grep DOTFILES_SIGNING_FPR dotfiles/tools/install.sh
ssh-keygen -lf ~/.ssh/id_ed25519_dotfiles_signing.pub
```

If the fingerprints do not match, do not run the installer.

## Signing key

The key is separate from the GitHub key and is not uploaded to GitHub. It is
created once:

```bash
ssh-keygen -t ed25519 -C "dotfiles signing" -f ~/.ssh/id_ed25519_dotfiles_signing -N ''
```

The public part goes into `config/ssh/allowed_signers` (email + contents of
`.pub`), while the private key stays on the machine only.

## Signing commits and tags

Required by the repository owner to publish signed tags and verify history:

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519_dotfiles_signing
git config --global commit.gpgsign true
git config --global tag.gpgsign true
git config --global gpg.ssh.allowedSignersFile ~/dotfiles/config/ssh/allowed_signers
```

Check: `git config --global --get gpg.format` prints `ssh`.

## What is installed manually

The installer intentionally leaves these things alone:

- **Homebrew** — installed according to the instructions at
  [brew.sh](https://brew.sh). Packages are then installed by
  `brew bundle install --file Brewfile`.
- **oh-my-zsh** — installed manually; `scripts/zsh.sh` manages only the
  `# >>> dotfiles >>>` block in `~/.zshrc` and does not overwrite the rest of
  the user's profile.

## Protecting the `master` branch

Direct pushes to `master` are prohibited. Enable protection (once, repository
owner):

```bash
gh api -X PUT repos/kirill-zak/dotfiles/branches/master/protection --input - <<'JSON'
{
  "required_status_checks": {"strict": true, "contexts": ["lint", "secrets", "tests", "bash32", "pins"]},
  "enforce_admins": true,
  "required_pull_request_reviews": {"required_approving_review_count": 0},
  "restrictions": null
}
JSON
```

## Development

Branch → PR → merge with branch deletion. Locally before opening a PR:

```bash
shellcheck -S warning lib/*.sh scripts/*.sh tools/*.sh
bash -n lib/*.sh scripts/*.sh tools/*.sh
bats tests/
```

Details, rules, and rollback are in [AGENTS.md](AGENTS.md).
