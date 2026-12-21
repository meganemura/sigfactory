# frozen_string_literal: true

# Run from Generate revision bd0fc1a9 with bundle exec ruby -Itest SCRIPT.
require "test_helper"
require_relative "../lean/selector_replay"

class RecordMergeTest < Minitest::Test
  TAGS = { "nil" => 0, "::String" => 1, "::Integer" => 2, "false" => 3, "true" => 4, "::Symbol" => 5 }.freeze

  def test_merge
    old = ENV["SIGFACTORY_POSITIONAL_RECORDS"]
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = "1"
    lines = ["import RecordMerge", "open Sigfactory.RecordMerge Sigfactory.KeywordResult"]
    values = [nil, "book", 2, false, true, :x]
    packets = [{ extra: 1 }] + values.map { |v| { label: v } }
    cell = ->(h) { h.key?(:label) ? "some #{values.index(h.fetch(:label))}" : "none" }
    packets.product(packets) do |base, patch|
      before = base.dup
      merged = base.merge(**patch)
      refute_same base, merged
      assert_equal before, base
      lines << "#guard possible [#{cell.call(base)}] [#{cell.call(patch)}] == [#{cell.call(merged)}]"
    end

    base = { label: +"book" }
    copy = base.merge(extra: 1)
    assert_same base[:label], copy[:label]
    copy[:label].clear
    assert_empty base[:label]

    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      patches = [{ extra: 1 }, { label: 2 }, { label: nil }, { label: false }, { label: :x }]
      source = patches.each_with_index.map do |patch, i|
        key, value = patch.first
        <<~SOURCE
          class Parcel#{i}
            def run = deliver#{i}(label: "book")
            private
            def deliver#{i}(fields) = extract#{i}(fields.merge(#{key}: #{value.inspect}))
            def extract#{i}(data) = data[:label]
          end
        SOURCE
      end.join
      scope = Module.new
      scope.module_eval(source)
      Probe.write(root, "lib/parcel.rb", source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      assert_equal 0, Shop.sigfactory(root, "rbs").first
      assert_equal 0, Shop.sigfactory(root, "check", "--no-baseline", "--frozen").first
      patches.each_with_index do |patch, i|
        value = scope.const_get("Parcel#{i}").new.run
        token = values.index(value)
        refute_nil token
        text = File.read(File.join(root, "sig/sigfactory/parcel#{i}.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        assert_equal 3, decl.members.size
        expression = "(possible [some 1] [#{cell.call(patch)}])"
        lines << "#guard #{expression} == [some #{token}]"
        decl.members.each do |member|
          type = member.overloads.fetch(0).method_type.type.return_type
          tags = type.types.map { |t| TAGS.fetch(t.to_s) }
          assert_includes tags, token
          assert_operator tags.uniq.size, :>, 1
          lines << "#guard #{expression}.all (returns id #{tags.inspect})"
        end
      end
    end
    SelectorReplay.verify(lines)
  ensure
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = old
  end
end
