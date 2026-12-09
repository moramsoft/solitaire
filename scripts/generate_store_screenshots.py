#!/usr/bin/env python3
"""Generate 5 cohesive 1080x1920 Google Play Store promo screenshots.

Combines real emulator captures from store_assets/google_play/screenshots/ with
the real illustrated court card PNGs from assets/images/ using headless Chrome.
"""

from __future__ import annotations

import base64
import html
import os
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RAW_SHOTS = ROOT / "store_assets" / "google_play" / "screenshots"
COURT_DIR = ROOT / "assets" / "images"
OUT_DIR = ROOT / "store_assets" / "google_play" / "screenshots_promo"

CHROME_CANDIDATES = [
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    "google-chrome",
    "chromium",
]


def find_chrome() -> str:
    for candidate in CHROME_CANDIDATES:
        if os.path.sep in candidate and Path(candidate).is_file():
            return candidate
    raise FileNotFoundError("Google Chrome binary not found.")


def data_uri(path: Path) -> str:
    encoded = base64.b64encode(path.read_bytes()).decode("ascii")
    return f"data:image/png;base64,{encoded}"


BASE_CSS = """
* {
  box-sizing: border-box;
}
html, body {
  margin: 0;
  padding: 0;
  width: 1080px;
  height: 1920px;
  overflow: hidden;
  background:
    radial-gradient(circle at 50% 44%, rgba(44, 118, 79, 0.55) 0%, rgba(19, 57, 38, 0.2) 55%, transparent 75%),
    linear-gradient(165deg, #0D291B 0%, #15402B 48%, #0A1E14 100%);
  color: #FAF6EC;
  font-family: "Avenir Next", -apple-system, BlinkMacSystemFont, "Helvetica Neue", sans-serif;
  -webkit-font-smoothing: antialiased;
}
.slide {
  position: relative;
  width: 1080px;
  height: 1920px;
  padding: 84px 72px 64px;
  display: flex;
  flex-direction: column;
  align-items: center;
}
/* Subtle table felt frame line */
.slide::before {
  content: "";
  position: absolute;
  inset: 28px;
  border-radius: 36px;
  border: 1px solid rgba(218, 182, 102, 0.22);
  pointer-events: none;
}
.header {
  width: 100%;
  text-align: center;
  z-index: 5;
}
.kicker {
  display: inline-flex;
  align-items: center;
  gap: 14px;
  font-size: 20px;
  font-weight: 700;
  letter-spacing: 0.22em;
  text-transform: uppercase;
  color: #E3C276;
  margin-bottom: 18px;
}
.kicker-line {
  width: 34px;
  height: 2px;
  background: rgba(227, 194, 118, 0.65);
}
h1 {
  margin: 0;
  font-family: Georgia, "Times New Roman", serif;
  font-weight: 700;
  font-size: 82px;
  line-height: 1.07;
  letter-spacing: -0.01em;
  color: #FCF8EE;
  text-shadow: 0 4px 18px rgba(0, 0, 0, 0.35);
}
.subtitle {
  margin: 20px auto 0;
  max-width: 920px;
  font-size: 29px;
  font-weight: 500;
  line-height: 1.35;
  color: #D7E5DC;
}
.stage {
  position: relative;
  flex: 1;
  width: 100%;
  display: flex;
  align-items: center;
  justify-content: center;
  z-index: 3;
}
/* Modern matte phone frame cropping Android bottom 3-button nav cleanly */
.phone-bezel {
  position: relative;
  width: 604px;
  padding: 13px;
  border-radius: 54px;
  background: linear-gradient(155deg, #2B312D 0%, #141715 60%, #1F2421 100%);
  box-shadow:
    0 34px 70px rgba(0, 0, 0, 0.56),
    0 0 0 2px rgba(255, 255, 255, 0.14),
    inset 0 1px 2px rgba(255, 255, 255, 0.24);
  z-index: 4;
}
.phone-screen {
  width: 578px;
  height: 1222px; /* 578 * (2285 / 1080) = crops bottom 115px Android nav bar only */
  border-radius: 42px;
  overflow: hidden;
  background: #0F2B1E;
}
.phone-screen img {
  width: 100%;
  height: auto;
  display: block;
}
/* Real Ivory Playing Card Frame */
.play-card {
  position: relative;
  background: linear-gradient(175deg, #FFFDF7 0%, #F4ECDA 100%);
  border-radius: 26px;
  border: 2px solid #D9CEB4;
  box-shadow:
    0 28px 54px rgba(0, 0, 0, 0.48),
    0 0 0 1px rgba(255, 255, 255, 0.55) inset;
  overflow: hidden;
}
.play-card-inner-frame {
  position: absolute;
  inset: 14px;
  border-radius: 16px;
  border: 1.5px solid rgba(182, 149, 78, 0.35);
  pointer-events: none;
}
.corner-index {
  position: absolute;
  top: 16px;
  left: 20px;
  display: flex;
  flex-direction: column;
  align-items: center;
  line-height: 0.95;
  font-family: "Avenir Next", -apple-system, sans-serif;
  font-weight: 800;
  z-index: 2;
}
.corner-index .rank {
  font-size: 56px;
  letter-spacing: -0.04em;
}
.corner-index .suit {
  font-size: 42px;
  margin-top: 2px;
}
.corner-index-br {
  top: auto;
  left: auto;
  bottom: 16px;
  right: 20px;
  transform: rotate(180deg);
}
.corner-index-tr {
  top: 16px;
  left: auto;
  right: 20px;
}
.suit-red { color: #B42318; }
.suit-dark { color: #191E1B; }
.suit-blue { color: #1A5FB4; }
.suit-green { color: #1E7B34; }

.bottom-ribbon {
  display: inline-flex;
  align-items: center;
  justify-content: center;
  gap: 20px;
  padding: 20px 38px;
  border-radius: 999px;
  background: rgba(10, 29, 20, 0.84);
  border: 1.5px solid rgba(227, 194, 118, 0.48);
  color: #F6EFE0;
  font-size: 27px;
  font-weight: 600;
  letter-spacing: 0.02em;
  box-shadow: 0 14px 32px rgba(0, 0, 0, 0.35);
  z-index: 6;
}
.dot {
  width: 7px;
  height: 7px;
  border-radius: 50%;
  background: #E3C276;
}
"""


def slide_header(kicker: str, line1: str, line2: str, subtitle: str) -> str:
    return f"""
    <div class="header">
      <div class="kicker">
        <span class="kicker-line"></span>
        <span>{html.escape(kicker)}</span>
        <span class="kicker-line"></span>
      </div>
      <h1>{html.escape(line1)}<br/>{html.escape(line2)}</h1>
      <p class="subtitle">{html.escape(subtitle)}</p>
    </div>
    """


def build_slide_01() -> str:
    shot = data_uri(RAW_SHOTS / "01_gameplay.png")
    king = data_uri(COURT_DIR / "court_king.png")
    return f"""
    <style>
      .hero-stage {{
        flex-direction: column;
        justify-content: space-between;
        padding-top: 22px;
      }}
      .hero-wrap {{
        position: relative;
        width: 100%;
        display: flex;
        align-items: center;
        justify-content: center;
      }}
      .hero-phone {{
        width: 576px;
        transform: translateX(-82px);
      }}
      .hero-phone .phone-screen {{
        width: 550px;
        height: 1163px;
      }}
      .hero-card {{
        position: absolute;
        right: 16px;
        bottom: 42px;
        width: 356px;
        height: 498px;
        transform: rotate(7.5deg);
        z-index: 7;
        padding: 28px 26px;
        display: flex;
        align-items: center;
        justify-content: center;
      }}
      .hero-card .art {{
        width: 244px;
        height: 368px;
        margin-left: 18px;
        object-fit: contain;
        mix-blend-mode: multiply;
      }}
    </style>
    <div class="slide">
      {slide_header("BIGTYPE SOLITAIRE", "Big Cards.", "Zero Eye Strain.", "Oversized print and calm, uncluttered Klondike play.")}
      <div class="stage hero-stage">
        <div class="hero-wrap">
          <div class="phone-bezel hero-phone">
            <div class="phone-screen">
              <img src="{shot}" alt="Gameplay board" />
            </div>
          </div>
          <div class="play-card hero-card">
            <div class="play-card-inner-frame"></div>
            <div class="corner-index suit-red">
              <span class="rank">K</span>
              <span class="suit">♥</span>
            </div>
            <img class="art" src="{king}" alt="Heritage King" />
            <div class="corner-index corner-index-br suit-red">
              <span class="rank">K</span>
              <span class="suit">♥</span>
            </div>
          </div>
        </div>
        <div class="bottom-ribbon">
          <span>Large Print</span><span class="dot"></span>
          <span>Draw 1 &amp; 3</span><span class="dot"></span>
          <span>100% Free</span>
        </div>
      </div>
    </div>
    """


def build_slide_02() -> str:
    cards = [
        ("K", "♥", "suit-red", "Heritage", COURT_DIR / "court_king.png"),
        ("Q", "♦", "suit-red", "Botanical", COURT_DIR / "court_botanical_queen.png"),
        ("K", "♠", "suit-dark", "Art Deco", COURT_DIR / "court_artdeco_king.png"),
        ("J", "♣", "suit-dark", "Maritime", COURT_DIR / "court_maritime_jack.png"),
    ]
    tiles_html = []
    for rank, suit, color_cls, label, img_path in cards:
        tiles_html.append(
            f"""
            <div class="deck-tile">
              <div class="play-card deck-card">
                <div class="play-card-inner-frame"></div>
                <div class="corner-index {color_cls}">
                  <span class="rank">{rank}</span>
                  <span class="suit">{suit}</span>
                </div>
                <img class="deck-art" src="{data_uri(img_path)}" alt="{label} court card" />
                <div class="corner-index corner-index-br {color_cls}">
                  <span class="rank">{rank}</span>
                  <span class="suit">{suit}</span>
                </div>
              </div>
              <div class="deck-label">{html.escape(label)}</div>
            </div>
            """
        )

    return f"""
    <style>
      .gallery-stage {{
        flex-direction: column;
        justify-content: space-between;
        padding-top: 34px;
        padding-bottom: 10px;
      }}
      .deck-grid {{
        display: grid;
        grid-template-columns: repeat(2, 412px);
        column-gap: 56px;
        row-gap: 34px;
        justify-content: center;
      }}
      .deck-tile {{
        display: flex;
        flex-direction: column;
        align-items: center;
      }}
      .deck-card {{
        width: 412px;
        height: 560px;
        padding: 40px 36px;
        display: flex;
        align-items: center;
        justify-content: center;
      }}
      .deck-card .corner-index .rank {{
        font-size: 62px;
      }}
      .deck-card .corner-index .suit {{
        font-size: 46px;
      }}
      .deck-art {{
        width: 274px;
        height: 416px;
        object-fit: contain;
        mix-blend-mode: multiply;
      }}
      .deck-label {{
        margin-top: 16px;
        padding: 8px 26px;
        border-radius: 999px;
        background: rgba(255, 255, 255, 0.08);
        border: 1px solid rgba(227, 194, 118, 0.45);
        font-size: 25px;
        font-weight: 700;
        letter-spacing: 0.08em;
        text-transform: uppercase;
        color: #F4E6C3;
      }}
    </style>
    <div class="slide">
      {slide_header("4 ILLUSTRATED DECKS", "Classic Royal", "Card Artwork", "Heritage, Botanical, Art Deco & Maritime—all included free.")}
      <div class="stage gallery-stage">
        <div class="deck-grid">
          {''.join(tiles_html)}
        </div>
        <div class="bottom-ribbon">
          <span>Plus Classic Pip Deck</span><span class="dot"></span>
          <span>8 Card Backs</span><span class="dot"></span>
          <span>4 Table Themes</span>
        </div>
      </div>
    </div>
    """


def build_slide_03() -> str:
    shot = data_uri(RAW_SHOTS / "03_settings_comfort.png")
    return f"""
    <style>
      .comfort-stage {{
        flex-direction: column;
        justify-content: flex-start;
        padding-top: 26px;
        gap: 28px;
      }}
      .comfort-pills {{
        display: flex;
        align-items: center;
        justify-content: center;
        gap: 16px;
        flex-wrap: nowrap;
      }}
      .comfort-chip {{
        display: inline-flex;
        align-items: center;
        gap: 10px;
        padding: 14px 24px;
        border-radius: 999px;
        background: #FAF5E8;
        color: #1A231E;
        font-size: 24px;
        font-weight: 700;
        box-shadow: 0 10px 24px rgba(0, 0, 0, 0.30);
      }}
      .suit-row {{
        display: inline-flex;
        gap: 6px;
        font-size: 26px;
      }}
      .comfort-phone {{
        width: 584px;
      }}
      .comfort-phone .phone-screen {{
        width: 558px;
        height: 1180px;
      }}
    </style>
    <div class="slide">
      {slide_header("DESIGNED FOR COMFORT", "Made for", "Easy Reading", "Jumbo cards, 4-Color Deck, left-handed mode & calm themes.")}
      <div class="stage comfort-stage">
        <div class="comfort-pills">
          <div class="comfort-chip">
            <span class="suit-row">
              <span class="suit-dark">♠</span>
              <span class="suit-red">♥</span>
              <span class="suit-blue">♦</span>
              <span class="suit-green">♣</span>
            </span>
            <span>4-Color Suits</span>
          </div>
          <div class="comfort-chip">Jumbo Size</div>
          <div class="comfort-chip">Left-Handed</div>
        </div>
        <div class="phone-bezel comfort-phone">
          <div class="phone-screen">
            <img src="{shot}" alt="Visual comfort settings" />
          </div>
        </div>
      </div>
    </div>
    """


def build_flanked_phone_slide(
    kicker: str,
    line1: str,
    line2: str,
    subtitle: str,
    shot_path: Path,
    left_card: tuple[str, str, str, Path],
    right_card: tuple[str, str, str, Path],
    ribbon_items: list[str],
) -> str:
    shot = data_uri(shot_path)
    l_rank, l_suit, l_cls, l_path = left_card
    r_rank, r_suit, r_cls, r_path = right_card
    ribbon_html = '<span class="dot"></span>'.join(
        f"<span>{html.escape(item)}</span>" for item in ribbon_items
    )
    return f"""
    <style>
      .flank-stage {{
        flex-direction: column;
        justify-content: space-between;
        padding-top: 24px;
      }}
      .flank-wrap {{
        position: relative;
        width: 100%;
        display: flex;
        align-items: center;
        justify-content: center;
      }}
      .flank-phone {{
        width: 576px;
      }}
      .flank-phone .phone-screen {{
        width: 550px;
        height: 1163px;
      }}
      .flank-card {{
        position: absolute;
        width: 300px;
        height: 430px;
        top: 290px;
        z-index: 2;
        padding: 24px;
        display: flex;
        align-items: center;
        justify-content: center;
      }}
      .flank-card-left {{
        left: 16px;
        transform: rotate(-11deg);
      }}
      .flank-card-right {{
        right: 16px;
        transform: rotate(11deg);
      }}
      .flank-art {{
        width: 210px;
        height: 315px;
        object-fit: contain;
        mix-blend-mode: multiply;
      }}
    </style>
    <div class="slide">
      {slide_header(kicker, line1, line2, subtitle)}
      <div class="stage flank-stage">
        <div class="flank-wrap">
          <div class="play-card flank-card flank-card-left">
            <div class="play-card-inner-frame"></div>
            <div class="corner-index {l_cls}">
              <span class="rank">{l_rank}</span>
              <span class="suit">{l_suit}</span>
            </div>
            <img class="flank-art" src="{data_uri(l_path)}" alt="Card accent left" />
          </div>
          <div class="phone-bezel flank-phone">
            <div class="phone-screen">
              <img src="{shot}" alt="App screen" />
            </div>
          </div>
          <div class="play-card flank-card flank-card-right">
            <div class="play-card-inner-frame"></div>
            <div class="corner-index corner-index-tr {r_cls}">
              <span class="rank">{r_rank}</span>
              <span class="suit">{r_suit}</span>
            </div>
            <img class="flank-art" src="{data_uri(r_path)}" alt="Card accent right" />
          </div>
        </div>
        <div class="bottom-ribbon">{ribbon_html}</div>
      </div>
    </div>
    """


def render_slide(chrome_bin: str, body_html: str, out_path: Path) -> None:
    full_html = f"""<!DOCTYPE html>
<html lang="en">
<head>
  <meta charset="utf-8" />
  <style>{BASE_CSS}</style>
</head>
<body>
{body_html}
</body>
</html>
"""
    with tempfile.NamedTemporaryFile("w", suffix=".html", encoding="utf-8", delete=False) as tf:
        tf.write(full_html)
        html_path = Path(tf.name)

    try:
        subprocess.run(
            [
                chrome_bin,
                "--headless=new",
                "--disable-gpu",
                "--hide-scrollbars",
                "--force-device-scale-factor=1",
                "--window-size=1080,1920",
                f"--screenshot={out_path}",
                "--virtual-time-budget=2000",
                html_path.as_uri(),
            ],
            check=True,
            stdout=subprocess.DEVNULL,
            stderr=subprocess.DEVNULL,
        )
    finally:
        html_path.unlink(missing_ok=True)


def main() -> None:
    chrome_bin = find_chrome()
    OUT_DIR.mkdir(parents=True, exist_ok=True)

    slides = [
        ("01_hero_large_print.png", build_slide_01()),
        ("02_illustrated_decks.png", build_slide_02()),
        ("03_visual_comfort.png", build_slide_03()),
        (
            "04_daily_offline.png",
            build_flanked_phone_slide(
                "100% OFFLINE · NO ADS",
                "A Solvable Deal",
                "Every Single Day",
                "Enjoy offline Daily Challenges—no Wi-Fi, no pop-up ads.",
                RAW_SHOTS / "02_daily_challenge.png",
                ("Q", "♥", "suit-red", COURT_DIR / "court_queen.png"),
                ("K", "♠", "suit-dark", COURT_DIR / "court_botanical_king.png"),
                ["Daily Calendar", "Winnable Deals", "No Ads"],
            ),
        ),
        (
            "05_play_at_your_pace.png",
            build_flanked_phone_slide(
                "UNHURRIED SOLITAIRE",
                "No Rush.",
                "Play at Your Pace.",
                "Unlimited Undo, helpful hints, rewind & personal stats.",
                RAW_SHOTS / "04_statistics.png",
                ("Q", "♣", "suit-dark", COURT_DIR / "court_artdeco_queen.png"),
                ("Q", "♦", "suit-red", COURT_DIR / "court_maritime_queen.png"),
                ["Unlimited Undo", "Smart Rewind", "Optional Timer"],
            ),
        ),
    ]

    for filename, slide_html in slides:
        out_path = OUT_DIR / filename
        render_slide(chrome_bin, slide_html, out_path)
        print(f"Generated {out_path} ({out_path.stat().st_size // 1024} KB)")


if __name__ == "__main__":
    main()
