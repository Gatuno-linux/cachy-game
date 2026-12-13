# AGENTS.md — cachy-game

> Escopo: wrapper Bash único para lançamentos gaming em CachyOS/Linux.
> Uso: [README.md](README.md) · histórico: [CHANGELOG.md](CHANGELOG.md).

## O que é

- `bin/cachy-game` é o produto: um script Bash zero-dependência que monta o comando final (`gamescope`, `game-performance`, `mangohud`/`mangoapp`, OptiScaler, upscalers Proton).
- `cachy-wayland` é symlink para `cachy-game`; `--wayland` ativa o caminho Wayland nativo.
- `config/games.conf.example` documenta a sintaxe; a instalação copia para `~/.config/cachy-game/games.conf` somente se não existir.

## Comandos (verificados em 2026-12-13)

```bash
for f in bin/cachy-game install.sh uninstall.sh tests/test_cachy_game.sh; do bash -n "$f"; done
shellcheck -S warning bin/cachy-game install.sh uninstall.sh tests/test_cachy_game.sh
bash tests/test_cachy_game.sh          # 149 passed, 0 failed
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

Para gerar o arquivo da release, execute `packaging/source-archive.sh` com saída redirecionada, atualize o SHA-256 do PKGBUILD e publique o arquivo junto da tag.

## Regras técnicas que não podem quebrar

- Precedência: **CLI > `CACHY_*` > regra específica > regra `*` > auto-detecção**.
- OptiScaler é detectado apenas por `stat(2)` (existência/mtime) das 7 proxy DLLs; o script **não lê, baixa, hasheia nem modifica** DLLs/jogos.
- `fsr4=on`/versão, `fsr3`, `xess`, `dlss` devem **auto-yield** quando um proxy OptiScaler existir; `fsr4=force` é a única exceção explícita.
- `--mangoapp` usa `mangoapp` dentro do gamescope; nunca combine com `MANGOHUD=1`.
- `cachy-wayland`/`--wayland` exporta **SDL2 e SDL3** (`SDL_VIDEODRIVER` e `SDL_VIDEO_DRIVER`); não remova um dos dois.
- Logs: `~/.local/state/cachy-game/{last-run.log,last-dryrun.log,history.log}`.
- Escopo: não é bypass de anti-cheat; não adicione injeção/proxy para jogos online com anti-cheat.

## Não faça / Faça

- Não adicione dependência externa ao wrapper; use Bash + utilitários já pressupostos.
- Não altere a ordem de precedência sem teste e CHANGELOG.
- Não commite `pkg/`, `src/`, logs ou `.pkg.tar.*` (já no `.gitignore`).
- Para mudanças de comportamento, rode a suíte completa; para flags novas, adicione cobertura de `--dry-run`/`--explain`.
