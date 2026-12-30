# frozen_string_literal: true

require "test_helper"

# A slice of a text or a list behind a test that says how long it is, and what
# is taken from a list or handed on behind a test of the same value. A line marked wrong can meet a
# nil, or names a method that nothing answers; each other one cannot, but for
# one that says so.
class TestedSlicesTest < Minitest::Test
  LABEL = <<~'RUBY'
    class Label
      HASH = "#"

      def cut_a(text)
        name = "#{text}"
        at = name.index(":") or return
        name[at + 1..].strip + name[0...at].strip + name[(at + 1)..-1].strip
      end

      def cut_b(text)
        name = "#{text}"
        if (at = name.rindex("::"))
          name[at + 2..].strip
        end
      end

      def cut_c(text)
        name = "#{text}"
        if (at = name.rindex("::"))
          name[at + 3..].strip # wrong
        end
      end

      def cut_d(text)
        name = "#{text}"
        at = name.index(/:+/)
        return unless at
        name[at..].strip + name[at + 1..].strip # wrong
      end

      def cut_e(text)
        name = "#{text}"
        at = name.index(":")
        return unless at
        name.slice!(0, 2)
        name[at..].strip # wrong
      end

      def cut_f(text)
        name = "#{text}"
        at = name.index(":")
        at = 90 if name.size > 3
        return unless at
        name[at..].strip # wrong
      end

      def cut_g(text, other)
        name = "#{text}"
        other = "#{other}"
        at = other.index(":")
        name[at..].strip if at # wrong
      end

      def cut_h(text)
        name = "#{text}"
        name.byteslice(0, 9).strip + name[0..name.size].strip
      end

      def cut_i(text)
        name = "#{text}"
        return name if name.length <= 10
        name[-10..].strip + name[10].strip + name[-11].strip
      end

      def cut_j(text)
        name = "#{text}"
        return name if name.length <= 10
        name[11].strip # wrong
      end

      def cut_k(text)
        name = "#{text}"
        return name if name.length < 10
        name[10].strip # wrong
      end

      def cut_l(text)
        words = "#{text}".split(",")
        words[4..].map(&:upcase) if words.include?("http") # wrong
      end

      def cut_m(text)
        words = "#{text}".split(",")
        words[1..].map(&:upcase) if words.include?("http")
      end

      def cut_n(text)
        words = "#{text}".split(",")
        words[1..].map(&:upcase) if words[0] == "http"
      end

      def cut_o(text)
        words = "#{text}".split(",")
        words[2..].map(&:upcase) if words[0] == "http" # wrong
      end

      def cut_p(text)
        name = "#{text}"
        name[4..].upcase if name[0..3] == "http"
      end

      def cut_q(text)
        name = "#{text}"
        name[1..].upcsae if name.start_with?("@") # wrong
      end

      def cut_r(text)
        name = "#{text}"
        name[1..].upcase unless name.start_with?("@") # wrong
      end

      def cut_s(text)
        name = "#{text}"
        name[1..].upcase if name.start_with?("@", "") # wrong
      end

      def cut_t(text)
        name = "#{text}"
        name[HASH.size..].upcase if name.start_with?(HASH)
      end

      def cut_u(text, part)
        name = "#{text}"
        part = "#{part}"
        return unless name.start_with?(part)
        part << "abc"
        name[part.size..].upcase # wrong
      end

      def cut_v(text)
        name = "#{text}"
        [1].each { name[1..].upcase; name.clear } if name.start_with?("@") # wrong
      end

      def cut_w(text)
        name = "#{text}"
        top = name[1..] if name.start_with?("@")
        top.upcase # wrong
      end

      def cut_x(text)
        name = "#{text}"
        return unless name.start_with?("@")
        top = name[1..]
        top.upcase
      end

      def cut_y(text)
        name = "#{text}"
        name[/a+/].upcase if name =~ /a+/
      end

      def cut_z(text)
        name = "#{text}"
        name[/a+/].upcase if name =~ /b+/ # wrong
      end

      def cut_za(text)
        name = "#{text}"
        puts name.start_with?("@") && File.basename(name[1..])
      end

      def cut_zb(text)
        name = "#{text}"
        name[/(a)|b/, 1].upcase if name =~ /(a)|b/ # wrong
      end

      def cut_zc(text)
        @name = "#{text}"
        @name[1..].upcase if @name.start_with?("@")
      end

      def cut_zd(text)
        name = "#{text}"
        case name[0]
        when "@" then name[1..].upcase
        else name
        end
      end

      def cut_ze(text)
        name = "#{text}"
        name.start_with?("a") || name.start_with?("b") ? name[1..].upcase : name
      end

      def cut_zf(text)
        lines = "#{text}".lines
        lines.shift if lines[0]
        lines[1..].map(&:chomp) # wrong
      end

      def kept_a(text)
        line = "#{text}"
        case line[0]
        when "+", "-" then line[1..].strip
        when " " then line[2..].strip # wrong
        else line[1..].strip # wrong
        end
      end

      def kept_b(text)
        line = "#{text}"
        case line[0]
        when "+" then [1].map { line[1..].strip } # wrong
        when "-"
          line.clear
          line[1..].strip # wrong
        end
      end

      def kept_c(text)
        File.basename(ENV["LABEL"]) if ENV["LABEL"]
      end

      def kept_d(text)
        File.basename(ENV["LABEL"]) if ENV["SHELF"] # wrong
      end

      def kept_e(text)
        File.join("/a", ENV["LABEL"]) if ENV.key?("LABEL")
        File.join("/a", ENV.fetch("LABEL", 1)) if ENV.key?("LABEL") # wrong
      end

      def kept_f(text)
        words = "#{text}".split(",")
        File.basename(words.max_by(&:size)) unless words.empty?
      end

      def kept_g(text)
        words = "#{text}".split(",")
        File.basename(words.max_by(&:size)) # wrong
      end

      def kept_h(text)
        words = "#{text}".split(",")
        top = words.max_by(&:size)
        File.basename(top) unless words.empty? # wrong
      end

      def kept_i(text)
        name = "#{text}"
        File.basename(name[1..]) if name.start_with?("#")
        File.basename(name[1..]) if name.end_with?("#") && name.sub!(/a/, "") # wrong
      end

      def kept_j(text)
        name = "#{text}"
        tag = name.start_with?("#") ? name[1..] : name
        File.basename(tag)
      end

      def kept_k(text)
        name = "#{text}"
        tag = name[1..] if name.start_with?("#")
        File.basename(tag) # wrong
      end

      def kept_l(text)
        name = "#{text}"
        return name if name.size < 3
        "#{name[0]}#{name[1, 1].upcase}#{name[2].upcase}#{name[-3..].upcase}"
      end

      def kept_m(text)
        name = "#{text}"
        return name if name.size < 3
        name[3].upcase # wrong
      end

      def kept_n(list)
        words = "#{list}".split(",").map { |w| w.empty? ? nil : w }
        File.basename(words[0]) if words.size > 1 # wrong
      end

      def kept_o(text)
        words = "#{text}".split(",")
        head, tail = words[0], words[1..]
        tail.map(&:upcase) # wrong
      end

      def kept_p(text)
        words = "#{text}".split(",")
        raise ArgumentError if words.length != 2
        words[1..].map(&:upcase) + words[2..].map(&:upcase)
      end

      def kept_q(text)
        name = "#{text}"
        while name.start_with?("/")
          name = name[1..]
        end
        name.upcase
      end

      def kept_r(text)
        name = "#{text}"
        name = name[1..] while name.start_with?("/")
        name.upcase
      end

      def kept_s(text)
        name = "#{text}"
        name = name[1..] until name.empty?
        name.upcase
      end

      def said_a(text)
        name = "#{text}"
        name[0].upcase + name[1..].downcase + name[-1].upcase unless name.empty?
      end

      def said_b(text)
        words = "#{text}".split(",")
        return if words.empty?
        words[1..].map(&:upcase)
      end

      def said_c(text)
        name = "#{text}"
        name[4..].upcase + name[1, 3].upcase if name.start_with?("http")
      end

      def said_d(text)
        name = "#{text}"
        prefix = "a" * name.size
        name[prefix.length..].upcase if name.start_with?(prefix)
      end

      def said_e(text)
        name = "#{text}"
        name[name.size - 3..].upcase if name.size > 3
      end

      def left_a(text)
        words = "#{text}".split(",")
        words.pop.upcase if words.any?
        if words.any?
          words.pop.upcase
          words.pop.upcase # wrong
        end
      end

      def left_b(text)
        words = "#{text}".split(",")
        words.pop.upcase while words.any?
        words.pop.upcase until words.empty?
        words.pop.upcase while words.empty? # wrong
      end

      def left_c(text)
        words = "#{text}".split(",")
        while words.size > 1
          words.pop.upcase
        end
        begin
          words.pop.upcase # wrong
        end while words.any?
      end

      def left_d(text)
        words = "#{text}".split(",")
        until words.empty?
          word = words.pop
          word.upcase
          words.pop.upcase # wrong
        end
      end

      def left_e(text)
        words = "#{text}".split(",")
        return 0 if words.empty?
        words.map(&:size).max_by { |n| n }.succ + words.sort_by(&:size).reverse.max_by(&:size).size
      end

      def left_f(text)
        words = "#{text}".split(",")
        return 0 if words.empty?
        words.select { |w| w.size > 2 }.max_by(&:size).size # wrong
      end

      def left_g(text)
        words = "#{text}".split(",")
        return 0 if words.empty?
        words.map { |w| break [] if w.size > 2; w }.max_by(&:size).size # wrong
      end

      def left_h(text)
        words = "#{text}".split(",")
        return 0 if words.empty?
        words.map { |w| w.index("a") }.max_by { |n| n.to_i }.succ # wrong
      end

      def left_i(text)
        words = "#{text}".split(",")
        return 0 if words.empty?
        words.drop(1).max_by(&:size).size # wrong
      end

      def left_j(text)
        words = "#{text}".split(",")
        while words.any?
          words.clear if words.size > 3
          words.max_by(&:size).size # wrong
        end
      end

      def left_k(text)
        words = "#{text}".split(",")
        while words.any?
          [1].each { words.max_by(&:size).size } # wrong
          words = words.drop(1)
        end
      end

      def left_l(text)
        words = "#{text}".split(",")
        while words.any?
          words.max_by(&:size).size
          words = words.drop(1)
        end
        words.max_by(&:size).size # wrong
      end

      def left_m(text)
        sizes = "#{text}".split(",").to_h { |w| [w, w.size] }
        sizes.values.max_by { |n| n }.succ if sizes.any?
        sizes.keys.max_by(&:size).upcase if sizes.any?
        sizes.max_by { |_, n| n }.first.upcase if sizes.any?
        sizes.max_by { |_, n| n }.last.succ if sizes.any?
        sizes.sort_by { |_, n| n }.max_by { |_, n| n }.last.upcase if sizes.any? # wrong
      end

      def left_n(text)
        words = "#{text}".split(",")
        words.max.upcase if words.any?
        words.group_by(&:size).max_by { |n, _| n }.last.size if words.any?
        words.tally.max_by { |_, n| n }.first.upcase if words.any?
        words.each_slice(2).to_a.max_by(&:size).size if words.any?
        words.zip(words).max_by { |a, _| a.size }.first.upcase if words.any?
        words.partition { |w| w.size > 2 }.first.size
        words.uniq.pop.upcase if words.any?
      end

      # A slice that is handed on is another list, and the list itself is not.
      def handed_a(text)
        words = "#{text}".split(",")
        return if words.empty?
        words.zip(words[1..])
        puts words[1..], File.basename(words[0])
        words[1..].size + words[0].size
      end

      def handed_b(text)
        words = "#{text}".split(",")
        return if words.empty?
        drawn_a(words)
        words[1..].size # wrong
      end

      def drawn_a(text) = "#{text}".split.map { |w| w[0].upcase + w[1..].downcase }.join
      def drawn_b(text) = "#{text}".split.map { _1[0].upcase + _1[1..].downcase }.join
      def drawn_c(text) = "#{text}".split.map { it[0].upcase + it[1..].downcase }.join
      def drawn_d(text) = "#{text}".split(",").map { |w| w[0].upcase }.join # wrong
      def drawn_e(text) = "#{text}".split(",").reject(&:empty?).sort.each_with_index { |w, i| puts w[0].upcase }
      def drawn_f(text) = "#{text}".split.map { |w| w[2..].upcase }.join # wrong
      def drawn_g(text) = "#{text}".split(" ").map { |w| w.clear; w[0].upcase }.join # wrong
      def drawn_h(text) = "#{text}".split.map { |w| w = "#{w}a".strip; w[0].upcase }.join # wrong
      def drawn_i(text) = "#{text}".split(" ", 2).map { |w| w[0].upcase }.join # wrong
      def drawn_j(text) = %w[red blue].map { |w| w[0].upcase + w[3..].upcase + w[-1].upcase }
      def drawn_k(text) = %w[red blue].map { |w| w[4..].upcase } # wrong
      def drawn_l(text) = "#{text}".split.map(&:strip).map { |w| w[0].upcase } # wrong
      def drawn_m(text) = "#{text}".split.each_with_object([]) { |w, all| all << w[0].upcase }
      def drawn_n(text) = "#{text}".split.each_with_object("a".dup) { |w, all| all[0].upcase } # wrong
      def drawn_o(text) = "#{text}".split.map { |w| w[0].upcsae } # wrong
      def drawn_p(text) = "#{text}".split.map { |w| [1].map { |w| w[0].upcase } } # wrong
      def drawn_q(text) = "#{text}".split.sum { |w| File.basename(w[1..]).size }
      def drawn_r(text)
        "#{text}".split.each do |w|
          next if w.size < 3
          puts w[2].upcase
        end
      end

      def found_a(text)
        found = "#{text}".match(/(\d+)-(\d+)/)
        return unless found
        a, b = found.captures
        a.upcase + b.upcase
      end

      def found_b(text)
        found = /(?<year>\d+)-(?<month>\d+)/.match("#{text}") or return
        year, month = found.captures
        year.upcase + month.upcase + found[:year].upcase
      end

      def found_c(text)
        found = "#{text}".match(/(\d+)-(\d+)?/)
        return unless found
        a, b = found.captures
        b.upcase # wrong
      end

      def found_d(text)
        found = "#{text}".match(/(\d+)-(\d+)/)
        a, b = found.captures # wrong
      end

      def found_e(text)
        if (found = "#{text}".match(/(\d+)-(\d+)/))
          _, a, b = found.to_a
          a.upcase + b.upcase + found.captures.map(&:to_i).sum.to_s + found.captures.last.upcase
        end
      end

      def found_f(text)
        if (found = "#{text}".match(/(\d+)-(\d+)/))
          a, b, c = found.captures
          a.upcase
          c.upcase # wrong
        end
      end

      def found_g(text)
        if (found = "#{text}".match(/(\d+)-(\d+)/))
          found.captures.frist # wrong
        end
      end

      def found_h(text)
        if (found = "#{text}".match(/(\d+)-(\d+)/))
          found.captures.each { |a| a.upcase }
          found.captures.map { |a| a.upcsae } # wrong
        end
      end

      def found_i(text)
        if (found = "#{text}".match(/(\d+)-(\d+)/))
          a, b = found.captures.map(&:to_i)
          a.succ + b.succ
          x, y = found.captures.map(&:strip)
          x.upcase + y.upcase
        end
      end

      SIZES = { "s" => 1, "m" => 2 }.freeze
      COLORS = %w[a bb].freeze
      LOOSE = %w[a bb]

      def listed_a = SIZES.max_by { |_, n| n }.first.upcase
      def listed_b = COLORS.max_by(&:size).upcase
      def listed_c = LOOSE.max_by(&:size).upcase # wrong
      def listed_d = [1, 2].map(&:to_s).max_by(&:size).upcase
      def listed_e(text)
        prices = { "a" => 1, "b" => 2 }
        prices.min_by { |_, v| v }.first.upcase
        prices.clear
        prices.min_by { |_, v| v }.first.upcase # wrong
      end

      def listed_f(text)
        words = ["#{text}", "b"]
        File.basename(words.max_by(&:size))
        words.max_by(&:size).upcsae # wrong
      end

      def listed_g(text)
        list = ["#{text}", "b"].select { |w| w.size > 2 }
        list.max_by(&:size).upcase # wrong
      end

      def listed_h(text)
        words = "#{text}".split(",")
        ["b", *words].max_by(&:size).upcase
        [*words].max_by(&:size).upcase # wrong
      end

      def listed_i(text)
        words = "#{text}".split(",")
        words = ["a"] if words.empty?
        words.max_by(&:size).upcase # said, though the line above fills it: wrong
      end
    end
  RUBY

  def test_a_slice_is_there_where_the_value_is_long_enough
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "sig/label.rbs" => "class Label\n  SIZES: Hash[String, Integer]\n  COLORS: Array[String]\n  LOOSE: Array[String]\nend\n",
        "lib/label.rb" => LABEL }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      lines = LABEL.lines
      assert_equal lines.each_index.select { lines[_1].match?(/#.*\bwrong$/) }.map { [_1 + 1, lines[_1].strip] },
                   out.scan(/label\.rb:(\d+):\d+: \[error\]/).map { [Integer(_1[0]), lines[Integer(_1[0]) - 1].strip] }.uniq, out + err
    end
  end

  # Whether the test, with how it came out, says that the slice is there.
  def there?(test, slice, truth: true, list: false)
    asked, sliced = [test, slice].map { Prism.parse("a = b = n = nil; #{_1}").value.statements.body.last }
    Sigfactory::TestedSlices.there?(asked, truth, sliced, list)
  end

  def test_what_a_test_says_of_the_size
    { "a.size > 2" => 3, "a.size >= 2" => 2, "a.size == 2" => 2, "a.length != 0" => 1, "a.count.positive?" => 1, "a.present?" => 1, "a.any?" => 1, 'a.start_with?("ab", "abc")' => 2, 'a[1] == "b"' => 2, 'a[-2..] == "bc"' => 2 }.each do |test, least|
      assert there?(test, "a[#{least}..]"), test
      assert there?(test, "a[-#{least}]"), test
      refute there?(test, "a[#{least + 1}..]"), test
      refute there?(test, "a[#{least}]"), test
      refute there?(test, "b[0]"), test
    end
    { "a.size < 2" => 2, "a.size <= 2" => 3, "a.size == 0" => 1, "a.size != 2" => 2, "a.size.zero?" => 1, "a.empty?" => 1, "a.blank?" => 1, "a.none?" => 1 }.each do |test, least|
      assert there?(test, "a[#{least - 1}]", truth: false), test
      refute there?(test, "a[#{least}]", truth: false), test
      refute there?(test, "a[0]"), test
    end
    ["a.size > n", "a.size < 9", "a.size.even?", "a.any? { _1 }", "a&.size", "a.start_with?(b)", "a.start_with?", "a", "a == b", "a.bytesize > 9"].each { refute there?(_1, "a[1..]"), _1 }
  end

  def test_how_long_the_texts_of_a_list_are
    { "line.split" => 1, 'line.split(" ")' => 1, "line.chars.uniq" => 1, "line.lines.sort_by(&:size).first(3)" => 1, 'line.split(",").reject(&:empty?)' => 1, 'line.split(",").select(&:present?).reverse' => 1, 'rows.reject(&:blank?).compact' => 1,
      "%w[red blue]" => 3, '["red", color]' => 0, 'line.split(",")' => nil, 'line.split(" ", 2)' => nil, "line.split.map(&:strip)" => nil, "line.split { _1 }" => nil, 'line.split(",").reject(&:nil?)' => nil, "rows.select(&:empty?)" => nil, "rows" => nil,
      "line&.split" => nil, "line.lines(chomp: true)" => nil }.each do |list, least|
      program = Prism.parse(list).value
      found = Sigfactory::FilledTexts.least(program.statements.body.first, program)
      least ? assert_equal(least, found, list) : assert_nil(found, list)
    end
  end

  # An element may be a long text in a short list.
  def test_a_list_is_not_as_long_as_what_it_holds
    ['a.include?("http")', 'a[0] == "http"'].each do |test|
      assert there?(test, "a[1..]", list: true), test
      refute there?(test, "a[2..]", list: true), test
    end
    refute there?("a.include?(b)", "a[b.size..]", list: true)
    assert there?("a.include?(b)", "a[b.size..]")
  end
end
