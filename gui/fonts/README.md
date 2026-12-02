# Source Han Sans 2.005

The optimizer uses Adobe’s regional Regular (400) and Bold (700) outlines, with private family names to prevent conflicts with older installed versions. The 600-weight face is a static instance of the corresponding regional TrueType variable font. The internal font families are `Azur UI <region>` and `Azur UI <region> Semibold`. The executable loads these fonts privately for its own windows. Windows supplies title bars, native file pickers and the Segoe MDL2 Assets icon glyphs.

The fonts, including the modified instance, are distributed under the SIL Open Font License 1.1. Commercial use and bundling with software are permitted under that license. [Font license and copyright](../../LICENSE-Source-Han-Sans.txt) · [Pinned Adobe source](https://github.com/adobe-fonts/source-han-sans/tree/a4f7cf94edfb9d7ffbdfc4841de276358bd7e0f2)

The original files are in `SubsetOTF/<region>` and `Variable/TTF/Subset` of that revision. The regional suffix is CN. To regenerate all three files, use Python with fontTools 4.69.1 and run the command below with the corresponding region.

```text
python build-faces.py <region> <upstream-input-folder> <output-folder>
```
