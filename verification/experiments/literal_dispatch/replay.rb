# frozen_string_literal: true

require_relative "measure"

def plan_for(source)
  gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
  translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma)
  program = translator.translate_files([source])
  Sigfactory::Semantics::IvarChecker.new.build_result_plan(program, hypotheses: gamma, translator: translator)
end

source = <<~'RUBY'
  class Basket
    def fruit = nil
  end
RUBY
plan = plan_for(source)
raise unless LiteralDispatch.candidates(plan).map(&:last) == [["nil"]]

# Supply a second reachable definition in the plan, independently of
# any earlier query filtering by the translator.
plan.fetch("reach")["Basket"] = %w[Basket Pears]
body = { "tag" => "lit", "ty" => "bool" }
method = { "name" => "fruit", "body" => body }
plan.fetch("program").fetch("classes") << { "name" => "Pears", "methods" => [method] }
raise unless LiteralDispatch.candidates(plan).map(&:last) == [%w[nil bool]]

body["ty"] = "unknown"
raise unless LiteralDispatch.candidates(plan).empty?

# A snapshot can go stale, violating table exactness. A subclass omitted
# from the snapshot can also put the selected owner outside reach.
shop = Module.new
shop.module_eval(source)
basket = shop.const_get(:Basket)
raise unless basket.new.fruit.nil?

child = Class.new(basket) { def fruit = false }
raise unless child.new.fruit == false

basket.define_method(:fruit) { 1 }
raise unless basket.new.fruit == 1

early = <<~'RUBY'
  class Basket
    def fruit(flag)
      "fruit#{return 1 if flag}"
    end
  end
RUBY
raise unless LiteralDispatch.candidates(plan_for(early)).empty?

other = Module.new
other.module_eval(early)
instance = other.const_get(:Basket).new
raise unless instance.fruit(true) == 1 && instance.fruit(false) == "fruit"

puts "literal, union, unknown, subclass, replacement and early return checked"
