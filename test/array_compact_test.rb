# frozen_string_literal: true

require_relative "test_helper"

class ArrayCompactTest < Minitest::Test
  def test_specialize_only_array_with_boot_evidence
    key = "SIGFACTORY_ARRAY_COMPACT"
    before = ENV[key]
    facts = Shop.facts
    verified = facts.with(expansions: (facts.expansions || {}).merge("array_compact_blank" => [{}]))
    write = lambda do |input|
      Sigfactory::Signatures.of(input, Shop.declarations, Shop.outlines)
    end
    ENV[key] = "1"
    files = write.call(verified)
    array = files.fetch("array.rbs")
    assert_match(/def compact_blank: .* -> ::Array\[[A-Z]\w*\]/, array)
    RBS::Parser.parse_signature(array)
    refute_includes files.fetch("enumerable.rbs", ""), "H_array_compact"
    refute_includes files.fetch("hash.rbs", ""), "H_array_compact"
    refute_includes write.call(facts).fetch("array.rbs"), "H_array_compact"
    replaced = verified.with(patches: verified.patches.map do |patch|
      patch.name == "Array" ? patch.with(prepends: ["Override"]) : patch
    end)
    refute_includes write.call(replaced).fetch("array.rbs"), "H_array_compact"
    ENV.delete(key)
    refute_includes write.call(verified).fetch("array.rbs"), "H_array_compact"
    assert_includes Sigfactory::Workspace::KEYED_SWITCHES, key
  ensure
    ENV[key] = before
  end
end
