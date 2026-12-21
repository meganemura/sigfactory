# frozen_string_literal: true

require "test_helper"

class PositionalRecordFlowTest < Minitest::Test
  def test_clear_and_alias_deletion_invalidate_downstream_types
    previous = ENV["SIGFACTORY_POSITIONAL_RECORDS"]
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = "1"
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      bodies = ["", "fields.clear", "other = fields; other.delete(:label)"]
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
        result = scope.const_get("Parcel#{i}").new.run
        text = File.read(File.join(root, "sig/sigfactory/parcel#{i}.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        methods = decl.members.to_h { |m| [m.name.to_s, m.overloads.fetch(0).method_type.type] }
        assert_equal i.zero?, result.is_a?(String)
        assert_nil result unless i.zero?
        assert_equal i.zero? ? "::String" : "untyped", methods.fetch("run").return_type.to_s
        ["deliver#{i}", "extract#{i}"].each do |name|
          input = methods.fetch(name).required_positionals.fetch(0).type
          if i.zero?
            assert_equal "::String", input.fields.fetch(:label).to_s
          else
            assert_equal "untyped", input.to_s
          end
        end
      end
    end
  ensure
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = previous
  end

  def test_labels_flow_through_a_private_call_and_leave_the_cache
    previous = ENV["SIGFACTORY_POSITIONAL_RECORDS"]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def run = deliver(label: "book")

          private

          def deliver(fields) = extract(fields)
          def extract(data) = data[:label]
        end
      SOURCE
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV["SIGFACTORY_POSITIONAL_RECORDS"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        written = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        RBS::Parser.parse_signature(written)
        if flag == "1"
          assert_match(/def deliver: .*:label => ::String/, written)
          assert_match(/def extract: .*(?:label:|:label =>) ::String/, written)
          assert_match(/def run: .*-> ::String$/, written)
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        else
          assert_match(/def deliver: .*untyped fields/, written)
          assert_match(/def extract: .*untyped data/, written)
        end
      end
    end
  ensure
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = previous
  end
end
