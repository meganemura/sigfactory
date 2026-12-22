# frozen_string_literal: true

# Run ruby PATH and bundle exec bin/probe -j 1 PATH, then repeat both
# with SIGFACTORY_ITERATOR=control. Only the lexical activation changes.
variant = ENV.fetch("SIGFACTORY_ITERATOR", "refined")
raise ArgumentError, variant unless %w[refined control].include?(variant)
source = <<~RB
  class Box
    def title = "ok"
    def label = title
  end
  module Projection
    refine Hash do
      def to_h
        return super unless block_given?
        [yield(:define_method, 1)].to_h
      end
    end
  end
  class Helper
    #{variant == "refined" ? "using Projection" : ""}
    def install = swap({to_s: 1})
    def swap(names)
      kept = names.to_h { |key, _| [key, Module.instance_method(key)] }
      kept.each { |key, original| original.bind_call(Box, :title) { 1 } if key == :define_method }
    end
  end
RB
SHOP = { "write" => { "app/models/box.rb" => source } }.freeze
expected = variant == "refined" ? 1 : "ok"
CASES = [[variant, nil, expected.inspect, "Box#label"]].freeze
if $PROGRAM_NAME == __FILE__
  eval(source)
  raise unless Box.new.label == "ok"
  keys = []
  observer = TracePoint.new(:call, :return) do |event|
    keys << event.binding.local_variable_get(:names).dup if event.method_id == :swap && event.defined_class == Helper
  end
  observer.enable { Helper.new.install }
  raise unless keys == [{to_s: 1}, {to_s: 1}]
  p Box.new.label
  raise unless Box.new.label == expected
end
