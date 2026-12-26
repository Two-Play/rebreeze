# ReBreeze Glass: the blur as an effect of our own

`kwin/effects/rebreeze-glass` is a compiled KWin effect that takes the place
of KWin's own blur. It is optional: without it everything works as before,
with KWin's blur.

It exists for two things KWin's blur does not do:

1. **Windows stay glass where KWin's blur gives up.** In the overview, in
   the window switcher and wherever an effect paints a window somewhere
   else, KWin's blur is skipped and the window is plainly see-through.
   ReBreeze Glass gives the window a stand-in there.
2. **The glass keeps its colour.** KWin's blur passes a white window behind
   as white, and light text on it is unreadable. ReBreeze Glass pulls the
   blurred picture into the brightness range of the colour scheme: dark
   glass stays dark, light glass stays light, whatever is behind.

| | KWin's blur | ReBreeze Glass |
|---|---|---|
| over a white window | ![before](screenshots/glass-before-white.png) | ![after](screenshots/glass-after-white.png) |
| over a picture | ![before](screenshots/glass-before-photo.png) | ![after](screenshots/glass-after-photo.png) |
| in the overview | ![before](screenshots/glass-before-overview.png) | ![after](screenshots/glass-after-overview.png) |

(Pictures of the test, `kwin/effects/rebreeze-glass/tests/run.sh`: a test
window that asks for blur and paints nothing but text. More:
[light scheme](screenshots/glass-after-photo-light.png),
[a thumbnail painted by an effect](screenshots/glass-after-thumbnail.png).)

## Use

```bash
./glass.sh install     # build in the toolbox, install to ~/.local
./glass.sh enable      # ReBreeze Glass on, KWin's blur off, in one step
./glass.sh status
./glass.sh disable     # back to KWin's blur as it was
./glass.sh uninstall
./glass.sh test        # the test in a throw-away session; installs nothing
```

After the first `enable`, sign out and in again: KWin only finds the plugin
once the session knows the folder in `~/.local`
(`~/.config/environment.d/rebreeze-glass.conf`).

The toolbox needs, next to what `settings.sh` lists:
`kwin-devel libepoxy-devel libdrm-devel kdecoration-devel`.

In the settings app, the look page (Personalization) has a switch **ReBreeze Glass** and
two sliders (blur strength, tint) once the effect is installed. The
transparency switch there switches whichever blur is in use.

### After a KWin update: build again

KWin's effect interface is not stable between versions, and KWin refuses a
plugin that was built for another one. So after an update of KWin:

```bash
./glass.sh install
```

Until then nothing breaks: KWin does not load the old plugin, and
`rebreeze-glass-check` (run at sign-in while the effect is switched on)
loads KWin's own blur for that session and shows a notification with the
command above. `./glass.sh install` and `enable` refuse a plugin that was
built for another KWin than the one installed, or that does not load
against the installed libraries; the toolbox and the system have to carry
the same KWin and Qt packages.

## What it does

The blur itself is KWin's (dual Kawase, the same passes and the same
strengths); it applies to the same windows: those that ask for blur
(`ext-background-effect-v1`, on X11 `_KDE_NET_WM_BLUR_BEHIND_REGION`) and
decorations that ask for it. Only one blur can serve these requests, so
**ReBreeze Glass unloads KWin's blur when it loads** and `glass.sh` writes
both settings in one step. Unloading ReBreeze Glass does not load KWin's
blur by itself; `./glass.sh disable` and the settings app do.

### The glass colour

After blurring, every pixel goes through
(`glasscolor.h`, the same code in the shader and in the test):

1. brightness is squeezed into a range: `y' = lumMin + y · (lumMax − lumMin)`
   (dark scheme: up to `1 − 0.8 · Luminosity`, by default 0 … 0.44;
   light scheme: from `0.8 · Luminosity`, by default 0.56 … 1);
2. colour is kept and strengthened (`Saturation`), scaled with the range;
3. the result is mixed with the tint (`TintStrength`), by default the
   window background of the colour scheme.

The glass itself is opaque: what the window paints on top keeps its own
transparency, but nothing behind reaches the screen unblurred or unclamped.

Measured by the test (text colour of the scheme against the worst pixel of
the glass, WCAG contrast; the limit is 4.5:1):

| scheme | behind the window | KWin's blur | ReBreeze Glass |
|---|---|---|---|
| dark | white | 1.03:1 | 10.24:1 |
| dark | black | | 18.93:1 |
| dark | picture | 1.75:1 | 11.36:1 |
| light | white | | 16.39:1 |
| light | black | | 10.19:1 |
| light | picture | | 12.17:1 |
| dark, in the overview | white above, black below | see-through | 10.58:1 |
| light, in the overview | black | see-through | 10.19:1 |
| dark, thumbnail by an effect | white | | 10.24:1 |

`glass-colortest` checks the same for the default values without a
compositor (it runs in CI).

### Where KWin's blur gives up, and what happens instead

KWin 6.8 (`src/plugins/blur/blur.cpp`, `shouldBlur`) does not blur a window
when a full-screen effect is active, or when the window is painted scaled,
moved or otherwise transformed, unless an effect explicitly asks for blur
(`WindowForceBlurRole`: sliding popups, the open and close animations).
Thumbnails are worse off: KWin paints them straight from the window's
items, and no effect is asked at all.

| case | KWin's blur | ReBreeze Glass |
|---|---|---|
| window where it is, untransformed | blur | live blur, glass colour |
| effect asks for blur (sliding popups, open/close/minimise animations) | blur | live blur at the transformed place, glass colour |
| overview, desktop grid, present windows (thumbnails under a full-screen effect) | see-through | **plate**: an opaque picture of the window's last blurred backdrop in the glass colour, put into the window as an item below its contents, so every thumbnail of it shows it |
| window switcher (Alt+Tab) thumbnails | see-through | plate, while the switcher is open |
| windows painted by a full-screen effect through the effect chain (cube, desktop slide of some effects, …) | see-through | **stand-in**: the last blurred backdrop is painted opaque at the transformed place |
| window painted scaled or moved by another effect (thumbnail aside, wobbly windows, …) | see-through | stand-in |
| panels and docks while a full-screen effect is active | see-through | stand-in (they are painted through the chain) |
| task bar previews, screen sharing of a single window, window screenshots | see-through | **not covered**, see below |

A window that was never blurred live (it opened while the overview was
open) gets the plain glass colour.

## Limits

- **Task bar previews, single-window screen casts and window screenshots**
  are painted from the window's items outside of any effect, at any time.
  A plate that is always there would be painted under the live blur as
  well, so it is only put in while a full-screen effect or the window
  switcher is active. These pictures are see-through as they are with
  KWin's blur.
- The plate and the stand-in are **snapshots**: they show what was behind
  the window when it was last blurred live, not what is behind it now.
  That is what makes them possible (in a thumbnail there is no "behind").
  The plate is read back from the GPU once when the overview opens
  (a small picture: it is blurred) and only for 8 bit targets; with HDR or
  deep colour the plate has the plain glass colour.
- **One look per scheme**, not per window: every blurred window gets the
  dark or the light glass (from the colour scheme's window background, or
  `Scheme=dark|light`). A light app under a dark scheme that asks for blur
  gets dark glass.
- The colour maths runs on the values as they are in the framebuffer;
  with HDR or night light the result is approximately, not exactly, the
  tint.
- The contrast KWin feature of older versions (`contrastEnabled`) does not
  exist in KWin 6.8 and is not replaced.

## Settings

`kwinrc`, group `[Effect-rebreezeglass]`; read at load and on
`reconfigureEffect` (the settings app does that). No settings module.

| key | default | |
|---|---|---|
| `BlurStrength` | 12 | 1 … 15, as KWin's blur |
| `NoiseStrength` | 3 | 0 … 14, grain against banding; 0 = none |
| `Scheme` | `auto` | `auto` (from the colour scheme), `dark`, `light` |
| `TintDark`, `TintLight` | empty | a colour; empty = the scheme's window background |
| `TintStrengthDark`, `TintStrengthLight` | 55 | 0 … 100 |
| `LuminosityDark`, `LuminosityLight` | 70 | 0 … 100, how far brightness is clamped |
| `SaturationDark`, `SaturationLight` | 160 | per cent |

`[Plugins] rebreezeglassEnabled` switches the effect. A change of the
colour scheme is picked up while running.

## Cost

The passes are those of KWin's blur plus one sentence of arithmetic in the
last shader; work is only done for the part of a blurred window that is
actually repainted (nothing for covered or off-screen windows, the same
damage handling as KWin's blur). The stand-in costs one textured rectangle,
the plate one read-back per window when the overview opens.

The test measures frames per second with a moving backdrop under a
640×400 glass window in the nested session (Intel ADL GT2, 1280×800, not
synchronised to a display): without blur 647, KWin's blur 690, ReBreeze
Glass 772. The differences are within what the measurement scatters from
run to run; it says "no measurable extra cost", not "faster". Numbers on a
real display with real panels have to come from a real session.

## Tests

- `kwin/effects/rebreeze-glass/tests/run.sh` (or `./glass.sh test`): a
  nested `kwin_wayland --virtual` with a private bus and private folders.
  Loads the effect from the build folder, measures the contrast for both
  schemes over white, black and a picture, checks the overview and a
  thumbnail painted by an effect, unloads again and checks that KWin's blur
  is back. Says so plainly when there is no OpenGL.
- `glass-colortest`: the colour maths alone.
- `tools/tests/scripts.sh`: `glass.sh` with stand-ins (refuses a plugin for
  another KWin, enables and disables both blurs in one step).
- CI builds the plugin and runs `glass-colortest` when `kwin-devel` can be
  installed on the runner, and says so when not.
