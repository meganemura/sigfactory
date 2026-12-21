# frozen_string_literal: true

require "test_helper"

class ScalarDefaultsTest < Minitest::Test
  def test_independent_omissions
    key = "SIGFACTORY_SCALAR_DEFAULTS"
    old = ENV[key]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def run(x)
            pack(item: x)
            rewrite
            rewrite(value: 0)
            bound(label: "s")
            bound(label: "s", other: 0)
            mixed
            mixed(label: x)
          end
          private
          def pack(item:, label: "box", width: 0, pad: 1) = label
          def rewrite(label: "box", value: (label = 1)) = label
          def bound(label:, other: (label = 1)) = label
          def mixed(label: "box") = label
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV[key] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        text = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
        pack = methods.fetch(:pack)
        { label: "::String", width: "::Integer", pad: "::Integer" }.each do |name, type|
          assert_equal(flag == "1" ? type : "untyped", pack.optional_keywords.fetch(name).type.to_s, text)
        end
        assert_equal(flag == "1" ? "::String" : "untyped", pack.return_type.to_s, text)
        assert_equal "untyped", methods.fetch(:bound).return_type.to_s, text
        %i[rewrite mixed].each do |name|
          assert_equal "untyped", methods.fetch(name).optional_keywords.fetch(:label).type.to_s, text
        end
        status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
        assert_equal 0, status, out + err
      end
    end
  ensure
    ENV[key] = old
  end
end
