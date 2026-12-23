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
          def relay_local(flag)
            local = Integer("bad", exception: flag)
            carried(local)
          end
          def split(flag)
            a, _b = Integer("bad", exception: flag), 2
            parallel(a)
          end
          def packet(flag)
            pair = (_a, _b = Integer("bad", exception: flag), 2)
            first_value(pair[0])
          end
          def single(flag) = single_value((_a, _b = Integer("bad", exception: flag)))
          def control = fixed_value((_a, _b = Integer("1")))
          def direct(flag) = Integer("bad", **{ exception: flag })
          def spread(flag) = via_spread(Integer("bad", **{ exception: flag }))
          def literal = via_literal(Integer("bad", **{ exception: false }))
          def fixed = exact(Integer("1"))
          private
          def first_value(value) = value
          def single_value(value) = value
          def fixed_value(value) = value
          def sink(value) = value
          def keyed(input:) = input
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
      assert_nil reader.relay_local(false)
      assert_nil reader.split(false)
      assert_nil reader.packet(false)
      assert_nil reader.single(false)
      assert_equal 1, reader.control
      assert_nil reader.direct(false)
      assert_nil reader.spread(false)
      assert_nil reader.literal
      assert_equal 1, reader.fixed
      Probe.write(root, "lib/reader.rb", source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      text = File.read(File.join(root, "sig/sigfactory/reader.rbs"))
      decl = RBS::Parser.parse_signature(text).last.fetch(0)
      methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
      # Each gives the value it is handed, so its result is what the call passes.
      %i[sink carried parallel via_spread first_value single_value].each do |name|
        assert_equal "Value", methods.fetch(name).required_positionals.first.type.to_s
        assert_equal "Value", methods.fetch(name).return_type.to_s
      end
      # The value of a multiple assignment that something takes is left out
      # (MisreadForms).
      assert_equal "untyped", methods.fetch(:fixed_value).return_type.to_s
      assert_equal "untyped", methods.fetch(:direct).return_type.to_s
      assert_equal "Value", methods.fetch(:keyed).required_keywords.fetch(:input).type.to_s
      assert_equal "Value", methods.fetch(:keyed).return_type.to_s
      assert_equal "::Integer", methods.fetch(:exact).required_positionals.first.type.to_s
      assert_equal "::Integer | nil", methods.fetch(:via_literal).return_type.to_s.delete("()")
      assert_equal "::Integer", methods.fetch(:fixed).return_type.to_s
      assert_equal 0, Shop.sigfactory(root, "check", "--no-baseline", "--frozen").first
    end
  end
end
