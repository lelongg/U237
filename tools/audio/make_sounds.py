"""Build the game's sound bank from CC0 sources.

Usage: python3 tools/audio/make_sounds.py [game/assets/sounds]

Downloads the CC0 recordings listed in SOURCES (cached in out/audio_cache/),
cuts, mixes, loops and normalises them with numpy, synthesises the belfry bell,
and writes mono Ogg Vorbis files. Credits go to LICENSE.txt next to the output.
"""

import pathlib
import subprocess
import sys
import urllib.request

import numpy as np

RATE = 44100
ROOT = pathlib.Path(__file__).resolve().parents[2]
CACHE = ROOT / "out" / "audio_cache"
OGA = "https://opengameart.org/sites/default/files/"

SOURCES = {
    "wind_mild": (
        OGA + "wind%20background%20noise%202.wav",
        "https://opengameart.org/content/mild-wind-background-noise",
        "bashar3a",
    ),
    "wind_strong": (
        OGA + "windy_ambiance.ogg",
        "https://opengameart.org/content/windy-ambient-noise",
        "some-weirdo",
    ),
    "horror": (
        OGA + "ambient_horror.wav",
        "https://opengameart.org/content/ambient-horror",
        "techiew",
    ),
    "crowd": (
        OGA + "crowd_shouting.ogg",
        "https://opengameart.org/content/crowd-shoutingspeaking-ambience",
        "starninjas",
    ),
    "crow": (
        OGA + "crow.ogg",
        "https://opengameart.org/content/crow",
        "fvcalderan",
    ),
    "crow_caw": (
        OGA + "crow_caw.wav",
        "https://opengameart.org/content/crow-caw",
        "zeroisnotnull",
    ),
    "rat": (
        OGA + "montage-sfx-20130922%40153659.ogg",
        "https://opengameart.org/content/squeaky-rat",
        "qubodup",
    ),
    "fire": (
        OGA + "fire.wav",
        "https://opengameart.org/content/fireplace-sound-loop",
        "pagdev",
    ),
    "flame": (
        OGA + "flame.ogg",
        "https://opengameart.org/content/catching-fire",
        "themightyglider",
    ),
    "rip": (
        OGA + "rippingintomeat.mp3",
        "https://opengameart.org/content/ripping-into-meat",
        "eldritch-grim",
    ),
    "snarl_attack": (
        OGA + "monster-snarl-attack.ogg",
        "https://opengameart.org/content/monster-snarls",
        "darsycho",
    ),
    "roar": (
        OGA + "monster_roar.wav",
        "https://opengameart.org/content/cc0-deep-monster-roar",
        "trazzz123",
    ),
    "creatures": (
        OGA + "80-CC0-creature-SFX_0.zip",
        "https://opengameart.org/content/80-cc0-creature-sfx",
        "rubberduck",
    ),
    "growls": (
        OGA + "monster_-_starninjas.zip",
        "https://opengameart.org/content/16-monster-growls",
        "starninjas",
    ),
    "rpg": (
        OGA + "RPGsounds_Kenney.zip",
        "https://opengameart.org/content/50-rpg-sound-effects",
        "Kenney",
    ),
    "ui": (
        OGA + "kenney_interfaceSounds.zip",
        "https://opengameart.org/content/interface-sounds",
        "Kenney",
    ),
    "medieval": (
        OGA + "medieval_sfx_textures_1_of_2.7z",
        "https://opengameart.org/content/medieval-sound-effects-weapon-textures",
        "Ben Jaszczak & Brian Nelson (Still North Media)",
    ),
}


def fetch(key: str) -> pathlib.Path:
    url = SOURCES[key][0]
    path = CACHE / key / url.rsplit("/", 1)[1].replace("%20", "_").replace("%40", "@")
    if not path.exists():
        path.parent.mkdir(parents=True, exist_ok=True)
        print("download", url)
        urllib.request.urlretrieve(url, path)
    marker = path.parent / ".extracted"
    if path.suffix == ".zip" and not marker.exists():
        subprocess.run(["unzip", "-qo", str(path), "-d", str(path.parent)], check=True)
        marker.touch()
    if path.suffix == ".7z" and not marker.exists():
        subprocess.run(["7z", "x", "-y", f"-o{path.parent}", str(path)], check=True,
                       stdout=subprocess.DEVNULL)
        marker.touch()
    return path


def member(key: str, name: str) -> pathlib.Path:
    folder = fetch(key).parent
    found = sorted(folder.rglob(name))
    if not found:
        raise FileNotFoundError(f"{name} in {key}")
    return found[0]


def load(path: pathlib.Path, filters: str = "") -> np.ndarray:
    cmd = ["ffmpeg", "-v", "error", "-i", str(path), "-ac", "1", "-ar", str(RATE)]
    if filters:
        cmd += ["-af", filters]
    cmd += ["-f", "f32le", "-"]
    raw = subprocess.run(cmd, check=True, capture_output=True).stdout
    return np.frombuffer(raw, dtype=np.float32).astype(np.float64)


def cut(a: np.ndarray, start: float, end: float) -> np.ndarray:
    return a[int(start * RATE):int(end * RATE)].copy()


def fade(a: np.ndarray, fade_in: float = 0.005, fade_out: float = 0.05) -> np.ndarray:
    a = a.copy()
    n_in, n_out = int(fade_in * RATE), int(fade_out * RATE)
    if n_in:
        a[:n_in] *= np.linspace(0.0, 1.0, n_in)
    if n_out:
        a[-n_out:] *= np.linspace(1.0, 0.0, n_out)
    return a


def loop(a: np.ndarray, crossfade: float) -> np.ndarray:
    n = int(crossfade * RATE)
    t = np.linspace(0.0, np.pi / 2, n)
    head = a[:n] * np.sin(t) + a[-n:] * np.cos(t)
    return np.concatenate([head, a[n:-n]])


def tile(a: np.ndarray, length: float) -> np.ndarray:
    n = int(length * RATE)
    return np.resize(a, n)


def rms_db(a: np.ndarray) -> float:
    return 20 * np.log10(np.sqrt(np.mean(a ** 2)) + 1e-12)


def to_rms(a: np.ndarray, target_db: float) -> np.ndarray:
    return a * 10 ** ((target_db - rms_db(a)) / 20)


def to_peak(a: np.ndarray, target_db: float = -1.0) -> np.ndarray:
    return a * 10 ** (target_db / 20) / (np.max(np.abs(a)) + 1e-12)


def loudest(a: np.ndarray, length: float) -> np.ndarray:
    n = int(length * RATE)
    energy = np.convolve(a ** 2, np.ones(n), mode="valid")[::256]
    start = int(np.argmax(energy)) * 256
    return a[start:start + n].copy()


def bell(strikes: int, gap: float, tail: float, nominal: float = 196.0) -> np.ndarray:
    partials = [
        (0.5, 0.55, 6.0), (1.0, 0.45, 4.0), (1.19, 0.5, 3.0), (1.5, 0.25, 2.2),
        (2.0, 0.7, 2.5), (2.51, 0.3, 1.6), (2.66, 0.22, 1.4), (3.01, 0.2, 1.2),
        (4.07, 0.12, 0.8), (5.2, 0.08, 0.5),
    ]
    rng = np.random.default_rng(7)
    length = gap * (strikes - 1) + tail
    out = np.zeros(int(length * RATE))
    t = np.arange(int(tail * RATE)) / RATE
    for s in range(strikes):
        one = np.zeros_like(t)
        for ratio, amp, decay in partials:
            f = nominal * ratio
            beat = 1.0 + 0.15 * np.sin(2 * np.pi * (0.7 + ratio * 0.3) * t)
            one += amp * beat * np.sin(2 * np.pi * f * t + rng.uniform(0, 6.28)) * np.exp(-t / decay)
        clang = rng.normal(0, 1, len(t)) * np.exp(-t / 0.015) * 0.6
        one += np.convolve(clang, np.ones(6) / 6, mode="same")
        i = int(s * gap * RATE)
        out[i:i + len(one)] += one * (1.0 - 0.08 * s)
    return fade(out, 0.0, 1.0)


def write(a: np.ndarray, out: pathlib.Path, name: str, quality: int = 4) -> None:
    a = np.clip(a, -1.0, 1.0).astype(np.float32)
    path = out / f"{name}.ogg"
    subprocess.run(
        ["ffmpeg", "-v", "error", "-y", "-f", "f32le", "-ar", str(RATE), "-ac", "1", "-i", "-",
         "-c:a", "libvorbis", "-q:a", str(quality), "-map_metadata", "-1", str(path)],
        input=a.tobytes(), check=True,
    )
    print(f"{name}.ogg {len(a) / RATE:5.2f} s  rms {rms_db(a):6.1f} dB  {path.stat().st_size // 1024} KiB")


def build(out: pathlib.Path) -> None:
    out.mkdir(parents=True, exist_ok=True)

    wind = load(fetch("wind_mild"), "highpass=f=60")
    day = loop(cut(wind, 0.0, 42.0), 4.0)
    write(to_rms(day, -24.0), out, "amb_day", 2)

    strong = load(fetch("wind_strong"), "highpass=f=50")
    drone = load(fetch("horror"), "lowpass=f=4000")
    night_bed = loop(cut(strong, 20.0, 64.0), 4.0)
    drone_bed = to_rms(tile(loop(drone, 2.0), len(night_bed) / RATE), rms_db(night_bed) - 4.0)
    write(to_rms(night_bed + drone_bed, -22.0), out, "amb_night", 2)

    crowd = load(fetch("crowd"), "lowpass=f=3500,highpass=f=120")
    council = loop(crowd, 3.0)
    council += to_rms(tile(day, len(council) / RATE), rms_db(council) - 10.0)
    write(to_rms(council, -24.0), out, "amb_council", 2)

    write(to_peak(fade(load(fetch("crow")), 0.0, 0.1)), out, "sfx_crow_1")
    write(to_peak(fade(load(fetch("crow_caw")), 0.0, 0.1)), out, "sfx_crow_2")
    rat = load(fetch("rat"))
    for i, (start, end) in enumerate([(0.45, 0.72), (1.12, 1.62), (2.02, 2.25)]):
        write(to_peak(fade(cut(rat, start, end), 0.005, 0.04)), out, f"sfx_rat_{i + 1}")

    for i in range(6):
        step = load(member("rpg", f"footstep0{i}.ogg"))
        write(to_peak(fade(step, 0.0, 0.03), -3.0), out, f"sfx_step_{i + 1}")

    write(to_peak(bell(3, 2.2, 7.0)), out, "sfx_bell")
    write(to_peak(bell(3, 1.4, 4.0, 330.0), -4.0), out, "sfx_bell_warn")

    rip = loudest(load(fetch("rip"), "highpass=f=80"), 2.4)
    growl = load(member("growls", "monster.11.ogg"))
    mue = to_peak(fade(rip, 0.05, 0.4))
    mue[int(0.6 * RATE):int(0.6 * RATE) + len(growl)] += to_peak(growl, -3.0)
    write(to_peak(mue), out, "sfx_mue")

    for i, n in enumerate([5, 9, 13]):
        write(to_peak(fade(load(member("growls", f"monster.{n}.ogg")), 0.0, 0.1)), out, f"sfx_growl_{i + 1}")
    roar = to_peak(load(fetch("roar"), "highpass=f=40"))
    howl = to_peak(load(member("creatures", "howl.ogg"), "asetrate=44100*0.8,aresample=44100"), -4.0)
    scream = np.zeros(max(len(roar), len(howl) + int(0.4 * RATE)))
    scream[:len(roar)] += roar
    scream[int(0.4 * RATE):int(0.4 * RATE) + len(howl)] += howl
    scream = np.concatenate([scream, np.zeros(int(1.5 * RATE))])
    tail = np.zeros_like(scream)
    for delay, gain in [(0.23, 0.45), (0.51, 0.3), (0.87, 0.2), (1.3, 0.12)]:
        d = int(delay * RATE)
        tail[d:] += scream[:-d] * gain
    write(to_peak(fade(scream + tail, 0.0, 1.0)), out, "sfx_scream")

    snarl = load(fetch("snarl_attack"))
    write(to_peak(fade(cut(snarl, 0.0, 1.25), 0.0, 0.1)), out, "sfx_attack")

    shot = load(member("medieval", "Crossbow Shoot.wav"))
    write(to_peak(fade(cut(shot, 0.25, 1.25), 0.002, 0.2)), out, "sfx_shot")

    latch = to_peak(load(member("rpg", "metalLatch.ogg")))
    click = to_peak(load(member("rpg", "metalClick.ogg")), -4.0)
    coins = to_peak(load(member("rpg", "handleCoins.ogg")), -2.0)
    chain = np.zeros(int(1.6 * RATE))
    for start, part in [(0.0, latch), (0.12, coins), (0.45, click), (0.62, coins), (0.95, click)]:
        i = int(start * RATE)
        n = min(len(part), len(chain) - i)
        chain[i:i + n] += part[:n]
    write(to_peak(fade(chain, 0.0, 0.3)), out, "sfx_chain")

    write(to_peak(fade(load(fetch("flame")), 0.0, 0.1)), out, "sfx_ignite")
    fire = load(fetch("fire"))
    write(to_rms(loop(cut(fire, 2.0, 16.0), 1.5), -18.0), out, "sfx_fire_loop", 2)

    write(to_peak(load(member("ui", "click_001.ogg")), -3.0), out, "ui_click")
    write(to_peak(load(member("ui", "confirmation_001.ogg")), -3.0), out, "ui_vote")
    write(to_peak(load(member("ui", "bong_001.ogg")), -3.0), out, "ui_notice")

    build_actions(out)

    lines = [
        "Sons du jeu, construits par tools/audio/make_sounds.py.",
        "Toutes les sources sont dans le domaine public (CC0 1.0) :",
        "https://creativecommons.org/publicdomain/zero/1.0/",
        "Les fichiers ont été coupés, mixés, mis en boucle et normalisés.",
        "sfx_bell est synthétisé par le script (pas de source).",
        "",
    ]
    for key, (url, page, author) in SOURCES.items():
        lines.append(f"{key}: {author}, {page} ({url.rsplit('/', 1)[1]})")
    (out / "LICENSE.txt").write_text("\n".join(lines) + "\n", encoding="utf-8")


def layer(length: float, parts: list) -> np.ndarray:
    mix = np.zeros(int(length * RATE))
    for start, part in parts:
        i = int(start * RATE)
        n = min(len(part), len(mix) - i)
        mix[i:i + n] += part[:n]
    return mix


def build_actions(out: pathlib.Path) -> None:
    for i, n in enumerate([1, 2]):
        door = load(member("rpg", f"doorOpen_{n}.ogg"))
        write(to_peak(fade(door, 0.0, 0.08), -3.0), out, f"sfx_door_open_{i + 1}")
    for i, n in enumerate([1, 3]):
        door = load(member("rpg", f"doorClose_{n}.ogg"))
        write(to_peak(fade(door, 0.0, 0.08), -3.0), out, f"sfx_door_close_{i + 1}")
    for i, n in enumerate([1, 2, 3]):
        write(to_peak(fade(load(member("rpg", f"cloth{n}.ogg")), 0.0, 0.05), -6.0), out, f"sfx_cloth_{i + 1}")
    for i, name in enumerate(["handleSmallLeather.ogg", "handleSmallLeather2.ogg"]):
        write(to_peak(fade(load(member("rpg", name)), 0.0, 0.05), -6.0), out, f"sfx_rustle_{i + 1}")
    for i, n in enumerate([1, 2, 3]):
        write(to_peak(fade(load(member("rpg", f"bookFlip{n}.ogg")), 0.0, 0.05), -6.0), out, f"sfx_page_{i + 1}")
    latch = to_peak(load(member("rpg", "metalLatch.ogg")))
    creak = to_peak(load(member("rpg", "creak1.ogg")), -8.0)
    write(to_peak(fade(layer(1.0, [(0.0, creak), (0.25, latch)]), 0.0, 0.2)), out, "sfx_trap_set")
    pot = to_peak(load(member("rpg", "metalPot2.ogg")), -6.0)
    glass = to_peak(load(member("ui", "glass_002.ogg")))
    glass2 = to_peak(load(member("ui", "glass_004.ogg")), -4.0)
    write(to_peak(fade(layer(1.0, [(0.0, glass), (0.12, pot), (0.3, glass2)]), 0.0, 0.2)), out, "sfx_potion")
    write(to_peak(fade(load(member("rpg", "dropLeather.ogg")), 0.0, 0.05)), out, "sfx_thud")
    chop = to_peak(load(member("rpg", "chop.ogg")))
    crack = to_peak(load(member("rpg", "creak3.ogg")), -6.0)
    write(to_peak(fade(layer(1.2, [(0.0, chop), (0.05, crack)]), 0.0, 0.3)), out, "sfx_splinter")
    write(to_peak(load(member("ui", "confirmation_002.ogg")), -4.0), out, "sfx_success")


if __name__ == "__main__":
    build(pathlib.Path(sys.argv[1]) if len(sys.argv) > 1 else ROOT / "game" / "assets" / "sounds")
