# frozen_string_literal: true

require "test_helper"

class PatchLeaksTest < Minitest::Test
  def entry(name: "title", line: 5, input: "text", parser: "JSON")
    code = "#{parser}.parse(#{input})"
    leak = Sigfactory::Leaks::Leak.new(path: "sig/desk.rbs", line: 2, type: "String",
      subject: "the result of Desk##{name}", kind: "result", at: "lib/desk.rb:#{line}",
      what: "`#{code}`: ::#{parser}#parse gives `untyped`")
    Sigfactory::PatchLeaks::Entry.new(leak:, source: code)
  end

  def test_moves_and_renames_are_neither_fixes_nor_new_leaks
    before = [entry]
    [entry(line: 7), entry(name: "label"), entry(input: "raw"), entry(name: "label", input: "raw")].each do |item|
      assert_equal [[], 0], Sigfactory::PatchLeaks.compare(before, [item])
    end
    assert_equal [[], 1], Sigfactory::PatchLeaks.compare(before, [])
  end

  def test_a_second_occurrence_is_new_and_a_different_parser_is_not_a_rename
    extra = entry(name: "other")
    assert_equal [[extra], 0], Sigfactory::PatchLeaks.compare([entry], [extra, entry(line: 9)])
    other = entry(name: "label", parser: "YAML")
    assert_equal [[other], 1], Sigfactory::PatchLeaks.compare([entry], [other])
  end

  def test_compare_written_results_even_without_a_generated_method_diff
    Dir.mktmpdir do |root|
      write = lambda do |path, text|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, text)
      end
      write.call("desk.gemspec", 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1"; s.summary = "d"; s.authors = ["d"]; s.files = [] }')
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.call("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      write.call("sig/hand.rbs", "class Desk\n  def title: (String text) -> String\nend\n")
      source = "require \"json\"\nclass Desk\n  def size = 1\n  def title(text)\n    text\n  end\nend\n"
      write.call("lib/desk.rb", source)
      code, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, err
      [%w[init -q], %w[add -A], %w[-c user.name=Shop -c user.email=shop@example.com -c commit.gpgsign=false commit -q -m base]].each do |args|
        assert system("git", "-C", root, *args)
      end
      write.call("lib/desk.rb", source.sub("    text\n", "    JSON.parse(text)\n"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "raise(TypeError) unless String === value"
      write.call("lib/desk.rb", source.sub("    text\n", "    value = JSON.parse(text)\n    raise(TypeError) unless String === value\n    value\n"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      refute_includes err, "new leak"
    end
  end
end
