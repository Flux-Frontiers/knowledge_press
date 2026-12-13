# Forest Viewer keys

The title bar shows frames per second and GPU time. The full list, with
command-line options, is in [README.md](README.md).

## Guided tour

| Key | Action |
|---|---|
| I | Start the tour from where the cart stands; I again ends it |
| Z | Read it aloud, or stop (starts silent) |
| W | Hurry it along |
| Arrows or drag | Look around |

Steering, braking or reversing also ends it. The next I picks up the lap where
you left off, until you quit.

## Cart

| Key | Action |
|---|---|
| R | Get in or out |
| W / S | Drive forward / back |
| A / D | Steer |
| Shift | Faster |
| Space | Brake |
| `-` / `=` | Gentle / brisk pace |
| X | Change the view: behind, seat, high |
| Arrows or drag | Look around |

## Out of the cart

| Key | Action |
|---|---|
| W A S D | Move |
| E or Space / Q or C | Up / down |
| Shift | Move 4x faster |
| `-` / `=` | Slower / faster |
| Arrows, drag or two-finger scroll | Look around |

## World

| Key | Action |
|---|---|
| N | Next season |
| L | Next time of day |
| J | Lantern trail to the next grove, then off |
| F | Fog: light, medium, heavy, off |
| G | Wind on or off |
| K | Meteors: real rate, ten times it, then each shower |

## Picture

The panel at the top right shows the level in force and the speed. Click a
level or press its number.

| Key | Action |
|---|---|
| 1 | Best: ray-traced shadows and sky shading |
| 2 | High: ray-traced shadows, soft sky shading |
| 3 | Balanced: mapped shadows, soft sky shading (no rays; what M1 and M2 get) |
| 4 | Fast: like Balanced, with fewer distant leaves |
| Tab | Hide or show the panel |

On M1 and M2 only Balanced and Fast are there, as 1 and 2. These keys change
one thing at a time, and the panel then says "your own settings":

| Key | Action |
|---|---|
| O | Shadows on or off |
| B | Sky shading: 1, 2 or 4 rays, off. With shadow maps the first three look the same |
| V | All leaves on or off |
| `[` / `]` | Fewer / more leaves |
| `,` / `.` | Full leaf detail nearer / farther |
| `0` | Full leaf detail everywhere (slow) |
| T | With fewer leaves: larger leaves that fill the crowns, or thinner crowns |
| U | Render scale: 50, 67, 75, 100% |
| Y | Upscaler: native, spatial, temporal |

## Other

| Key | Action |
|---|---|
| M | Mouse-look on or off |
| Esc | Let go of every key and leave mouse-look |
| H | Back to the start |
| P | Print the camera position to the terminal |
| Cmd-? | Help: this page |
| Cmd-Q | Quit |

## Movie maker (`make cinema`, or Forest Viewer on the Desktop)

| Key | Action |
|---|---|
| P, or Space on the map or timeline | Play or pause the path |
| Return | Put the view into the path at the playhead |
| Delete on the map or timeline | Remove the point picked |
| Left / Right on the timeline | Back or on one frame |
| W A S D, E / Q, arrows or drag | Fly the view by hand |
| Cmd-Z / Shift-Cmd-Z | Undo / redo |
| Cmd-S / Cmd-R | Save the shot / film it |
