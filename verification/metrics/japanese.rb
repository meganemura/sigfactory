# frozen_string_literal: true

# The Japanese copy of the project's page: the finished English page in, the
# same page in Japanese out, with the sentences that have no Japanese yet.
#
# It works on the finished page and not in the code that writes it, so each
# number is made once and the two languages can never show different ones.
# The words are in page.ja.txt. A sentence that is not there stays in English
# on the Japanese page, so a new sentence never stops the page from going
# out, and japanese_test.rb fails until it has its Japanese.
module Japanese
  WORDS = File.join(__dir__, "page.ja.txt")

  # Tags that stand inside a sentence. Every other tag ends one.
  INLINE = %w[a b br code em strong].freeze
  # What a reader sees or hears of an attribute.
  SAID = /( (?:title|aria-label|data-label)=")([^"]*)(")/
  TOKEN = /<!--.*?-->|<[^>]+>|[^<]+/m
  # Data of a run in its own words, such as a cause as `sigfactory untyped`
  # prints it (Dashboard::AS_IS).
  AS_IS = 'translate="no"'

  # The page's words: `same` stays as it is, `exact` and `patterns` give the
  # Japanese of a sentence, and `script` that of a string in the demo's code.
  Words = Data.define(:same, :exact, :patterns, :script)

  # The head of page.ja.txt has the form.
  def self.words(text = File.read(WORDS, encoding: "UTF-8"))
    same, exact, patterns, script = [], {}, {}, {}
    text.gsub(/^#.*\n/, "").split(/\n{2,}/).map { _1.strip.lines(chomp: true) }.reject(&:empty?).each do |lines|
      next same.concat(lines.map { _1.delete_prefix("= ") }) if lines.all? { _1.start_with?("= ") }
      raise ArgumentError, "not a pair of lines: #{lines.inspect}" unless lines.size == 2

      english, japanese = lines
      if english.start_with?("js ") then script[english.delete_prefix("js ").strip] = japanese
      elsif english.include?("{1") then patterns[pattern(english)] = japanese
      else exact[english] = japanese
      end
    end
    Words.new(same:, exact:, patterns:, script:)
  end

  # A part written {1!} is data and goes over as it is.
  def self.pattern(english)
    form = english.split(/(\{\d!?\})/).map { |part| part[/\A\{(\d)(!?)\}\z/] ? "(?<#{$2 == '!' ? 'as' : 'in'}#{$1}>.+?)" : Regexp.escape(part) }
    /\A#{form.join}\z/
  end

  # The page in Japanese, and what is still in English on it.
  def self.page(html, words = self.words)
    missing = []
    run = []
    raw = nil
    before = ""
    out = +""
    html.scan(TOKEN) do |token|
      name = token[%r{\A</?([a-z][a-z0-9]*)}, 1]
      if raw
        out << written(token, raw, words)
        raw = nil if token == "</#{raw}>"
      elsif INLINE.include?(name) || (name.nil? && !token.start_with?("<"))
        run << token
      else
        out << told(run.join, before, words, missing)
        run.clear
        out << (token.include?(AS_IS) ? token : token.gsub(SAID) { "#{$1}#{told($2, '<title>', words, missing)}#{$3}" })
        raw = name if %w[pre script style].include?(name) && !token.start_with?("</")
        before = token
      end
    end
    out << told(run.join, before, words, missing)
    [placed(out), missing.uniq]
  end

  # What stands behind the tag `before`. Each line of a title is a sentence
  # of its own.
  def self.told(text, before, words, missing)
    return text if before.include?(AS_IS)
    return sentence(text, words, missing) unless before == "<title>"

    text.split("\n", -1).map { |line| sentence(line, words, missing) }.join("\n")
  end

  # The addresses, from the folder below, and the language of the page.
  def self.placed(html)
    html.sub('<html lang="en">', '<html lang="ja">')
        .gsub(%r{href="\./learn/(?:ja/)?}, 'href="../learn/ja/')
        .gsub('="./sigfactory.svg"', '="../sigfactory.svg"')
        .gsub('="./manager.png"', '="../manager.png"')
        .sub(Dashboard.switch("en"), Dashboard.switch("ja"))
  end

  # Links go by their number, <a1> and <a2>, so the words hold no address
  # and may put them in another order.
  def self.sentence(text, words, missing)
    core = text.strip
    return text if core.empty?

    links = {}
    plain = core.gsub(/\s+/, " ").gsub("&#39;", "'").gsub(/<a [^>]*>/) { |tag| "<a#{links.size + 1}>".tap { links[_1] = tag } }
    found = lookup(plain, words)
    missing << plain unless found
    found ? text.sub(core) { found.gsub(/<a\d+>/) { links.fetch(_1) } } : text
  end

  # A sentence as a whole, by its words or by its form, and where neither is
  # known, each part between its tags. nil where a part has no Japanese, so
  # a sentence is never half in each language.
  def self.lookup(core, words)
    return words.exact[core] if words.exact.key?(core)
    return core if same?(core, words)

    words.patterns.each do |form, japanese|
      parts = form.match(core)&.named_captures or next
      parts = parts.to_h { |name, part| [name[-1], name.start_with?("as") ? part : lookup(part, words)] }
      return japanese.gsub(/\{(\d)\}/) { parts.fetch($1) } if parts.values.all?
    end
    core.include?("<") ? between_tags(core, words) : nil
  end

  def self.between_tags(core, words)
    code = false
    core.scan(TOKEN).map do |token|
      code = token == "<code>" if token.match?(%r{\A</?code>})
      next token if token.start_with?("<") || code || token.strip.empty?

      found = lookup(token.strip, words) or return nil
      token.sub(token.strip) { found }
    end.join
  end

  # Nothing to translate: code, names, numbers, dates, and commits.
  def self.same?(text, words)
    return true if words.same.include?(text)

    left = text.gsub(%r{<code>.*?</code>|<[^>]+>|&#?\w+;}, " ")
    left.scan(/[A-Za-z0-9_.-]*[A-Za-z][A-Za-z0-9_.-]*/).all? { |word| words.same.include?(word) || word.match?(/\A(?:\h{7,40}|[\d-]+T\d+|\d+Z)\z/) }
  end

  # Code stays, but for the strings that the demo and the style sheet show.
  def self.written(token, kind, words)
    case kind
    when "script" then token.gsub(/(['`])(\s*)((?:(?!\1).)*?)(\s*)\1/) { words.script.key?($3) ? "#{$1}#{$2}#{words.script[$3]}#{$4}#{$1}" : $& }
    when "style" then token.gsub(/(content:\s*")([^"]*[A-Za-z][^"]*)(")/) { "#{$1}#{words.exact.fetch($2, $2)}#{$3}" }
    else token
    end
  end
end
