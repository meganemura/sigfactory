# frozen_string_literal: true

require "test_helper"

class ComposedKeywordsTest < Minitest::Test
  def test_both_branches_need_independent_evidence
    keys = %w[SIGFACTORY_LITERAL_SIBLINGS SIGFACTORY_SCALAR_DEFAULTS]
    saved = keys.map { ENV[_1] }
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      source = <<~SOURCE
        class Parcel
          def run(input, flag)
            pack(label: "box", count: Integer(input, exception: flag))
          end
          private
          def pack(label:, count:, fallback: "other")
            count ? label : fallback
          end
        end
      SOURCE
      scope = Module.new
      scope.module_eval(source)
      parcel = scope.const_get(:Parcel).new
      assert_equal "box", parcel.run("1", false)
      assert_equal "other", parcel.run("bad", false)
      Probe.write(root, "lib/parcel.rb", source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[00 10 01 11 00].each do |arm|
        keys.each_with_index { |key, i| ENV[key] = arm[i] }
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        text = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        decl = RBS::Parser.parse_signature(text).last.fetch(0)
        methods = decl.members.to_h { |m| [m.name, m.overloads.fetch(0).method_type.type] }
        pack = methods.fetch(:pack)
        assert_equal "untyped", pack.required_keywords.fetch(:count).type.to_s, text
        assert_equal(arm[0] == "1" ? "::String" : "untyped", pack.required_keywords.fetch(:label).type.to_s, text)
        assert_equal(arm[1] == "1" ? "::String" : "untyped", pack.optional_keywords.fetch(:fallback).type.to_s, text)
        assert_equal(arm == "11" ? "::String" : "untyped", pack.return_type.to_s, arm + text)
        status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
        assert_equal 0, status, out + err
      end
    end
  ensure
    keys.each_with_index { |key, i| ENV[key] = saved[i] }
  end
end
