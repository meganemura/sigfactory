# frozen_string_literal: true

require "test_helper"

class RelayOverloadTest < Minitest::Test
  def test_an_unknown_overload_cannot_certify_the_next_argument
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      source = <<~SOURCE
        class Reader
          def relay(flag) = sink(Integer("bad", exception: flag))
          def relay_key(flag) = keyed(input: Integer("bad", exception: flag))
          def siblings(flag) = mixed(label: "code", input: Integer("bad", exception: flag))
          def twice(flag)
            twins(label: "one", input: Integer("bad", exception: flag)); twins(label: "two", input: 2)
          end
          def through_local(flag)
            choice = Integer("bad", exception: flag)
            indirect(label: "fixed", input: choice)
          end
          def packet(flag) = packed(label: "fixed", **{ input: Integer("bad", exception: flag) })
          def relay_local(flag)
            local = Integer("bad", exception: flag)
            carried(local)
          end
          def split(flag)
            a, _b = Integer("bad", exception: flag), 2
            parallel(a)
          end
          def direct(flag) = Integer("bad", **{ exception: flag })
          def spread(flag) = via_spread(Integer("bad", **{ exception: flag }))
          def literal = via_literal(Integer("bad", **{ exception: false }))
          def fixed = exact(Integer("1"))
          private
          def sink(value) = value
          def keyed(input:) = input
          def mixed(label:, input:) = label
          def twins(label:, input:) = label
          def indirect(label:, input:) = label
          def packed(label:, input:) = label
          def carried(value) = value
          def parallel(value) = value
          def via_spread(value) = value
          def via_literal(value) = value
          def exact(value) = value
        end
      SOURCE
      scope = Module.new
      scope.module_eval(source)
      reader = scope.const_get(:Reader).new
      assert_nil reader.relay(false)
      assert_nil reader.relay_key(false)
      assert_equal "code", reader.siblings(false)
      assert_nil reader.relay_local(false)
      assert_nil reader.split(false)
      assert_nil reader.direct(false)
      assert_nil reader.spread(false)
      assert_nil reader.literal
      assert_equal 1, reader.fixed
      Probe.write(root, "lib/reader.rb", source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      switch = "SIGFACTORY_SIBLING_KEYWORDS"
      held = "SIGFACTORY_HELD_STRINGS"
      previous = ENV[switch]
      prior = ENV[held]
      begin
        %w[00 10 01 11 00].each do |mode|
          ENV[switch] = mode[0]
          ENV[held] = mode[1]
          status, out, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, status, out + err
          text = File.read(File.join(root, "sig/sigfactory/reader.rbs"))
          decl = RBS::Parser.parse_signature(text).last.fetch(0)
          methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
          %i[sink carried parallel via_spread].each do |name|
            assert_equal "untyped", methods.fetch(name).required_positionals.first.type.to_s
            assert_equal "untyped", methods.fetch(name).return_type.to_s
          end
          assert_equal "untyped", methods.fetch(:mixed).required_keywords.fetch(:input).type.to_s
          assert_equal "untyped", methods.fetch(:direct).return_type.to_s
          assert_equal "untyped", methods.fetch(:keyed).required_keywords.fetch(:input).type.to_s
          assert_equal "untyped", methods.fetch(:keyed).return_type.to_s
          assert_equal "::Integer", methods.fetch(:exact).required_positionals.first.type.to_s
          assert_equal "::Integer | nil", methods.fetch(:via_literal).return_type.to_s.delete("()")
          assert_equal "::Integer", methods.fetch(:fixed).return_type.to_s
          check, stdout, stderr = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, check, stdout + stderr
          %i[mixed indirect].each do |name|
            expected = mode[0] == "1" && (name == :mixed || mode[1] == "1") ? "::String" : "untyped"
            assert_equal expected, methods.fetch(name).required_keywords.fetch(:label).type.to_s
            assert_equal expected, methods.fetch(name).return_type.to_s
            assert_equal "untyped", methods.fetch(name).required_keywords.fetch(:input).type.to_s
          end
          assert_equal "untyped", methods.fetch(:twins).required_keywords.fetch(:label).type.to_s
          assert_equal "untyped", methods.fetch(:packed).required_keywords.fetch(:label).type.to_s
        end
      ensure
        ENV[switch] = previous
        ENV[held] = prior
      end
    end
  end
end
