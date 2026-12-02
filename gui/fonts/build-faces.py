"""Prepare process-private GDI faces from Adobe Source Han Sans 2.005."""
import argparse
from pathlib import Path

from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont


def private_names(font, region, style):
    family = f"Azur UI {region}" + (" Semibold" if style == "Semibold" else "")
    full = family + (" Bold" if style == "Bold" else "")
    postscript = f"AzurUI{region}-{style}"
    names = font["name"]
    names.names = [n for n in names.names if n.nameID in (0, 5, 7, 8, 9, 10, 11, 12, 13, 14)]
    for key, value in {1: family, 2: "Bold" if style == "Bold" else "Regular",
                       3: postscript + "-2.005", 4: full, 6: postscript}.items():
        names.setName(value, key, 3, 1, 0x409)
    if "CFF " in font:
        cff = font["CFF "].cff
        cff.fontNames[0] = postscript
        top = cff.topDictIndex[0]
        top.FamilyName, top.FullName = family, full
        for fd in top.FDArray:
            if hasattr(fd, "FontName"):
                fd.FontName = fd.FontName.replace(f"SourceHanSans{region}", f"AzurUI{region}")
    if "STAT" in font:
        del font["STAT"]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("region", choices=["CN", "JP", "TW"])
    parser.add_argument("inputs", type=Path, help="Folder containing the original regional Regular/Bold OTFs and VF TTF")
    parser.add_argument("output", type=Path)
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    for style, weight in (("Regular", 400), ("Semibold", 600), ("Bold", 700)):
        src = "VF.ttf" if weight == 600 else style + ".otf"
        with TTFont(args.inputs / f"SourceHanSans{args.region}-{src}", recalcTimestamp=False) as font:
            if weight == 600:
                instantiateVariableFont(font, {"wght": weight}, inplace=True)
            # Distinct private names avoid installed older versions winning GDI font matching.
            private_names(font, args.region, style)
            assert font["OS/2"].usWeightClass == weight and "fvar" not in font
            font.save(args.output / f"AzurUI{args.region}-{style}{Path(src).suffix}")


if __name__ == "__main__":
    main()
