#!/usr/bin/env python3
"""Renders the 1024x1024 opaque app icon (clock + candlesticks, same motif as
the Chrome extension icon) into App/Assets.xcassets/AppIcon.appiconset/."""
from pathlib import Path
import io

import cairosvg
from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "App" / "Assets.xcassets" / "AppIcon.appiconset" / "AppIcon-1024.png"

W = 1024
CX = CY = 512

SVG = f"""<svg xmlns="http://www.w3.org/2000/svg" width="{W}" height="{W}" viewBox="0 0 {W} {W}">
  <defs>
    <linearGradient id="bg" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#4338ca"/>
      <stop offset="0.5" stop-color="#6d4be0"/>
      <stop offset="1" stop-color="#9333ea"/>
    </linearGradient>
    <radialGradient id="glow1" cx="0.18" cy="0.12" r="0.62">
      <stop offset="0" stop-color="#c7d2fe" stop-opacity="0.55"/>
      <stop offset="1" stop-color="#c7d2fe" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glow2" cx="0.86" cy="0.92" r="0.58">
      <stop offset="0" stop-color="#22d3ee" stop-opacity="0.30"/>
      <stop offset="1" stop-color="#22d3ee" stop-opacity="0"/>
    </radialGradient>
    <radialGradient id="glow3" cx="0.78" cy="0.16" r="0.40">
      <stop offset="0" stop-color="#f0abfc" stop-opacity="0.28"/>
      <stop offset="1" stop-color="#f0abfc" stop-opacity="0"/>
    </radialGradient>
  </defs>

  <rect width="{W}" height="{W}" fill="url(#bg)"/>
  <rect width="{W}" height="{W}" fill="url(#glow1)"/>
  <rect width="{W}" height="{W}" fill="url(#glow3)"/>
  <rect width="{W}" height="{W}" fill="url(#glow2)"/>

  <!-- soft inner edge highlight (glass rim) -->
  <circle cx="{CX}" cy="{CY}" r="452" fill="none" stroke="#ffffff" stroke-opacity="0.10" stroke-width="10"/>

  <!-- clock face -->
  <circle cx="{CX}" cy="{CY}" r="368" fill="#ffffff" fill-opacity="0.06" stroke="#ffffff" stroke-width="26"/>

  <!-- cardinal markers -->
  <g stroke="#ffffff" stroke-width="32" stroke-linecap="round">
    <line x1="512" y1="160" x2="512" y2="224"/>
    <line x1="864" y1="512" x2="800" y2="512"/>
    <line x1="512" y1="864" x2="512" y2="800"/>
    <line x1="160" y1="512" x2="224" y2="512"/>
  </g>

  <!-- candlesticks (ascending) -->
  <g fill="#ffffff" stroke="#ffffff">
    <line x1="400" y1="616" x2="400" y2="744" stroke-width="16" stroke-linecap="round"/>
    <rect x="376" y="648" width="48" height="72" rx="8"/>
    <line x1="512" y1="560" x2="512" y2="744" stroke-width="16" stroke-linecap="round"/>
    <rect x="488" y="592" width="48" height="112" rx="8"/>
    <line x1="624" y1="584" x2="624" y2="728" stroke-width="16" stroke-linecap="round"/>
    <rect x="600" y="616" width="48" height="80" rx="8"/>
  </g>

  <!-- hands -->
  <line x1="512" y1="512" x2="368" y2="304" stroke="#ffffff" stroke-width="40" stroke-linecap="round"/>
  <line x1="512" y1="512" x2="720" y2="368" stroke="#ffffff" stroke-width="32" stroke-linecap="round"/>
  <circle cx="512" cy="512" r="40" fill="#ffffff"/>
</svg>
"""

OUT.parent.mkdir(parents=True, exist_ok=True)
png = cairosvg.svg2png(bytestring=SVG.encode("utf-8"), output_width=W * 2, output_height=W * 2)
img = Image.open(io.BytesIO(png)).convert("RGBA").resize((W, W), Image.LANCZOS)
flat = Image.new("RGB", (W, W), (67, 56, 202))
flat.paste(img, mask=img.split()[3])
flat.save(OUT, "PNG", optimize=True)
print(f"Wrote {OUT} ({W}x{W}, RGB)")
