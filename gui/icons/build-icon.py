"""Rebuild the Foxo button glyph from its single outlined SVG path.
Requires fontTools and skia-pathops. The prebuilt TTF is embedded by resources.rc.
"""
from pathlib import Path
from xml.etree import ElementTree

import pathops
from fontTools.fontBuilder import FontBuilder
from fontTools.pens.cu2quPen import Cu2QuPen
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen
from fontTools.svgLib.path import parse_path

root = Path(__file__).resolve().parent
art = ElementTree.parse(root / "foxo-outline.svg").getroot()
path = art.find("{http://www.w3.org/2000/svg}path")
outline = pathops.Path()
parse_path(path.attrib["d"], outline.getPen())
outline.stroke(float(path.attrib["stroke-width"]), pathops.LineCap.ROUND_CAP, pathops.LineJoin.ROUND_JOIN, 4)
outline.convertConicsToQuads(0.01)

pen = TTGlyphPen(None)
scale = 1000 / 24
outline.draw(TransformPen(Cu2QuPen(pen, 0.5), (scale, 0, 0, -scale, 0, 900)))
glyph = pen.glyph()
fb = FontBuilder(1000, isTTF=True)
fb.setupGlyphOrder([".notdef", "space", "ears"])
fb.setupCharacterMap({0x20: "space", 0xE001: "ears"})
fb.setupGlyf({".notdef": TTGlyphPen(None).glyph(), "space": TTGlyphPen(None).glyph(), "ears": glyph})
fb.setupHorizontalMetrics({".notdef": (1000, 0), "space": (300, 0), "ears": (1000, glyph.xMin)})
fb.setupHorizontalHeader(ascent=900, descent=-100)
fb.setupNameTable({"familyName": "Azur Foxo Button", "styleName": "Regular",
                   "uniqueFontIdentifier": "AzurFoxoButton-Regular-1.0", "version": "Version 1.0",
                   "fullName": "Azur Foxo Button", "psName": "AzurFoxoButton-Regular",
                   "copyright": "Copyright 2026 Foxo Contributors and ShiYi (original upstream project).",
                   "licenseDescription": "MIT License. See LICENSE-Foxo-Icon.txt."})
fb.setupOS2(sTypoAscender=900, sTypoDescender=-100, usWinAscent=900, usWinDescent=100,
            ulCodePageRange1=1, ulCodePageRange2=0)
fb.setupPost()
fb.font["head"].created = fb.font["head"].modified = 3847392000
fb.font.recalcTimestamp = False
fb.save(root / "foxo-button.ttf")
