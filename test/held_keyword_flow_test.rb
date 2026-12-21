# frozen_string_literal: true

require "test_helper"

class HeldKeywordFlowTest < Minitest::Test
  def test_literal_survives_held_sibling_and_cache_switch
    previous = ENV["SIGFACTORY_BOOLEAN_KEYWORDS"]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def run(x)
            x = nil
            [1].each { |value| x = value }
            route(x, fresh: true)
            route(x, fresh: false)
          end
          private
          def route(x, fresh:) = fresh
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV["SIGFACTORY_BOOLEAN_KEYWORDS"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        text = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
        route = methods.fetch(:route)
        expected = flag == "1" ? "bool" : "untyped"
        assert_equal expected, route.required_keywords.fetch(:fresh).type.to_s
        assert_equal expected, route.return_type.to_s
        assert_equal "untyped", route.required_positionals.first.type.to_s
        assert_equal "untyped", methods.fetch(:run).return_type.to_s
        assert_equal 0, Shop.sigfactory(root, "check", "--no-baseline", "--frozen").first
      end
    end
  ensure
    ENV["SIGFACTORY_BOOLEAN_KEYWORDS"] = previous
  end
end
