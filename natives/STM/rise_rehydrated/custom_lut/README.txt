CUSTOM LUTS FOR RISE REHYDRATED

Create a compatible .tex.28 LUT, for example by exporting Monster Hunter Rise
(.tex.28) in ReShade LUT Baker:
https://github.com/ISpectre23/ReShade-LUT-Baker

Step-by-step guide with screenshots:
https://www.nexusmods.com/monsterhunterrise/articles/265

Copy the file to this folder. Subfolders are supported.
Make sure Enable Loose File Loader is on in REFramework > LooseFileLoader.
Enable LUT replacement, then choose Custom - <filename> globally or for an
individual game LUT. All selections are included in saved custom presets.

Custom LUT library > Refresh custom LUTs discovers added or removed files.
Restart Rise after replacing a file that has already been loaded: refresh
does not clear the engine's texture cache. A new filename can be discovered
during the current session.

PNG, CUBE and incompatible TEX formats are not loaded directly. The mod
validates requested files before native loading and uses Neutral with a
warning if a file is unavailable or incompatible. Unused files are not read.

Turn off the original ReShade color techniques when using their baked LUT
in the game, so the grading is applied once.
