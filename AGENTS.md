# AGENTS.md

Правила для человека и для агента. Уточняет родительский
`~/Project/github.com/kirill-zak/AGENTS.md` (Conventional Commits, ветка → PR →
мерж с удалением ветки), не противореча ему.

## Что это

Репозиторий dotfiles для macOS: скрипты установки (`lib/`, `scripts/`,
`tools/`) и конфиги (`config/`, `Brewfile`). Модель — «скрипт + конфиги»:
каждый шаг идемпотентен, конфиги ставятся атомарно с бэкапом. Дизайн и
обоснования — `docs/superpowers/specs/2026-12-14-security-hardening-design.md`
(локальная рабочая копия, в git не входит).

## Установка с нуля

```bash
git clone --branch v1.0.0 --depth 1 git@github.com:kirill-zak/dotfiles.git
bash dotfiles/tools/install.sh
```

1. Сверить отпечаток ключа: `DOTFILES_SIGNING_FPR` в `tools/install.sh` должен
   совпадать со значением в `README.md` и с
   `ssh-keygen -lf ~/.ssh/id_ed25519_dotfiles_signing.pub`.
2. Ключ подписи создаётся вручную, если его нет:

   ```bash
   ssh-keygen -t ed25519 -C "dotfiles signing" -f ~/.ssh/id_ed25519_dotfiles_signing -N ''
   ```

   Публичная часть — в `config/ssh/allowed_signers`, приватная в GitHub не
   заливается.
3. Вручную ставятся Homebrew и oh-my-zsh. `scripts/brew.sh` только вызывает
   `brew bundle` и добавляет `brew shellenv` в `~/.zprofile`; `scripts/zsh.sh`
   не устанавливает oh-my-zsh.

## Повседневное использование

Обновление — из существующего клона:

```bash
bash tools/install.sh
```

`tools/install.sh`:

| Флаг | Что делает |
| --- | --- |
| `--ref <tag>` | проверить и поставить указанный тег вместо `DOTFILES_REF` |
| `--allow-unverified` | пропустить проверку подписи; только локальная отладка |
| `--remove-legacy-clone` | удалить старый клон `~/Projects/.../dotfiles` (спросит подтверждение) |
| `--dry-run`, `--yes`, `--skip-brew`, `--no-chsh` | передаются в `scripts/setup.sh` |

`scripts/setup.sh`:

| Флаг | Что делает |
| --- | --- |
| `--dry-run` | показать diff/план, ничего не записывать (клон не переключается) |
| `--yes` | не спрашивать подтверждения для необратимых шагов (`chsh`) |
| `--skip-brew` | не трогать пакеты Homebrew |
| `--no-chsh` | не менять логин-шелл |
| `--allow-unverified` | принимается для совместимости; проверка подписи живёт в `install.sh` |

Порядок шагов: `config` → `brew` (только Darwin) → `zsh` → `ssh`. Каждый шаг
печатает `<step>: changed` или `<step>: unchanged`. Посмотреть, что изменится,
не меняя ничего:

```bash
bash scripts/setup.sh --dry-run
```

## Разработка

1. Ветка от `master`, работа в ней.
2. Локальные проверки — те же, что в CI:

   ```bash
   shellcheck -S warning lib/*.sh scripts/*.sh tools/*.sh
   bash -n lib/*.sh scripts/*.sh tools/*.sh
   bats tests/
   ```

3. PR в `master`. CI (`lint`, `secrets`, `tests`, `bash32`, `pins`) должен быть
   зелёным.
4. Мерж с удалением ветки. Прямой push в `master` запрещён защитой ветки.

CI дополнительно: `gitleaks` по истории, прогон тестов в контейнере `bash:3.2`,
запрет загрузок, исполняемых через пайп в шелл, и сверка отпечатка из
`tools/install.sh` с `README.md`.

## Как добавить своё

- **Пакет** — строка в `Brewfile`, затем `brew bundle install --file Brewfile`
  и коммит обновлённого `Brewfile.lock.json`. Списки пакетов в скриптах не
  дублируются.
- **Конфиг** — файл в `config/<name>` и вызов
  `install_file "$DOTFILES_ROOT/config/<name>" "$HOME/..." <mode>` в
  `scripts/config.sh`.
- **Шаг** — `scripts/<step>.sh` с `set -euo pipefail`, `source
  lib/common.sh`, чтением `DOTFILES_ROOT`, `DRY_RUN`, `BACKUP_DIR` из
  окружения и строкой `<step>: changed|unchanged` в конце; вызов из
  `scripts/setup.sh` в правильном порядке.

## Жёсткие правила

- Никаких загрузок, исполняемых через пайп в шелл. Только клон + проверка
  подписи.
- Не менять `DOTFILES_SIGNING_FPR` без нового подписанного тега. Смена
  отпечатка — отдельный PR, выпущенный после тега.
- Не ослаблять `verify_tag_signature`. `--allow-unverified` — только для
  локальной отладки; в CI и в постоянной установке его быть не должно.
- Секреты не коммитить. Приватный ключ подписи в репозиторий не попадает.
- Не писать за пределы `$HOME`. Симлинк в целевой файл — ошибка, а не запись
  сквозь него.
- Не удалять пользовательские данные без подтверждения. `--yes` снимает
  вопрос только для удаления легаси-клона и `chsh`.
- `set -euo pipefail` — в каждом entrypoint, не в `lib/common.sh`.
- Совместимость с bash 3.2 (macOS): без `mapfile`, `${var,,}`, `declare -A`.

## Откат

Каждое изменение существующего файла сначала копируется в
`~/.local/state/dotfiles/backups/<UTC timestamp>/` с зеркалированием
абсолютного пути. Восстановить:

```bash
ls ~/.local/state/dotfiles/backups/
cp -p ~/.local/state/dotfiles/backups/<ts>/Users/<you>/.zshrc ~/.zshrc
```

Старые `~/.zshrc.bak*` при setup переносятся в тот же каталог бэкапов.

## Диагностика

- **Проверка подписи не прошла** — тег не подписан, подписан другим ключом или
  отпечаток в константе устарел. Проверить:
  `git verify-tag --raw v1.0.0` и `ssh-keygen -lf ~/.ssh/id_ed25519_dotfiles_signing.pub`.
  Не обходить проверку в постоянной установке.
- **Нет brew** — `scripts/brew.sh` завершится с ошибкой и не тронет остальные
  шаги. Поставить Homebrew вручную и повторить.
- **`~/.zshrc` — симлинк** — `scripts/zsh.sh` правит цель ссылки, если она
  внутри `$HOME`; битая ссылка или цель вне `$HOME` — ошибка. Разобрать ссылку
  вручную, не удаляя её.
- **Шаг упал посередине** — исправить причину и запустить setup снова: шаги
  идемпотентны, уже применённое останется без изменений.
