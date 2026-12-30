# frozen_string_literal: true

require "test_helper"

# The refusals of a nil on what a match gave.
class MatchValuesTest < Minitest::Test
  # The place of the read is written as «$1».
  def given?(text, defines: [])
    at = text.index("«") or raise "no place"
    program = Prism.parse(text.delete("«»")).value
    Sigfactory::MatchValues.new(->(name) { defines.include?(name) }).edits(program).any? do |place|
      line, from = place
      piece = Sigfactory::FilteredLists.replacement(place)
      piece == "(" && line == text[0...at].count("\n") + 1 && from == at - (text[0...at].rindex("\n") || -1) - 1
    end
  end

  def test_behind_a_match_its_variables_hold_strings
    ["return unless line =~ /(a+)b/\nput(«$1»)\n",
     "return unless line =~ /a/\nfront, back = $`, «$'»\nline = front\n",
     "WORD = /\\B(@\#{NAME})\\b/o\nwhile line\n  return unless line.text =~ WORD\n  a, word = $`, «$1»\n  line.text = a\nend\n",
     "if line && /(a)/ =~ line\n  «$1».upcase\nend\n",
     "line =~ /(a)/ && «$1».upcase\n",
     "raise \"no\" unless line =~ /a/\n«$&».upcase\n",
     "return if line !~ /(a)/\n«$1»\n", "return if !(line =~ /(a)/)\n«$1»\n", "return if line.empty? || line !~ /(a)/\n«$1»\n", "line =~ /(a)/ or raise \"no\"\n«$1»\n",
     "if line =~ /(a)/ && $1 != \"x\"\n  «$1»\nend\n", "line !~ /(a)/ || «$1»\n", "line =~ /(a)/ ? «$1» : 1\n", "return unless line =~ /(a)/\nputs \"x\" if $2\n«$1»\n",
     "rows = []\nreturn unless line =~ /(a)/\nrows << $1\nrows[:a] = { a: «$1» }\n", "return unless line =~ /(a)/\nreturn «$1» if $1 == \"b\"\n", "unless line !~ /(a)/\n  «$1»\nend\n"].each { assert given?(_1), _1 }
  end

  def test_a_block_that_runs_for_each_match_reads_its_strings
    ["line.gsub(/(a)/) { «$1».upcase }\n", "line.gsub!(/a/) { |found| found + «$&».upcase }\n", "line.sub(/(a)(b)/) { \"\#{$1.upcase}-\#{«$2».upcase}\" }\n",
     "line.scan(/(a)/) do\n  name = «$1»\n  list << name.upcase\nend\n", "line.gsub(/(a)/) { «Regexp.last_match(1)».upcase }\n",
     "case line\nwhen /(a)/, /b(c)/\n  «$1».upcase\nend\n", "if line.match(/(a)/)\n  «$1».upcase\nend\n", "/(a)/ === line && «$1».upcase\n"].each { assert given?(_1), _1 }
    ["line.gsub(/(a)?b/) { «$1».upcase }\n", "line.gsub(/(a)/) { go; «$1».upcase }\n", "line.gsub(\"(a)\") { «$1».upcase }\n", "line.each(/(a)/) { «$1».upcase }\n",
     "line.gsub(/(a)/) { go { «$1».upcase } }\n", "line.gsub(/(a)/, «$1».upcase)\n", "case line\nwhen /(a)/, /b/\n  «$1».upcase\nend\n", "case line\nwhen /(a)/ then 1\nelse «$1».upcase\nend\n",
     "if line.match?(/(a)/)\n  «$1».upcase\nend\n", "line === /(a)/ && «$1».upcase\n", "line.gsub(/(a)/) { «Regexp.last_match(2)».upcase }\n",
     "line.gsub(/(a)/) { «Regexp.last_match(name)».upcase }\n", "gsub(/(a)/) { «$1».upcase }\n"].each { refute given?(_1), _1 }
  end

  def test_the_match_itself_is_there_behind_a_match
    ["return unless line =~ /(a)/\n«$~».pre_match\n", "line.gsub(/a/) { «$~».begin(0) }\n", "if line =~ /(a)/\n  $~[1].upcase + «$~».pre_match\nend\n",
     "case line\nwhen /(?<k>b)/ then «Regexp.last_match»[:k]\nend\n"].each { assert given?(_1), _1 }
    ["line =~ /(a)/\n«$~».pre_match\n", "if line.match?(/(a)/)\n  «$~».pre_match\nend\n", "return unless line =~ /(a)/\ngo\n«$~».pre_match\n", "line =~ /(a)/ || «$~».pre_match\n",
     "return unless line =~ /(a)/\nline[/b/]\n«$~».pre_match\n", "return unless line =~ /(a)/\n«mine.last_match».pre_match\n"].each { refute given?(_1), _1 }
  end

  # What may stand between the match and the read leaves the variables as
  # they are.
  def test_what_may_run_behind_a_match_matches_nothing
    capture_io do
      [-> { +"b" }, -> { ["b"] }, -> { { "b" => 1 } }, -> { String }].product(Sigfactory::MatchValues::STILL) do |made, name|
        "xay" =~ /(a)/
        begin
          method = made.call.method(name)
          method.unbind.bind_call(made.call, *("1" if [1, -2].include?(method.arity)))
        rescue NameError, ArgumentError, TypeError, RuntimeError, IndexError
          nil
        end
        assert_equal "a", $1, name.to_s
      end
    end
  end

  # Each of these can read a nil, or the text does not say.
  def test_the_groups_of_a_match_in_a_local
    ["found = line.match(/(a)/)\nputs «found[1]»\n", "found = /(a)/.match(line)\n«found[1]».size if found\n", "if (found = line.match(/(a)/))\n  «found[0]»\nend\n",
     "def a(line)\n  found = line.match(/\\A(?<name>\\w+)(b)(?<rest>c)/)\n  «found[:rest]»\nend\n", "found = line.match(/(?<name>a)/)\n«found[\"name\"]»\n", "found = line.match(/(?<name>a)/)\n«found[1]»\n",
     "WORD = /(a)/\nfound = line.match(WORD)\nlist.each { «found[1]» }\n", "found = line.match(/(a)/)\nfound = line.match(/(b)(c)/) if found.nil?\n«found[1]»\n"].each { assert given?(_1), _1 }
    ["found = line.match(/(a)?/)\n«found[1]»\n", "found = line.match(/(a)/)\n«found[2]»\n", "found = line.match(/(?<name>a)?/)\n«found[:name]»\n", "found = line.match(/(?<name>a)(b)/)\n«found[2]»\n",
     "found = line.match(/(?<name>a)/)\n«found[:nmae]»\n", "found = line.match(/(?<name>a)|(?<name>b)/)\n«found[:name]»\n", "found = line.match(pattern)\n«found[1]»\n", "found = line.match(/ (a) /x)\n«found[1]»\n",
     "found = line.match(/(a)/)\nfound = line.split\n«found[1]»\n", "found = line.match(/(a)/)\nfound, b = 1\n«found[1]»\n", "found = line.match(/(a)/)\ndef a(found) = «found[1]»\n",
     "found = line.match(/(a)/)\nlist.each { |found| «found[1]» }\n", "found = line.match(/(a)/) { 1 }\n«found[1]»\n", "found = line.match(/(a)/)\n«found[-1]»\n", "found = line.match(/(a)/)\n«found[1, 2]»\n"].each { refute given?(_1), _1 }
    refute given?("found = line.match(/(a)/)\n«found[1]»\n", defines: ["match"])
  end

  def test_a_way_to_a_nil_is_a_finding
    ["«$1».upcase\n", "line =~ /(a)/\n«$1».upcase\n", "return if line =~ /(a)/\n«$1».upcase\n", "log unless line =~ /(a)/\n«$1».upcase\n",
     "return unless line =~ /(a)?/\n«$1».upcase\n", "return unless line =~ /(a)/\n«$2».upcase\n", "return unless line =~ PATTERN\n«$1».upcase\n",
     "return unless line =~ /(a)/\ngo\n«$1».upcase\n", "return unless line =~ /(a)/\nput(line.sub(\"a\", \"\"), «$1».upcase)\n", "return unless line =~ /(a)/\n3.times { «$1».upcase }\n",
     "return unless line =~ /(a)/ || go\n«$1».upcase\n", "return unless line =~ /(a)/ && other =~ /b/\n«$1».upcase\n",
     "if line =~ /(a)/\n  1\nelse\n  «$1».upcase\nend\n", "return unless line =~ /(a)/\ndef a = «$1».upcase\n",
     "WORD = /(a)/\nWORD = /(a)?/\nreturn unless line =~ WORD\n«$1».upcase\n", "return unless line =~ /\#{b}(a)/\n«$1».upcase\n",
     "return if line !~ /(a)/ && name\n«$1»\n", "return unless line !~ /(a)/\n«$1»\n", "return if line.empty? || line !~ /(a)/ || other =~ /b/\n«$1»\n", "line =~ /(a)/ or puts(1)\n«$1»\n",
     "return unless line =~ /(a)/\nreturn if name =~ /b/\n«$1»\n", "return unless line =~ /(a)/\nline[/b/] = \"c\"\n«$1»\n", "return unless line =~ /(a)/\nif other =~ /b/\n  «$1»\nend\n",
     "return if (line =~ /(a)/)&.!\n«$1»\n",
     "begin\n  return unless line =~ /(a)/\nensure\n  «$1»\nend\n", "return unless line =~ /(a)/\n\"\#«$1»\"\n"].each { refute given?(_1), _1 }
    refute given?("return unless line =~ /(a)/\n«$1».upcase\n", defines: ["=~"])
    refute given?("line.gsub(/(a)/) { «$1».upcase }\n", defines: ["gsub"])
  end

  # A method written in Ruby has variables of a match of its own, but a block
  # of the method around the read shares them.
  def test_a_method_of_the_project_leaves_the_match_as_it_is
    own = "return unless line =~ /(a)/\nlog(\"x\")\n«$1»\n"
    assert given?(own, defines: ["log"])
    refute given?(own)
    refute given?("run = ->(x) { x =~ /b/ }\n#{own}", defines: ["log"])
    refute given?("run = ->(x) { x =~ /b/ }\nreturn unless line =~ /(a)/\nrun[\"x\"]\n«$1»\n")
    refute given?(own.sub("log(\"x\")", "mine.log(\"x\")"), defines: ["log"])
    refute given?(own.sub("log(\"x\")", "sub(\"x\", \"y\")"), defines: ["sub"])
  end

  def test_check_takes_a_group_as_an_argument_behind_its_match
    bodies = ["return unless line =~ /(\\w+)/\n  File.exist?($1)", "return if line !~ /(\\w+)=(\\w+)/\n  key, value = $1, $2\n  \"\#{key}:\" + value",
              "return unless line =~ /(\\w+)/\n  word, rest = $1, $'\n  puts word[2..].upcase\n  rest.size", "return unless line =~ /(\\w+)?/\n  \"x\" + $1", "return unless line =~ /(\\w+)/\n  \"x\" + $1.upcaes", "line =~ /(\\w+)/\n  \"x\" + $1"]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = bodies.each_with_index.map { |body, at| "def m#{at}(line)\n  #{body}\nend\n" }
      starts = defs.each_with_object([2]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      out = Shop.sigfactory(root, "check", "--no-baseline")[1]
      # The slice may be nil, and the line behind it is right.
      assert_equal ["lib/labels.rb:14"], out.lines.grep(/labels\.rb:1[0-6]:/).map { _1[/\A[^:]+:\d+/] }.uniq, out
      assert_equal [2, 3, 4, 5], out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq, out
    end
  end

  # `matched[1..]` is there where no pattern gives fewer than one character.
  def test_check_takes_a_slice_of_a_group_that_is_long_enough
    good = ["return unless line =~ /(@\w+)/\n  tag = $1\n  tag[1..].upcase", "line.gsub(/(@\w+)/) { $1[1..].downcase + $1[1, 2].upcase }", "return unless line =~ /=(@{2,}|ab)=/\n  front, tag, back = $`, $1, $'\n  front + tag[2..].upcase + back"]
    bad = ["return unless line =~ /(@\w+)/\n  tag = $1\n  tag[1..].upcaes", "return unless line =~ /(@*)/\n  tag = $1\n  tag[1..].upcase", "line.gsub(/(@\w+)/) { $1[3..].downcase }",
           "return unless line =~ /(@\w+)/\n  tag = $1\n  tag = \"\" if tag == \"@a\"\n  tag[1..].upcase", "return unless line =~ /(@\w+)/\n  tag = $1\n  tag.clear\n  tag[1..].upcase",
           "return unless line =~ /(@\w+)/ || line =~ /(a?)/\n  tag = $1\n  tag[1..].upcase", "return unless line =~ /(@\w+)/\n  $'[1..].upcase"]
    assert_equal (good.size...(good.size + bad.size)).to_a, refused(good + bad)
  end

  # What Ruby gives for each text is the measure: a group read as always
  # there is nil for no text that matches.
  def test_a_group_is_always_there_only_where_every_match_gives_it
    texts = ["", "a", "b", "ab", "ba", "aab", "abb", "(", "|", "a]b"]
    patterns = ["(a)", "(a)?", "(a)*b", "(a){0,1}b", "(a)+b", "(a|b)", "(a)|b", "((a)|b)", "(?:(a)|b)", "(?:(a)b)?", "((a)b)?", "(a)(b)?", "(?!(a))b", "(?=(a))a", "\\((a)?", "[(|](b)?", "[(]?(a)",
                "(a(b)?)", "((?:a|b)+)", "(a|)b", "(a)\\|?", "(?:a|b)(b)", "(?:a(b)|a)", "((a)*)", "[\\]](b)"]
    patterns.each do |source|
      (1..2).each do |number|
        nils = texts.any? { |text| (found = Regexp.new(source).match(text)) && found[number].nil? }
        seen = Sigfactory::MatchValues.always?(source, number)
        exists = number <= source.gsub(/\\.|\[\\?.[^\]]*\]/, "").scan(/\((?!\?)/).size
        assert_equal exists && !nils, seen, "#{source} #{number}"
      end
    end
  end

  private

  # The places of the bodies that a check refuses, each with a String in line.
  def refused(bodies)
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = bodies.each_with_index.map { |body, at| "def m#{at}(given)\n  line = \"\#{given}\"\n  #{body}\nend\n" }
      starts = defs.each_with_object([2]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }", "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "class Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, = Shop.sigfactory(root, "check", "--no-baseline")
      out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq
    end
  end
end
