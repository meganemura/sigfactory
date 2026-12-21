# frozen_string_literal: true

require "test_helper"

class BooleanDefaultTest < Minitest::Test
  def test_an_omission_and_a_boolean_literal_support_the_same_keyword
    switch = "SIGFACTORY_BOOLEAN_DEFAULTS"
    previous = ENV[switch]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def run(x)
            relay
            relay(active: true)
            dynamic
            dynamic(active: x)
            supplied
            supplied(active: true)
            only
          end
          private
          def relay(active: false) = active
          def dynamic(active: false) = active
          def supplied(active: other) = active
          def other = 1
          def only(active: false) = active
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV[switch] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        text = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
        expected = flag == "1" ? "bool" : "untyped"
        assert_equal expected, methods.fetch(:relay).optional_keywords.fetch(:active).type.to_s, text
        assert_equal expected, methods.fetch(:relay).return_type.to_s
        %i[dynamic supplied only].each do |name|
          assert_equal "untyped", methods.fetch(name).optional_keywords.fetch(:active).type.to_s
        end
        status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
        assert_equal 0, status, out + err
      end
    end
  ensure
    ENV[switch] = previous
  end
end
