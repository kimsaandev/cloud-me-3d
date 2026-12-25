# Cloud Me 3D

[한국어](README.ko.md)

**Stand still in front of a wall and watch your silhouette puff up into a cloud with a face.** Cloud Me 3D is an interactive projection piece built with Godot 4 and a webcam. It copies your pose, turns it into a soft 3D cloud and lets it float into the sky.

![A simulated visitor walks in, raises both arms and holds still while 3, 2, 1 counts down. The silhouette becomes a smiling cloud and rises.](docs/cloud-me-demo.gif)

*This is the running program. The visitor is simulated by `sender.py --fake`, so no camera was used. On-screen messages are in Korean.*

## See it without a camera

Install [Godot 4.7 or newer](https://godotengine.org/download/), then get the project:

```sh
git clone https://github.com/kimsaandev/cloud-me-3d.git
cd cloud-me-3d
godot --path .
```

On Windows you can double-click `Start.cmd` instead. It finds Godot on your PATH or in the WinGet folder.

With no webcam signal, a demo guest turns into a cloud every seven seconds. Press Space to add one yourself.

## Use your webcam

The camera program was set up with Python 3.12. MediaPipe may not install on newer versions.

```sh
py -3.12 -m venv C:\venvs\cloudme
C:\venvs\cloudme\Scripts\pip install -r requirements.txt
C:\venvs\cloudme\Scripts\python sender.py --preview
```

Keep the environment in a short path on Windows. MediaPipe can fail to load its DLLs from a very long one. The first run downloads a person segmentation model of about 250 KB.

1. Start the Godot project, then `sender.py`.
2. Place the camera so it sees the wall and the floor in front of it. Feet must be in the picture.
3. Ask someone to stand where visitors should stand and press P. This sets the standing area.
4. Hold a pose for 2.5 seconds.

Testing at a desk? Your feet are out of view, so press Z to turn the foot check off.

| `sender.py` option | Use |
| --- | --- |
| `--cam 1` | Pick another webcam |
| `--preview` | Show the camera with detected people tinted. Q closes it |
| `--mirror` | Flip left and right, useful with a laptop camera |
| `--host`, `--port` | Send to Godot on another PC. The default is `127.0.0.1:4242` |
| `--fake` | Send a simulated visitor. Needs only NumPy and OpenCV |

## Controls

| Key | Action |
| --- | --- |
| P | Set the standing area from the person in view |
| Z | Turn the foot check on or off |
| M | Mirror the silhouette |
| C | Make a cloud now from the person in view |
| Space | Add a demo guest |
| D | Show the received mask, movement and hold time |
| F | Fullscreen |
| Esc | Quit |

P, Z and M are remembered for the next run.

## How it works

1. [sender.py](sender.py) finds people with MediaPipe and sends a 128 × 96 mask over UDP about 20 times a second. Camera images stay on the PC running it.
2. [live.gd](live.gd) keeps only people whose feet are in the standing area, so passers-by are ignored. It measures how much the mask changes and starts the countdown when it settles.
3. [silhouette.gd](silhouette.gd) fills the shape with spheres, starting from the thickest part, and finds the head for the face.
4. [cloud_soft.gdshader](cloud_soft.gdshader) blends those spheres into one distance field and raymarches it, with soft light, shaded creases and a fuzzy edge.
5. [cloud.gd](cloud.gd) inflates the cloud, lifts it, blinks its eyes and lets it drift. The sky holds up to seven people.

Any program can replace the webcam. Send a UDP packet with `CM1`, the bytes 128 and 96, then 12,288 mask bytes from top to bottom.

## Tuning

| Setting | Where |
| --- | --- |
| Hold time, movement tolerance, mask threshold | `cfg` at the top of [live.gd](live.gd) |
| How softly the spheres merge, fuzz, shade colour | `blend_k`, `fuzz`, `col_shadow` in [cloud_soft.gdshader](cloud_soft.gdshader) |
| How plump the clouds are | `din[i] * 1.2 + 0.6` in [silhouette.gd](silhouette.gd) |

## What still needs work

- The mask is not aligned with the projected picture yet. The ground follows the standing area and the horizontal position follows the middle of the camera image, so the cloud may appear a little beside the visitor.
- The complete flow was checked with simulated visitors on Windows 11. A real wall, projector and crowd still need testing.
- There are no automated tests.

[Third-party notices](THIRD_PARTY_NOTICES.md) · [MIT License](LICENSE)
