# frozen_string_literal: true

require "test_helper"

class PatchLeaksTest < Minitest::Test
  def entry(name: "title", line: 5, input: "text", parser: "JSON")
    code = "#{parser}.parse(#{input})"
    leak = Sigfactory::Leaks::Leak.new(path: "sig/desk.rbs", line: 2, type: "String",
      subject: "the result of Desk##{name}", kind: "result", at: "lib/desk.rb:#{line}",
      what: "`#{code}`: ::#{parser}#parse gives `untyped`")
    Sigfactory::PatchLeaks::Entry.new(leak:, ending: code, source: code, locals: { input => 0 }, temporary: "value")
  end

  def test_moves_and_renames_are_neither_fixes_nor_new_leaks
    before = [entry]
    [entry(line: 7), entry(name: "label"), entry(input: "raw"), entry(name: "label", input: "raw")].each do |item|
      assert_equal [[], 0], Sigfactory::PatchLeaks.compare(before, [item])
    end
    assert_equal [[], 1], Sigfactory::PatchLeaks.compare(before, [])
  end

  def test_a_rule_without_a_location_follows_only_a_unique_method_rename
    before = { "lib/desk.rb" => "class Desk\n  def title = nil\nend" }
    after = { "lib/desk.rb" => "class Desk\n  def label = nil\nend" }
    original, renamed = %w[title label].map do |name|
      leak = entry(name:).leak.with(kind: "rule", what: "the rules give `nil`", at: nil)
      Sigfactory::PatchLeaks.entries([leak]) { nil }.first
    end
    names = Sigfactory::PatchLeaks.renames(before, after)
    assert_equal [[], 0], Sigfactory::PatchLeaks.compare([original], [renamed], renames: names)
    ["def label = false", "def self.label = nil", "def label(x) = nil", "def label = nil\n  def extra = nil"].each do |body|
      changed = { "lib/desk.rb" => "class Desk\n  #{body}\nend" }
      names = Sigfactory::PatchLeaks.renames(before, changed)
      assert_equal [[renamed], 1], Sigfactory::PatchLeaks.compare([original], [renamed], renames: names)
    end
  end

  def test_a_rename_compares_the_heredoc_body_even_after_an_endless_definition
    ["def old\n    <<~DOC\n      before\n    DOC\n  end", "def old = <<~DOC\n    before\n  DOC"].each do |body|
      [body, body.sub("before", 'before #{1}')].each do |method|
        text = "class Desk\n  #{method}\nend\n"
        before = { "lib/desk.rb" => text }
        same = { "lib/desk.rb" => text.sub("old", "fresh") }
        changed = { "lib/desk.rb" => text.sub("old", "fresh").sub("before", "after") }
        assert_equal({ "Desk#old" => "Desk#fresh" }, Sigfactory::PatchLeaks.renames(before, same))
        assert_empty Sigfactory::PatchLeaks.renames(before, changed)

        signed = ["class Desk\n  def old: () -> String\nend"]
        rows = Sigfactory::PatchedSignatures.rows(before:, after: { "lib/desk.rb" => text.sub("before", "after") },
          signed_before: signed, signed_after: signed, decisions: Sigfactory::Results::NONE)
        assert_equal [true], rows.map(&:touched)
      end
    end
  end

  def test_a_second_occurrence_is_new_and_a_different_parser_is_not_a_rename
    extra = entry(name: "other")
    assert_equal [[extra], 0], Sigfactory::PatchLeaks.compare([entry], [extra, entry(line: 9)])
    other = entry(name: "label", parser: "YAML")
    assert_equal [[other], 1], Sigfactory::PatchLeaks.compare([entry], [other])
  end

  def test_identical_occurrences_are_consumed_once_before_renames
    original = entry
    second = entry(line: 6)
    moved = entry(line: 14)
    renamed = entry(name: "label", input: "raw")
    duplicate = entry(name: "copy", line: 8)
    changed = entry(parser: "YAML", line: 9)
    before = [original, second]
    after = [renamed, changed, moved, duplicate]
    assert_equal [[changed, duplicate], 0], Sigfactory::PatchLeaks.compare(before, after)
    assert_equal [[], 1], Sigfactory::PatchLeaks.compare(before, [renamed])
    assert_equal [original, second], before
    assert_equal [renamed, changed, moved, duplicate], after
  end

  def test_switching_arguments_is_a_new_leak
    first, second = %w[first second].map do |name|
      leak = entry(input: name, line: 3).leak
      Sigfactory::PatchLeaks.entries([leak]) { "class Desk\n  def title(first, second)\n    JSON.parse(#{name})\n  end\nend" }.first
    end
    assert_equal [[second], 1], Sigfactory::PatchLeaks.compare([first], [second])
  end

  def test_a_bare_call_is_neither_a_local_rename_nor_safe_to_repeat
    first, second = %w[first second].map do |name|
      leak = entry(input: name, line: 3).leak
      Sigfactory::PatchLeaks.entries([leak]) { "class Desk\n  def title\n    JSON.parse(#{name})\n  end\nend" }.first
    end
    assert_equal [[second], 1], Sigfactory::PatchLeaks.compare([first], [second])
    call = first.leak.with(kind: "argument", subject: "text of Desk#save")
    found = Sigfactory::PatchLeaks.entries([call]) { "class Desk\n  def run\n    save(label)\n  end\nend" }
    assert_nil Sigfactory::PatchLeaks.advice(found.first)
    found = Sigfactory::PatchLeaks.entries([call]) { "class Desk\n  def run(label)\n    save(label)\n  end\nend" }
    assert_includes Sigfactory::PatchLeaks.advice(found.first), "::Kernel.raise(::TypeError) unless ::String === label"
  end

  def test_guard_the_returned_value_once_even_when_the_parser_is_not_the_last_call
    ["::JSON.parse(text)", "JSON.parse(text.strip)", 'JSON.parse(text)["name"]', "JSON.parse(text) # data", "JSON.parse(\n    text\n  )"].each do |expr|
      source = "def title(text)\n  #{expr}\nend"
      result = Sigfactory::PatchLeaks.entries([entry(line: 2).leak]) { source }.first
      assert_includes Sigfactory::PatchLeaks.advice(result), "value = #{expr}\n::Kernel.raise"
    end
    assigned = Sigfactory::PatchLeaks.entries([entry(line: 2).leak]) { "def title(text)\n  raw = JSON.parse(text)\n  raw\nend" }.first
    assert_includes Sigfactory::PatchLeaks.advice(assigned), "After this assignment, write `::Kernel.raise(::TypeError) unless ::String === raw`"
    ["JSON.parse(text) if valid", "JSON.parse(text)\n  other", "JSON.parse(text); other", "other(JSON.parse(text))"].each do |expr|
      source = "def title(text)\n  #{expr}\nend"
      result = Sigfactory::PatchLeaks.entries([entry(line: 2).leak]) { source }.first
      assert_nil Sigfactory::PatchLeaks.advice(result)
    end
  end

  def test_a_heredoc_body_does_not_fit_in_the_call_range
    ["text", '#{text}'].each do |body|
      ["", "raw = "].each do |prefix|
        source = "def title(text)\n  #{prefix}JSON.parse(<<~DOC)\n    #{body}\n  DOC\n#{"  raw\n" unless prefix.empty?}end"
        result = Sigfactory::PatchLeaks.entries([entry(line: 2).leak]) { source }.first
        assert_nil Sigfactory::PatchLeaks.advice(result)
      end
    end
  end

  def test_only_unmatched_leaks_need_method_names
    original = entry
    assert_equal [[], 0], Sigfactory::PatchLeaks.compare([original], [original]) { flunk }
    assert_equal [[original], 0], Sigfactory::PatchLeaks.compare([], [original]) { flunk }
    renamed = entry(name: "label", input: "raw")
    result = Sigfactory::PatchLeaks.compare([original], [renamed]) do |surviving|
      surviving << "Desk#other"
      {}
    end
    assert_equal [[], 0], result
  end

  def test_fixing_one_method_cannot_hide_a_leak_in_another
    Dir.mktmpdir do |root|
      write = lambda do |path, text|
        full = File.join(root, path)
        FileUtils.mkdir_p(File.dirname(full))
        File.write(full, text)
      end
      write.call("desk.gemspec", 'Gem::Specification.new { |s| s.name = "desk"; s.version = "1"; s.summary = "d"; s.authors = ["d"]; s.files = [] }')
      write.call("Steepfile", "target :lib do\n  check \"lib\"\n  signature \"sig\"\nend\n")
      write.call("config/sigfactory.rb", "Sigfactory.infer_types = true\n")
      write.call("sig/hand.rbs", "module Area\nend\nclass Area::Desk\n  def title: (String text) -> String\n  def label: (String text) -> String\nend\n")
      source = "require \"json\"\nmodule Area; end\nclass Area:: Desk\n  def size = 1\n  if true\n  def title(text)\n    JSON.parse(text)\n  end\n  def label(text)\n    text\n  end\n  end\nend\n"
      write.call("lib/desk.rb", source)
      code, _, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, err
      [%w[init -q], %w[add -A], %w[-c user.name=Shop -c user.email=shop@example.com -c commit.gpgsign=false commit -q -m base]].each do |args|
        assert system("git", "-C", root, *args)
      end
      edited = source.sub("JSON.parse(text)", "text").sub("def label(text)\n    text", "def label(text)\n    JSON.parse(text)")
      write.call("lib/desk.rb", edited)
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "Desk#label"
      assert_includes err, "1 leak removed"
    end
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
      assert_includes out, "::Kernel.raise(::TypeError) unless ::String === value"
      write.call("lib/desk.rb", source.sub("    text\n", "    value = JSON.parse(text)\n    ::Kernel.raise(::TypeError) unless ::String === value\n    value\n"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      refute_includes err, "new leak"

      overridden = source.sub("    text\n", "    JSON.parse(text)\n").sub("  def size", "  def raise(*) = nil\n  def size")
      write.call("lib/desk.rb", overridden)
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      refute_includes out, "::Kernel.raise("
      assert_includes err, "may redefine raise"
      assert_includes err, "1 new leak"

      write.call("lib/desk.rb", source.sub("    text\n", "    nil\n"))
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 1, code, out + err
      assert_includes out, "Desk#title"
      assert_includes out, "sig/hand.rbs:2"
      assert_includes out, "nil"
      refute_includes err, "touches no method"
      assert system("git", "-C", root, "-c", "user.name=Shop", "-c", "user.email=shop@example.com", "-c", "commit.gpgsign=false", "commit", "-qm", "existing leak", "--", "lib/desk.rb")
      code, out, err = Shop.sigfactory(root, "rbs", "--since", "HEAD")
      assert_equal 0, code, out + err
      refute_includes out, "new leak"
    end
  end
end
