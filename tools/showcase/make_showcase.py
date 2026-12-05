"""Makes the website's "See it move" animation (showcase.webp) from the current game.

    python tools/showcase/make_showcase.py [--out FOLDER] [--godot PATH]

Runs record_showcase.gd in a real window (not headless; it takes a few minutes), keeps every second frame (10 fps, real speed)
and writes FOLDER/showcase.webp. FOLDER defaults to a folder in the system's temp directory, so nothing lands in the repo.
It does not publish anything. After a new scene, update the animation's caption and running time on the page.
"""
import argparse
import glob
import os
import shutil
import subprocess
import sys
import tempfile

from PIL import Image

GODOT = r"C:\Users\bucki\Desktop\Godot_v4.7.2-stable_win64.exe\Godot_v4.7.2-stable_win64.exe"
ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--out", default=os.path.join(tempfile.gettempdir(), "eye_of_bell_showcase"))
    parser.add_argument("--godot", default=os.environ.get("GODOT", GODOT))
    args = parser.parse_args()

    out = os.path.abspath(args.out)
    frames_dir = os.path.join(out, "frames")
    shutil.rmtree(frames_dir, ignore_errors=True)
    os.makedirs(frames_dir)
    run = subprocess.run(
        [args.godot, "--path", ROOT, "--fixed-fps", "20", "-s", "tools/showcase/record_showcase.gd"],
        env=dict(os.environ, SHOWCASE_FRAMES=frames_dir.replace(os.sep, "/")),
        capture_output=True, text=True, errors="replace", timeout=900,
    )
    log = run.stdout + run.stderr
    for line in log.splitlines():
        if line.startswith(("frames ", "LINE ")) or "SCRIPT ERROR" in line:
            print(line)
    files = sorted(glob.glob(os.path.join(frames_dir, "f*.png")))
    if run.returncode != 0 or "SCRIPT ERROR" in log or not files:
        sys.exit("The recording failed (exit %d, %d frames).\n%s" % (run.returncode, len(files), log[-2000:]))

    frames = [Image.open(f).convert("RGB") for f in files[::2]]
    target = os.path.join(out, "showcase.webp")
    frames[0].save(target, save_all=True, append_images=frames[1:], duration=100, loop=0, quality=52, method=4)
    print("%s: %.1f s, %.1f MB" % (target, len(frames) / 10.0, os.path.getsize(target) / 1e6))


if __name__ == "__main__":
    main()
