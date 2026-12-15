# Deepshot

A pixel-physics roguelike shooter. You drop a lone scout onto an alien colony world and blast,
drill and burn your way down through a cave where every pixel is simulated: sand falls, water and
lava flow, fungus burns, methane flashes, acid eats the rock. Fit chips into your weapons to chain
effects together, and kill the Maw that guards each level's exit portal.

Made with Godot 4.8. Sprites are drawn with Aseprite scripts; sounds are synthesised in code.

## Play

1. Install [Godot 4.8](https://godotengine.org/download).
2. Clone this repo and open `project.godot` in Godot (or run `godot --path .`).
3. Press F5. The game runs fullscreen at 1080p.

## Controls

| Key | Action |
|---|---|
| A / D | Move |
| W / Space | Jump, hold to fly on the jetpack |
| Left click | Fire |
| Right click | Drill (blue crystal refills energy, red heartstone restores armour) |
| 1-9, mouse wheel, Q / E | Switch weapon |
| Tab or F | Open the modify bench and fit mod chips into the weapon |
| S (at a kiosk) | Buy a chip with energy |
| Esc | Pause |

## How it plays

- **Energy** is your ammo and your money. You start with 160 and get more only by drilling the
  glowing blue crystal.
- **Mod chips** (44 of them, in six kinds: form, multiplier, path, on-hit, trigger, stat) are read
  left to right. A trigger chip (split, cluster, timer) hands every chip after it to the
  projectiles it releases, so chains nest. Four kiosks on the surface sell chips each level; a few
  more lie in the caves.
- **Hazards:** lava, fire, acid, methane pockets, fire vents. Fire sets you alight until it burns
  out or you reach water. Violet bedrock shelves can't be broken, so you have to find the gaps.
- **Enemies** come in groups (crawler packs, drone wings, swarms, spitters, brutes, worms) and you
  only see what's in your line of sight.
- **The Maw** sleeps in the great hall at the bottom of each level. The portal stays sealed until
  it's dead.

## Project layout

```
scripts/        game.gd (the game), sand.gd (the cell simulation), mods.gd (weapon chips),
                lighting/lightmap shaders, sprites.gd (Aseprite sheet loader)
art/            Aseprite sources
assets/sprites/ exported sprite sheets (PNG + JSON)
tools/art/      build_sprites.lua, build_maw.lua (generate the .aseprite files), export.sh
tools/          make_sounds.py (synthesises sounds/), dev/ (scripted test runs)
```

Rebuild the art: `aseprite -b --script-param out=art --script tools/art/build_sprites.lua`
(add `force=1` to overwrite), then `tools/art/export.sh`.

## License

GPL-3.0-or-later. You're free to use, change and share it. If you distribute a
modified version, it must also be open source under the GPL. See [LICENSE](LICENSE).
