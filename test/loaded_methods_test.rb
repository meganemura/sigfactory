# frozen_string_literal: true

require "test_helper"

# The methods that a file adds to a class of Ruby's own, called in a file
# that loads it.
class LoadedMethodsTest < Minitest::Test
  LABELS = "class String\n  def boxed(edge = \"|\")\n    edge + self + edge\n  end\nend\n"

  def brought?(call: "\"Tea\".boxed", load: "require_relative \"../script/labels\"\n", script: LABELS, more: {}, type: "::String", name: "boxed")
    text = "#{load}\n\n#{call}\n"
    texts = { "test/labels_test.rb" => text, "script/labels.rb" => script, **more }
    line = text.lines.index { _1.include?(".#{name}") } + 1
    row = Sigfactory::Diagnostic.new(path: "test/labels_test.rb", line:, column: text.lines[line - 1].index(".#{name}") + 1, severity: "error", id: "Ruby::NoMethod",
                                     message: "Type `#{type}` does not have method `#{name}`", model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::LoadedMethods.new(-> { texts }) { texts[_1] }.brought?(row)
  end

  def test_a_method_the_loaded_file_adds
    assert brought?
    assert brought?(call: "\"茶\".boxed(\"*\")")
    assert brought?(load: "require_relative \"../script/labels.rb\"\n")
    assert brought?(more: { "app/plain.rb" => "text.encode(\"UTF-8\", undef: :replace)\n" })
    assert brought?(script: "require \"json\"\nWIDTH = 10\ndef width = WIDTH\n#{LABELS}print \"x\" if $0 == __FILE__\n")
  end

  # Each of these calls fails when it runs, or may.
  def test_what_stays_a_finding
    refute brought?(name: "boxde", call: "\"Tea\".boxde")
    refute brought?(type: "::Symbol", call: ":tea.boxed")
    refute brought?(call: "\"Tea\".boxed(1, 2)")
    refute brought?(call: "\"Tea\".boxed(*edges)")
    refute brought?(load: "")
    refute brought?(load: "require_relative \"../script/other\"\n")
    refute brought?(load: "require_relative \"../script/labels\" if ENV[\"LABELS\"]\n")
    refute brought?(load: "require_relative \"../script/\#{name}\"\n")
    refute brought?(load: "\"Tea\".boxed\nrequire_relative \"../script/labels\"\n")
    refute brought?(script: "return if $0 == \"rake\"\n#{LABELS}")
    refute brought?(script: "if ENV[\"LABELS\"]\n#{LABELS}end\n")
    refute brought?(script: "module Labels\n#{LABELS}end\n")
    refute brought?(script: "class String\n  private\n\n  def boxed = self\nend\n")
    refute brought?(script: "class String\n  def self.boxed = self\nend\n")
    refute brought?(more: { "app/plain.rb" => "String.remove_method(:boxed)\n" })
    refute brought?(more: { "app/plain.rb" => "class String\n  undef :boxed\nend\n" })
  end
end
