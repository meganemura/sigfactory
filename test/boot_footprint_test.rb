# frozen_string_literal: true

require_relative "test_helper"
require "sigfactory/reflect"
require "sigfactory/bounded_lookup"

class BootFootprintTest < Minitest::Test
  def test_only_matching_initializer_methods_discharge_a_prepend
    Dir.mktmpdir do |root|
      path = "config/initializers/boot_sample.rb"
      text = <<~SOURCE
        module BootFootprintSample
          private
          def hidden = 1
        end
        String.prepend BootFootprintSample
      SOURCE
      Probe.write(root, path, text)
      # Load only the module in this process. Never modify String.
      Object.class_eval(text.lines.take(4).join, File.join(root, path))
      observed = Sigfactory::Reflect.initializer_methods(root)
      assert_equal [{ "definition" => "BootFootprintSample", "statement" => "hidden" }], observed
      rows = Sigfactory::Redefined.definitions({ path => text })
      call = Prism.parse(text).value.statements.body.last
      names = { "BootFootprintSample" => ["hidden"] }
      assert_equal ["hidden"], Sigfactory::BoundedLookup.initializer_footprint(call, rows, names)
      assert_nil Sigfactory::BoundedLookup.initializer_footprint(call, rows, {})
      assert_nil Sigfactory::BoundedLookup.initializer_footprint(call, rows, names.transform_values { ["other"] })
      facts = Struct.new(:read_from).new("app")
      assert_equal rows, Sigfactory::BoundedLookup.narrow(rows, { path => text }, facts)
      narrowed = Sigfactory::BoundedLookup.narrow(rows, { path => text }, facts, boot: names)
      assert_equal ["hidden"], narrowed.find { _1.label.start_with?("prepend of ") }.names
      BootFootprintSample.define_singleton_method(:prepended) { |_| nil }
      assert_empty Sigfactory::Reflect.initializer_methods(root)
    ensure
      Object.send(:remove_const, :BootFootprintSample) if Object.const_defined?(:BootFootprintSample, false)
    end
  end
end
