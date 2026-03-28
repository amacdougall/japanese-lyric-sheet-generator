# Japanese Lyric Sheet Generator

Generates side-by-side PDF lyric sheets from YAML source files using XeLaTeX.
Japanese original text with furigana on the left, English translation on the
right, in landscape US Letter orientation.

## Dependencies

- **Ruby** (3.0+)
- **XeLaTeX** — PDF compilation

## Example Output

<img width="1191" height="923" alt="image" src="https://github.com/user-attachments/assets/2b1c9c3e-55fe-4afc-a2cf-8ec887346a36" />

PDF: [lyrics-side-by-side-furigana.pdf](https://github.com/user-attachments/files/26326179/lyrics-side-by-side-furigana.pdf)

### Installing XeLaTeX on macOS

Full distribution:

```sh
brew install --cask mactex
```

Or the smaller BasicTeX (includes XeLaTeX):

```sh
brew install --cask basictex
```

After installing BasicTeX, you may need to add it to your PATH:

```sh
eval "$(/usr/libexec/path_helper)"
```

### Fonts

The following fonts are used and must be installed:

- **Hiragino Mincho ProN** — Japanese text (bundled with macOS)
- **Palatino** — translated text (bundled with macOS)

## Usage

```sh
ruby generate-lyrics-pdf.rb --input-file lyrics.yaml --output-file output.pdf
```

### Options

| Flag | Description |
|------|-------------|
| `--input-file FILE` | Input YAML lyrics file (required) |
| `--output-file FILE` | Output PDF path (required) |
| `--no-furigana` | Omit furigana from Japanese text |
| `-h`, `--help` | Show usage |

## YAML Format

```yaml
title: 曲名
title_translation: Song Title
title_explanation: Optional explanatory text for the title page.

lyrics:
  - section: Verse 1
    lines:
      - original: 日本語の歌詞
        translated: Japanese lyrics
      - original: 漢字{かんじ}を含む行
        translated: A line with _italicized_ words
        footnote: Optional footnote text
  - section: Chorus
    lines:
      - original: サビの歌詞
        translated: Chorus lyrics
```

### YAML features

- **Sections**: Each section gets its own page with a title header.
- **Furigana**: Generated automatically via MeCab. Override readings inline
  with `漢字{かんじ}` syntax.
- **Italics**: Use `_text_` in `translated` or `footnote` fields for italics.
- **Footnotes**: Add a `footnote` key to any line for a page footnote.
- **Title page**: If `title` is present, a centered title page is generated
  with optional translation and explanation.

## Project Structure

```
├── generate-lyrics-pdf.rb                # Main script
├── lib/
│   ├── mecab_controller.rb               # MeCab wrapper for furigana
│   └── kanji_reading_resolver.rb         # Per-kanji reading splitter
├── data/
│   └── kanjidic2_readings.json           # Kanji reading database
└── support/
    └── mecab/                            # Vendored MeCab binaries and dictionary
```
