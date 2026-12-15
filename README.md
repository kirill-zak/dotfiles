# dotfiles

Личные dotfiles для macOS: скрипты установки и конфиги, которые они ставят.
Установщик идемпотентен — повторный запуск ничего не меняет, если менять нечего.

Репозиторий не содержит секретов и не скачивает ничего «одной командой в
шелл»: сначала клон, затем проверка подписи тега, затем запуск.

## Установка

```bash
git clone --branch v1.0.0 --depth 1 git@github.com:kirill-zak/dotfiles.git
bash dotfiles/tools/install.sh
```

`tools/install.sh` проверяет SSH-подпись тега `v1.0.0` по
`config/ssh/allowed_signers` из самого клона — глобальный git config для этого
не нужен — переключает клон на этот тег и запускает `scripts/setup.sh`.
Обновление — та же команда `bash dotfiles/tools/install.sh` из существующего
клона: скрипт забирает теги, проверяет подпись и ставит версию, зашитую в
константу `DOTFILES_REF`.

Разовая установка другой версии:

```bash
bash dotfiles/tools/install.sh --ref v1.1.0
```

Флаги `tools/install.sh`:

| Флаг | Что делает |
| --- | --- |
| `--ref <tag>` | проверить и поставить указанный тег вместо `DOTFILES_REF` |
| `--allow-unverified` | пропустить проверку подписи; только локальная отладка |
| `--remove-legacy-clone` | удалить старый клон `~/Projects/.../dotfiles` (спросит подтверждение) |
| `--dry-run` | проверить и показать план, не переключая клон; шаги setup тоже dry-run |
| `--yes` | не спрашивать подтверждения при удалении легаси-клона |
| `--skip-brew` | не трогать пакеты Homebrew |
| `--no-chsh` | не менять логин-шелл |

## Проверка отпечатка ключа

Корень доверия — отпечаток ключа, которым подписан тег. Он зашит в
`tools/install.sh` в константе `DOTFILES_SIGNING_FPR`:

```
SHA256:7HIK457c6WcbYG9GTOmdfUinEFDMzWPGUKmRfdjOSjo
```

(до первого релиза здесь заглушка; при выпуске `v1.0.0` подставляется реальный
отпечаток). Значение продублировано в этом файле дословно — CI сверяет оба
места. Сверить самостоятельно:

```bash
grep DOTFILES_SIGNING_FPR dotfiles/tools/install.sh
ssh-keygen -lf ~/.ssh/id_ed25519_dotfiles_signing.pub
```

Если отпечатки не совпадают — не запускайте установщик.

## Ключ подписи

Ключ отдельный от GitHub-ключа и в GitHub не заливается. Создаётся один раз:

```bash
ssh-keygen -t ed25519 -C "dotfiles signing" -f ~/.ssh/id_ed25519_dotfiles_signing -N ''
```

Публичная часть идёт в `config/ssh/allowed_signers` (email + содержимое
`.pub`), приватная остаётся только на машине.

## Подпись коммитов и тегов

Нужна владельцу репозитория для выпуска подписанных тегов и проверки истории:

```bash
git config --global gpg.format ssh
git config --global user.signingkey ~/.ssh/id_ed25519_dotfiles_signing
git config --global commit.gpgsign true
git config --global tag.gpgsign true
git config --global gpg.ssh.allowedSignersFile ~/dotfiles/config/ssh/allowed_signers
```

Проверка: `git config --global --get gpg.format` печатает `ssh`.

## Что ставится вручную

Установщик намеренно не трогает эти вещи:

- **Homebrew** — ставится по инструкции с [brew.sh](https://brew.sh). Пакеты
  после этого ставит `brew bundle install --file Brewfile`.
- **oh-my-zsh** — ставится вручную; `scripts/zsh.sh` управляет только блоком
  `# >>> dotfiles >>>` в `~/.zshrc` и не перезаписывает чужой профиль.

## Защита ветки `master`

Прямой push в `master` запрещён. Включить (один раз, владелец репозитория):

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

## Разработка

Ветка → PR → мерж с удалением ветки. Локально перед PR:

```bash
shellcheck -S warning lib/*.sh scripts/*.sh tools/*.sh
bash -n lib/*.sh scripts/*.sh tools/*.sh
bats tests/
```

Подробности, правила и откат — в [AGENTS.md](AGENTS.md).
