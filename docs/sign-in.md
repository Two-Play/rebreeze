# Sign-in screen

[← back to the README](../README.md)

SDDM theme `sddm/rebreeze`, in two steps: first a lock
view with the sharp wallpaper, a large clock and an optional weather widget. A key
press or click slides the clock away, blurs the background and brings up the
sign-in (user picture, name, round password field, no card); typed characters go
straight into the field. Escape or one minute without input returns to the lock
view. The sign-in shakes on a wrong password and fades to black on success.
Bottom left: session and keyboard layout; bottom right: sleep/restart/shut down.
The background is the current Plasma wallpaper (`--no-wallpaper`: dark background
with a slowly moving color shimmer in the accent color).
The same look for Plasma's lock screen and log-out dialog: [lock screen](lock-screen.md).

SDDM themes are installed system-wide, so the script asks for sudo once.
The background image is copied into the theme folder
(`/usr/share/sddm/themes/rebreeze`), where every user of the computer can read
it (SDDM runs as its own user); pick `--no-wallpaper` for a private picture.
The theme that was active before is remembered (`.previous`) and comes back
with `--remove`, also after installing again:

```bash
./sddm.sh --test                # just preview, in a window
./sddm.sh                       # install, accent as the active color scheme
./sddm.sh --wallpaper ~/Pictures/mountains.jpg   # different image
./sddm.sh --no-wallpaper        # without an image
./sddm.sh --weather London      # weather on the lock view (Open-Meteo, no account)
./sddm.sh --remove              # back to the previous sign-in screen
./sddm.sh --screens             # sign-in on the Plasma main screen (screen layout to SDDM)
```

After signing in, the global theme shows its own start screen instead of the
KDE spinner: on black (the sign-in screen fades to black) a ring of dots in
the accent colour races round, with "Welcome"
below. It comes with `install.sh` (`look-and-feel/…/contents/splash`).
