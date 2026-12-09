"""Cut the bundled UI font down to the glyphs the game can show.

Source: Sarasa Gothic release "SarasaTermK-TTF-<version>.7z" -> SarasaTermK-Regular.ttf
(https://github.com/be5invis/Sarasa-Gothic/releases, SIL OFL 1.1).

Usage (needs `pip install fonttools`):
    python tools/fonts/subset_font.py <SarasaTermK-Regular.ttf> assets/fonts/SarasaTermK-Regular.ttf

Then run `Godot --headless --path . --import`.
tests/unit/test_font_coverage.gd checks that every character in localization/*.csv survives.
"""

import sys

from fontTools import subset

# Unicode ranges kept in the subset. Add a range here if a new language or symbol is needed.
UNICODE_RANGES = [
    (0x0020, 0x007E),  # Basic Latin
    (0x00A0, 0x024F),  # Latin-1 Supplement, Latin Extended-A/B
    (0x2000, 0x206F),  # General Punctuation (em dash, ellipsis, ...)
    (0x20A0, 0x20CF),  # Currency Symbols
    (0x2100, 0x214F),  # Letterlike Symbols
    (0x2190, 0x21FF),  # Arrows
    (0x2200, 0x22FF),  # Mathematical Operators
    (0x2500, 0x25FF),  # Box Drawing, Block Elements, Geometric Shapes
    (0x3000, 0x303F),  # CJK Symbols and Punctuation
    (0x3130, 0x318F),  # Hangul Compatibility Jamo
    (0xAC00, 0xD7A3),  # Hangul Syllables (all 11,172)
    (0xFF00, 0xFFEF),  # Halfwidth and Fullwidth Forms
]


def main() -> None:
    if len(sys.argv) != 3:
        sys.exit(__doc__)
    src, dst = sys.argv[1], sys.argv[2]
    unicodes = [c for lo, hi in UNICODE_RANGES for c in range(lo, hi + 1)]
    options = subset.Options()
    options.layout_features = ["*"]
    options.name_IDs = ["*"]  # keep copyright / license name records
    options.notdef_outline = True
    font = subset.load_font(src, options)
    subsetter = subset.Subsetter(options)
    subsetter.populate(unicodes=unicodes)
    subsetter.subset(font)
    subset.save_font(font, dst, options)


if __name__ == "__main__":
    main()
