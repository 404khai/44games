# Play Sector 44

Two ways to play on this Mac. Both use Godot 4.7.2 at `/Applications/Godot.app`.

## 1. Double-click `PLAY.command` (plays the current code)

Open Finder at this folder and double-click **PLAY.command**. It runs the game from `game/` with
Godot's runtime — no editor — so it always plays the code as it is right now. Terminal use:

```sh
./PLAY.command                                  # main menu
./PLAY.command -- demo=1 runner=killshot        # straight into the level, no menu, no cinematic
```

If macOS refuses to open it the first time, right-click it and choose **Open**, or run
`chmod +x PLAY.command` once. To use a different Godot, set `GODOT=/path/to/Godot ./PLAY.command`.

**The first launch waits a minute.** The runtime loads imported assets and global class names from
`game/.godot`, which only the editor writes, so `PLAY.command` runs one headless editor pass first
when that cache is missing or older than the newest script, scene or model. It prints
`refreshing the import cache` while it does. Every launch after that, with nothing changed since,
goes straight to the window.

## 2. The built app (frozen copy)

`~/Documents/sector44/Sector 44.app` — double-click to play, or drag it into the Dock. It is the
exported, ad-hoc-signed build: everything it needs is inside the bundle, so it runs even if the
project moves, and it needs neither Godot nor the first-run import pass. It is delivered as a
download, so if it is not there yet, play with `PLAY.command` meanwhile. It does **not** include later code changes; rebuild it with
`scripts/build_macos.sh` (see [docs/build.md](docs/build.md)) when you want a fresh frozen copy.

Ad-hoc signing is enough for this Mac. If a copy arrives from another machine, macOS quarantines it:
right-click → **Open** once, or `xattr -dr com.apple.quarantine "Sector 44.app"`.

## Controls

Read from the project's input map (`game/project.godot`), so this is what the game actually binds.

| Action | Keyboard / mouse | Gamepad |
|---|---|---|
| Move | `W` `A` `S` `D` | left stick |
| Look | mouse (the cursor is captured once you are in play) | right stick |
| Sprint | hold `Shift` | L3 (click: latches until you stop) |
| Walk toggle | `Alt` | D-pad left |
| Jump — also vault, mantle, ledge pull-up, wall jump, thruster burst | `Space` | A |
| Crouch, slide at sprint speed | `C` or `Ctrl` (toggle) | B |
| Interact, pick up, hack a reader | `E` | LB |
| Fire | left mouse button | right trigger |
| Aim (ADS) | right mouse button | left trigger |
| Reload | `R` | X |
| Melee, takedown | `F` | RB |
| Swap weapon | `1` or the mouse wheel | Y |
| Heal (medkit) | `Q` | D-pad down |
| Drop item | `G` | D-pad up |
| Pause menu | `Esc` | Start |
| Cycle lighting preset (debug) | `F2` | |
| Mission debug panel (debug builds) | `F3` | |

One button does all traversal: `Space` reads the geometry in front of the runner and picks jump,
vault, mantle or burst by itself. Full table in [docs/godot-project.md](docs/godot-project.md).

## Flags that skip the menu or the intro

Flags go after `--`. With `PLAY.command`:

```sh
./PLAY.command -- demo=1 runner=neuromancer        # no menu, no cinematic, into the level
./PLAY.command -- skip_intro=1                     # keep the menu, skip the cinematic on deploy
./PLAY.command -- demo=1 area=boiler objective=retrieve_bomb debug=1
./PLAY.command -- demo=1 checkpoint=1              # continue from the saved checkpoint
./PLAY.command --resolution 1280x720 -- demo=1 runner=sentinel
```

| flag | meaning |
|---|---|
| `demo=1` (also `level=1`, `skip_intro=1`) | boot into the level instead of the menu |
| `skip_intro=1` alone | keep the menu; the briefing's deploy goes straight to the level |
| `runner=killshot\|sentinel\|neuromancer` | which runner the level spawns |
| `area=drop\|entry\|l0\|sector_b\|boiler\|extraction` | where the runner stands on load |
| `objective=<id>` | force that objective live |
| `debug=1` | mission debug panel and force hooks |
| `checkpoint=1` | continue from the checkpoint on disk |

For the built app, pass the same flags after `--`:
`open "Sector 44.app" --args -- demo=1 runner=killshot`.
