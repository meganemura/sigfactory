# frozen_string_literal: true

# Run from Generate revision 50aae6cd with bundle exec ruby -Itest SCRIPT.
# This is a pinned counterexample replay, not a green production gate.
require "test_helper"
require_relative "keyword_result"
require_relative "keyword_dispatch"
require_relative "../lean/selector_replay"

class KeywordTransferTest < Minitest::Test
  def test_record_transfer
    prior = ENV["SIGFACTORY_POSITIONAL_RECORDS"]
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = "1"
    bodies = ["", "fields.clear", "other = fields; other.delete(:label)"]
    lines = ["import KeywordResult", "open Sigfactory.KeywordTransfer Sigfactory.KeywordFields",
             "def call : Call := ⟨[1], fun _ => 1, fun _ => []⟩"]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      source = bodies.each_with_index.map do |body, i|
        <<~SOURCE
          class Parcel#{i}
            def run = deliver#{i}(label: "book")
            private
            def deliver#{i}(fields)
              #{body}
              extract#{i}(fields)
            end
            def extract#{i}(data) = data[:label]
          end
        SOURCE
      end.join
      Probe.write(root, "lib/parcel.rb", source)
      scope = Module.new
      scope.module_eval(source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      assert_equal 0, Shop.sigfactory(root, "rbs").first
      assert_equal 0, Shop.sigfactory(root, "check", "--no-baseline", "--frozen").first
      bodies.each_index do |i|
        runtime = scope.const_get("Parcel#{i}")
        text = File.read(File.join(root, "sig/sigfactory/parcel#{i}.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        ast = Prism.parse(source)
        assert ast.success?
        klass = ast.value.statements.body.fetch(i)
        assert_equal "::#{klass.constant_path.slice}", decl.name.to_s
        link = KeywordResult.link(klass, :run)
        refute_nil link
        label, middle, reader, effects = link
        mutations = [[], [:clear], [:delete]].fetch(i)
        pin = KeywordDispatch.new(runtime, middle, reader, mutations)
        result, matched = pin.replay(runtime.new)
        assert matched
        methods = decl.members.to_h { |m| [m.name.to_s, m.overloads.fetch(0).method_type.type] }
        assert_equal i.zero?, result.is_a?(String)
        if ENV["VERIFY_RECORD_GUARD"] == "1" && !i.zero?
          [middle, reader].each do |name|
            assert_equal "untyped", methods.fetch(name.to_s).required_positionals.fetch(0).type.to_s
          end
          [middle, reader, :run].each { |name| assert_equal "untyped", methods.fetch(name.to_s).return_type.to_s }
          next
        end
        tags = { "::String" => 1, "::Integer" => 2, "nil" => 0 }
        entry, downstream = [middle.to_s, reader.to_s].map do |name|
          record = methods.fetch(name).required_positionals.fetch(0).type
          tags.fetch(record.fields.fetch(label).to_s)
        end
        assert_equal "::String", methods.fetch("run").return_type.to_s
        [reader, middle, :run].each do |selector|
          emitted = tags.fetch(methods.fetch(selector.to_s).return_type.to_s)
          lines << "#guard (#{effects}).map (Sigfactory.KeywordResult.result id [#{emitted}] (get call 1)) " \
                   "== some #{result.is_a?(String)}"
        end
        lines << "#guard keeps id [#{entry}] (get call 1) []"
        lines << "#guard (#{effects}).map (keeps id [#{downstream}] (get call 1)) == some #{result.is_a?(String)}"
      end
    end
    lines << "#guard !keeps id [1] (get call 1) [.replace (some 2)]"
    lines << "#guard !keeps id [1] (get call 1) [.unknown]"
    SelectorReplay.verify(lines)
  ensure
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = prior
  end
end
