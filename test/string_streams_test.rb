# frozen_string_literal: true

require "test_helper"

# The calls on $stdout and its like while a StringIO stands there.
class StringStreamsTest < Minitest::Test
  # The place of the read is written as «$stdout».
  def given?(text)
    at = text.index("«") or raise "no place"
    line, column = text[0...at].count("\n") + 1, at - (text[0...at].rindex("\n") || -1) - 1
    Sigfactory::StringStreams.edits(Prism.parse(text.delete("«»")).value).any? do |place|
      row, from = place
      piece = Sigfactory::FilteredLists.replacement(place)
      [row, from, piece] == [line, column, "::StringIO.new"]
    end
  end

  def test_a_line_above_put_a_string_there
    ["$stdout = StringIO.new\nyield\n«$stdout».string\n", "old, $stdout = $stdout, StringIO.new\nyield\n«$stdout».string\n", "$stderr = io = StringIO.new\n«$stderr».string\n", "io = StringIO.new(\"a\")\n$stdin = io\n«$stdin».string\n",
     "def a\n  old = $stdout\n  $stdout = ::StringIO.new\n  yield\n  «$stdout».string\nensure\n  $stdout = old\nend\n", "$stdout = StringIO.new\nlist.each do |one|\n  «$stdout».truncate(0) if one\nend\n", "$stdout = $stderr = StringIO.new\n«$stderr».string\n",
     "def setup\n  @old = $stdout\n  $stdout = StringIO.new\nend\n\ndef teardown\n  $stdout = @old\nend\n\ndef test_a = assert_equal(\"a\", «$stdout».string)\n", "before { $stdout = StringIO.new }\nafter { $stdout = STDOUT }\nit(\"a\") { «$stdout».string }\n"].each { assert given?(_1), _1 }
  end

  def test_where_ruby_s_own_may_stand_the_call_stays
    ["«$stdout».string\n", "$stdout = StringIO.new if quiet\n«$stdout».string\n", "$stdout = StringIO.new\n$stdout = STDOUT\n«$stdout».string\n", "$stdout = StringIO.new\nif go\n  $stdout = STDOUT\nend\n«$stdout».string\n", "$stderr = StringIO.new\n«$stdout».string\n",
     "$stdout = File.open(\"a\", \"w\")\n«$stdout».string\n", "io = StringIO.new\nio = STDOUT if go\n$stdout = io\n«$stdout».string\n", "$stdout = io\n«$stdout».string\n", "$stdout = StringIO.new\ndef a = «$stdout».string\n", "$stdout = StringIO.new\nputs(«$stdout»)\n",
     "def quiet\n  $stdout = StringIO.new\nend\ndef a = «$stdout».string\n", "def setup\n  «$stdout».string\n  $stdout = StringIO.new\nend\n", "$stdout, old = StringIO.new, $stdout, 1\n«$stdout».string\n",
     "begin\n  $stdout = StringIO.new\nensure\n  $stdout = STDOUT\nend\n«$stdout».string\n", "io = io\n$stdout = io\n«$stdout».string\n"].each { refute given?(_1), _1 }
  end

  def test_check_knows_the_string_and_the_status_a_line_left
    good = ["old, $stdout = $stdout, StringIO.new\n  yield\n  $stdout.string.upcase\nensure\n  $stdout = old", "`ls`\n  status = $?\n  status.success? ? 1 : 2", "$stderr = StringIO.new\n  $stderr.rewind\n  $stderr.string"]
    bad = ["$stdout = StringIO.new\n  $stdout.strnig", "$stdout.string", "`ls`\n  status = $?\n  status.sucess?", "$?.success?"]
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      defs = [*good, *bad].each_with_index.map { |body, at| "def m#{at}\n  #{body}\nend\n" }
      starts = defs.each_with_object([3]) { |text, lines| lines << (lines.last + text.lines.size) }
      { "labels.gemspec" => "Gem::Specification.new { |s| s.name = %(labels) }",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n",
        "lib/labels.rb" => "require \"stringio\"\nclass Labels\n#{defs.join}end\n" }.each { |path, text| Probe.write(root, path, text) }
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      _, out, err = Shop.sigfactory(root, "check", "--no-baseline")
      assert_equal [3, 4, 5, 6], out.lines.grep(%r{\Alib/labels\.rb.*\[error\]}).map { |row| starts.rindex { _1 <= row[/:(\d+):/, 1].to_i } }.uniq, out + err
    end
  end
end
