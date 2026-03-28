#!/usr/bin/env ruby

require 'yaml'
require 'optparse'
require_relative 'lib/mecab_controller'

# Converts lyrics YAML files into side-by-side PDF lyrics sheets with furigana,
# using XeLaTeX for rendering. Landscape orientation with original on the left
# and translation on the right.

def bracket_to_ruby_latex(text)
  text.gsub(/([\u4E00-\u9FFF\u3400-\u4DBF\u3005]+)\[([^\]]+)\]/) do
    kanji = $1
    reading = $2
    "\\ruby{#{kanji}}{#{reading}}"
  end
end

def escape_latex(text)
  text
    .gsub('&', '\\\&')
    .gsub('%', '\%')
    .gsub('$', '\$')
    .gsub('#', '\#')
    .gsub('_', '\_')
    .gsub('{', '\{')
    .gsub('}', '\}')
    .gsub('~', '\\textasciitilde{}')
    .gsub('^', '\\textasciicircum{}')
end

def markdown_italics_to_latex(text)
  text.gsub(/_([^_]+?)_/) do
    "\\textit{#{$1}}"
  end
end

def process_translated_line(text)
  result = markdown_italics_to_latex(text)
  result
    .gsub('&', '\\\&')
    .gsub('%', '\%')
    .gsub('$', '\$')
    .gsub('#', '\#')
    .gsub('~', '\\textasciitilde{}')
    .gsub('^', '\\textasciicircum{}')
end

def process_footnote(text)
  process_translated_line(text)
end

def strip_reading_overrides(text)
  # Remove inline reading overrides: 間{あいだ} → 間
  text.gsub(/([\u4E00-\u9FFF\u3400-\u4DBF]+)\{[^}]+\}/, '\1')
end

FURIGANA_OVERRIDES = {
  '猿猴捉月' => '猿[えん]猴[こう]捉[そく]月[げつ]',
}

PLACEHOLDER_PREFIX = "\u{FFF0}"

def process_original_line(text, mecab)
  placeholders = {}
  processed = text
  placeholder_idx = 0

  processed = processed.gsub(/([\u4E00-\u9FFF\u3400-\u4DBF]+)\{([^}]+)\}/) do
    kanji, reading = $1, $2
    placeholder = "#{PLACEHOLDER_PREFIX}#{placeholder_idx}"
    placeholder_idx += 1
    placeholders[placeholder] = "#{kanji}[#{reading}]"
    placeholder
  end

  FURIGANA_OVERRIDES.each do |word, reading|
    placeholder = "#{PLACEHOLDER_PREFIX}#{placeholder_idx}"
    if processed.include?(word)
      processed = processed.gsub(word, placeholder)
      placeholders[placeholder] = reading
      placeholder_idx += 1
    end
  end

  furigana_text = mecab.generate_furigana(processed)

  placeholders.each do |placeholder, reading|
    furigana_text = furigana_text.gsub(/#{Regexp.escape(placeholder)}(\[\S*?\])?/, reading)
  end

  bracket_to_ruby_latex(furigana_text)
end

# --- Layout constants ---
FURIGANA_KERN      = "0.2em"   # Gap between furigana and kanji
COUPLET_SPACING    = "0.5em"   # Vertical space between line pairs
SECTION_TITLE_SKIP = "0.0em"   # Space below section title
ORIGINAL_FONT_SIZE = 14        # Font size in pt for original (Japanese) text
ROW_STRETCH        = 0.2       # Table row height multiplier (< 1.0 = tighter)

def latex_header
  <<~LATEX
    \\documentclass[11pt,letterpaper,landscape]{article}
    \\usepackage{fontspec}
    \\usepackage{geometry}
    \\usepackage{longtable}
    \\usepackage{array}

    \\geometry{margin=2cm}

    \\setmainfont{Hiragino Mincho ProN}
    \\newfontfamily\\translationfont{Palatino}

    \\pagestyle{empty}

    \\newcommand{\\ruby}[2]{%
      \\leavevmode
      \\setbox0=\\hbox{#1\\vphantom{漢}}%
      \\setbox1=\\hbox{\\tiny #2}%
      \\ifdim\\wd1>\\wd0
        \\setbox0=\\hbox to \\wd1{\\hss#1\\vphantom{漢}\\hss}%
      \\fi
      \\vbox{%
        \\hbox to \\wd0{\\hss\\tiny #2\\hss}%
        \\nointerlineskip
        \\kern#{FURIGANA_KERN}
        \\box0
      }%
    }

    % Row spacing in longtable is controlled by \\arraystretch
    \\renewcommand{\\arraystretch}{#{ROW_STRETCH}}

  LATEX
end

def generate_latex(data, mecab, no_furigana: false)
  lines = []
  lines << latex_header
  lines << "\\begin{document}"
  lines << ""

  # Title page
  title = data['title']
  title_translation = data['title_translation']
  title_explanation = data['title_explanation']

  if title
    lines << "\\begin{center}"
    furigana_title = no_furigana ? escape_latex(strip_reading_overrides(title)) : process_original_line(title, mecab)
    lines << "\\vspace*{\\fill}"
    lines << "{\\Huge #{furigana_title}}"
    lines << ""
    if title_translation
      lines << "\\vspace{1em}"
      lines << "{\\Large\\textit{#{process_translated_line(title_translation)}}}"
    end
    if title_explanation
      lines << "\\vspace{2em}"
      lines << ""
      lines << "\\begin{minipage}{0.6\\textwidth}"
      lines << "\\small #{process_footnote(title_explanation)}"
      lines << "\\end{minipage}"
    end
    lines << "\\vspace*{\\fill}"
    lines << "\\end{center}"
    lines << ""
    lines << "\\newpage"
    lines << ""
  end

  # Lyrics sections
  sections = (data['lyrics'] || []).select { |s| s['section'] && s['lines'] }

  sections.each_with_index do |section, section_idx|
    section_name = section['section']

    lines << "% --- #{section_name} ---"
    lines << "\\begin{center}"
    lines << "\\textbf{\\Large #{escape_latex(section_name)}}"
    lines << "\\end{center}"
    lines << "\\vspace{#{SECTION_TITLE_SKIP}}"
    lines << ""

    # Side-by-side table: original on left, translation on right
    lines << "\\noindent"
    lines << "\\begin{longtable}{@{} p{0.48\\textwidth} p{0.48\\textwidth} @{}}"

    section['lines'].each_with_index do |line, line_idx|
      original = line['original'] || ''
      translated = line['translated'] || ''
      footnote = line['footnote']

      latex_original = no_furigana ? escape_latex(strip_reading_overrides(original)) : process_original_line(original, mecab)
      latex_translated = process_translated_line(translated)

      footnote_latex = ""
      if footnote
        footnote_content = process_footnote(footnote)
        footnote_latex = "\\footnote{#{footnote_content}}"
      end

      original_sized = "{\\fontsize{#{ORIGINAL_FONT_SIZE}}{#{(ORIGINAL_FONT_SIZE * 1.2).round(1)}}\\selectfont #{latex_original}}"
      lines << "#{original_sized} & {\\translationfont #{latex_translated}#{footnote_latex}} \\\\"

      if line_idx < section['lines'].length - 1
        spacing = no_furigana ? "#{(0.5 * 1.5).round(2)}em" : COUPLET_SPACING
        lines << "[#{spacing}]"
      end
    end

    lines << "\\end{longtable}"
    lines << ""

    if section_idx < sections.length - 1
      lines << "\\newpage"
      lines << ""
    end
  end

  lines << ""
  lines << "\\end{document}"
  lines.join("\n")
end

# --- Main ---

options = {
  input: nil,
  output: nil,
  no_furigana: false
}

option_parser = OptionParser.new do |opts|
  opts.banner = "Usage: generate-lyrics-pdf.rb --input-file FILE --output-file FILE [options]"
  opts.separator ""
  opts.separator "Generates a side-by-side PDF lyrics sheet from a YAML source file."
  opts.separator "Original text on the left, translation on the right, in landscape orientation."
  opts.separator ""

  opts.on("--input-file FILE", "Input YAML lyrics file (required)") do |f|
    options[:input] = f
  end

  opts.on("--output-file FILE", "Output PDF path (required)") do |f|
    options[:output] = f
  end

  opts.on("--no-furigana", "Omit furigana from original text") do
    options[:no_furigana] = true
  end

  opts.on("-h", "--help", "Show this message") do
    puts opts
    exit
  end
end
option_parser.parse!

if options[:input].nil? || options[:output].nil?
  puts "Error: --input-file and --output-file are required."
  puts ""
  puts option_parser
  exit 1
end

input_path = options[:input]
output_pdf = options[:output]

unless File.exist?(input_path)
  puts "Error: File not found: #{input_path}"
  exit 1
end

# Validate YAML
puts "Reading #{input_path}..."
begin
  data = YAML.load_file(input_path)
rescue Psych::SyntaxError => e
  puts "Error: #{input_path} is not valid YAML."
  puts e.message
  exit 1
end

output_dir = File.dirname(output_pdf)
base = File.basename(output_pdf, File.extname(output_pdf))
tex_path = File.join(output_dir, "#{base}.tex")

mecab = nil
unless options[:no_furigana]
  unless MecabController.available?
    puts "Error: MeCab support files not found."
    puts "Expected: #{MecabController::MECAB_SUPPORT_DIR}"
    exit 1
  end
  mecab = MecabController.new
end

puts "Generating LaTeX#{options[:no_furigana] ? ' (no furigana)' : ' with furigana'}..."
latex = generate_latex(data, mecab, no_furigana: options[:no_furigana])

File.write(tex_path, latex)
puts "Wrote #{tex_path}"

puts "Compiling PDF..."
Dir.chdir(output_dir) do
  tex_basename = File.basename(tex_path)
  system("xelatex -interaction=nonstopmode #{tex_basename} > /dev/null 2>&1")
  system("xelatex -interaction=nonstopmode #{tex_basename} > /dev/null 2>&1")
end

if File.exist?(output_pdf)
  puts "Generated: #{output_pdf}"

  %w[.aux .log .out].each do |ext|
    aux_file = File.join(output_dir, "#{base}#{ext}")
    File.delete(aux_file) if File.exist?(aux_file)
  end
else
  puts "Error: PDF generation failed. Check #{tex_path} for issues."
  Dir.chdir(output_dir) do
    system("xelatex -interaction=nonstopmode #{File.basename(tex_path)}")
  end
  exit 1
end
