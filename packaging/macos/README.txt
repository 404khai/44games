SECTOR 44 - macOS build

  Sector 44.app    the game (universal: Apple Silicon and Intel)
  PLAY.command     fallback launcher that plays the game in your installed Godot editor
  README.txt       this file

INSTALL
  Double-click sector44-macos.zip to unpack it, then run Sector 44.app in place or
  drag it into Applications. Godot is not needed to play the app; the engine and the
  game data are both inside the bundle.

FIRST LAUNCH
  The app is ad-hoc signed but not notarized: it was packed on a Linux machine with no
  Apple developer identity, so macOS quarantines it and refuses the first double-click
  with "Sector 44 cannot be opened because the developer cannot be verified".

  Either right-click (or Control-click) the app, choose Open, and confirm Open on the
  warning - once is enough, macOS remembers it. Or run this in Terminal once:

      xattr -dr com.apple.quarantine "/Applications/Sector 44.app"

  Use the path you actually put the app at (drop the /Applications/ prefix if you run
  it out of the unzipped folder).

REQUIREMENTS
  macOS 11 or newer on Apple Silicon, macOS 10.12 or newer on Intel, about 250 MB
  of disk. Keyboard and mouse or a gamepad.

FALLBACK LAUNCHER
  If the bundle will not start, double-click PLAY.command. It opens the same commit in
  the Godot 4.7 you already have installed instead of the packed runtime, so it wants
  a Godot 4.7 app (/Applications/Godot.app by default) and a checkout of the
  repository. It looks for the game folder next to itself, then in
  ~/Developer/44games, and otherwise asks you to pick the folder that holds
  project.godot. Set GODOT=/path/to/Godot or SECTOR44_GAME=/path/to/game to override.

WHAT IS IN THE BUNDLE
  Contents/MacOS/Sector 44          universal engine binary, Godot 4.7.2
  Contents/Resources/Sector 44.pck  the game: scenes, models, textures, audio
  Contents/Info.plist               bundle id com.44games.sector44, name Sector 44
  Contents/Resources/icon.icns      the game icon

BUILD
  Built from commit @COMMIT@ (@DATE@) by scripts/build_macos_cloud.sh on Linux with
  the Godot 4.7.2 export templates; see docs/build.md. Before signing, the pack
  was booted for 240 frames out of this bundle under the Linux engine with no
  errors, which is what the build host can prove about the data.
