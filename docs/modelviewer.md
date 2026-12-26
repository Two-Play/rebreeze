# 3D Viewer

[← back to the README](../README.md)

![3D Viewer](screenshots/modelviewer.png)

`apps/modelviewer` (program `rebreeze-modelviewer`) shows 3D models to turn
around, light and look at from every side, and plays the animations they
contain. It is built from the same parts as the other ReBreeze apps.

- **Formats**: glTF 2.0 (`.gltf`, `.glb`), Wavefront OBJ with its MTL file and
  textures, STL (binary and text), PLY and FBX; COLLADA, 3DS, 3MF and OFF
  open as well. The model is read by Qt Quick 3D's `RuntimeLoader` (assimp).
- **Open**: a file on the command line (`rebreeze-modelviewer robot.glb`),
  dropped on the window, with the file dialog (Ctrl+O) or with *Open with* –
  the start menu entry lists the 3D types, and the install adds MIME types
  for PLY and FBX, which the system does not know yet.
- **Start page**: the recently opened files as tiles with a small picture
  of each model (made when it was open); right-click to open, show in the
  folder or remove one. Without recent files an empty state with *Open
  file*. Files that could not be shown are not kept.
- **Navigation**: left button turns around the model, right or middle button
  moves the view, the wheel or a pinch comes nearer. *Reset view* (R,
  double click) frames the whole model again from the usual side, and stays
  framed when the window changes size. *View* shows it from the front,
  back, left, right, top or bottom (keys 1–6).
- **Scene pane** (Ctrl+L): three lights – *Studio*, *Outdoor* and *Neutral*,
  each with image based light from a procedural sky and its own direct
  lights –, the background (*Dark*, *Light*, *Gradient* or *Window*, where
  the window and its Mica show through), a grid on the floor (G) and a soft
  shadow under the model.
- **Display** (W cycles): *Shaded*, *Wireframe*, *Shaded with wireframe*,
  *Normals* (the direction of each surface as a colour) and *UV check* (a
  lettered checker on every surface shows how textures lie). *Textures*
  (T) takes the pictures off the materials and puts them back.
- **Animations**: a bar at the bottom when the model has any – play/pause
  (Space), which animation, a time line to jump to a moment, speed from
  0.25× to 2×. They start when the model opens (setting).
- **Info pane** (Ctrl+I): file name, format, size and date; vertices,
  triangles, meshes, materials and the size of the bounding box; the
  animations with their length.
- **Save picture** (Ctrl+S): the view as PNG – background, model, grid and
  shadow, with see-through pixels on the *Window* background. A message
  offers *Show in folder*.
- **Settings** (Ctrl+,): the app's own title bar (the tool bar becomes the
  title bar, with the window buttons, as in Files and Terminal), playing
  animations at once, remembering recent files, reset.

Other keys: +/− zoom, F11 full screen, Ctrl+W closes the model, Esc leaves
full screen or the settings.

Qt Quick 3D is used only from QML (`QtQuick3D`, `QtQuick3D.AssetUtils`,
`QtQuick3D.Helpers`): the build in the toolbox needs no Qt Quick 3D headers
(the toolbox has none), the program needs `qt6-qtquick3d` on the host. The
numbers of the info pane come from the same assimp library, loaded at run
time through its C interface – no `assimp-devel` needed. Without it the
model still shows, only the counts stay empty.

```bash
./modelviewer.sh install     # build in the toolbox, install to ~/.local
./modelviewer.sh run [file]  # start it from the build folder
./modelviewer.sh test        # the tests below, dark, light and German
./modelviewer.sh uninstall
```

`apps/modelviewer/tests/run.sh` writes small test models
(`tests/makemodels.py`: a textured glTF cube with two animations, a GLB with
two parts, an OBJ pyramid with MTL and texture, a binary STL, a PLY with
vertex colours and a broken file) and drives the window in a throw-away
session (nested KWin, private D-Bus bus and folders): loading, the counts,
the camera, display modes, light and background, animations, saving a
picture, recent files, settings and the own title bar.
`REBREEZE_TEST_SCHEME=light|dark` and `REBREEZE_TEST_LANGUAGE=de` choose the
look and language; a second argument is a folder for screenshots of every
step.
