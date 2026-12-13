# AGENTS.md — cachy-game

> Escopo: wrapper Bash único para lançamentos gaming em CachyOS/Linux.
> Uso: [README.md](README.md) · histórico: [CHANGELOG.md](CHANGELOG.md).

## O que é

- `bin/cachy-game` é o produto: um script Bash zero-dependência que monta o comando final (`gamescope`, `game-performance`, `mangohud`/`mangoapp`, `vkPost`, upscalers nativos do Proton).
- `cachy-wayland` é symlink para `cachy-game`; `--wayland` ativa o caminho Wayland nativo.
- `config/games.conf.example` documenta a sintaxe; a instalação copia para `~/.config/cachy-game/games.conf` somente se não existir.

## Comandos (verificados em 2026-12-12)

```bash
bash -n bin/cachy-game install.sh uninstall.sh tests/test_cachy_game.sh
shellcheck -S warning bin/cachy-game install.sh uninstall.sh tests/test_cachy_game.sh
bash tests/test_cachy_game.sh          # 70 passed, 0 failed
./install.sh                            # ~/.local/bin + ~/.config/cachy-game
./uninstall.sh
./bin/cachy-game --status
./bin/cachy-game --dry-run --explain -- /caminho/jogo.exe
```

- O CI (`.github/workflows/ci.yml`) roda exatamente `bash -n`, ShellCheck e a suíte.

## Definição de pronto

1. `bash -n` e `shellcheck -S warning` limpos.
2. `bash tests/test_cachy_game.sh` com **0 failed**; adicione teste para cada comportamento novo (a suíte usa mocks determinísticos).
3. Mudança visível ao usuário: atualize `CHANGELOG.md` e, se necessário, `README.md` e `config/games.conf.example`.
4. Release/versão: `VERSION` em `bin/cachy-game`, `pkgver` em `packaging/PKGBUILD` e o topo do `CHANGELOG.md` devem casar; a tag `vX.Y.Z` é a usada pelo PKGBUILD.
5. `git status` deve mostrar apenas o que você tocou; não reverta mudanças locais pré-existentes sem pedir.

## Regras técnicas que não podem quebrar

- Precedência: **CLI > `CACHY_*` > regra específica > regra `*` > auto-detecção**.
- `vkPost` com `gamescope` deve sempre ser injetado **após `gamescope --`** via `env ENABLE_VKPOST=1 ...` (nunca antes do `gamescope`, para o compositor não carregar `libvkpost.so`); `vkpost=off` / `--no-vkpost` exporta `DISABLE_VKPOST=1`.
- `--mangoapp` usa `mangoapp` dentro do gamescope; nunca combine com `MANGOHUD=1`.
- `cachy-wayland`/`--wayland` exporta **SDL2 e SDL3** (`SDL_VIDEODRIVER` e `SDL_VIDEO_DRIVER`); não remova um dos dois.
- Logs: `~/.local/state/cachy-game/{last-run.log,last-dryrun.log,history.log}`.
- Escopo: wrapper de runtime puro; não baixa, modifica nem injeta arquivos em pastas de jogos e não é bypass de anti-cheat.

## Não faça / Faça

- Não adicione dependência externa ao wrapper; use Bash + utilitários já pressupostos.
- Não altere a ordem de precedência sem teste e CHANGELOG.
- Não commite `pkg/`, `src/`, logs ou `.pkg.tar.*` (já no `.gitignore`).
- Para mudanças de comportamento, rode a suíte completa; para flags novas, adicione cobertura de `--dry-run`/`--explain`.
