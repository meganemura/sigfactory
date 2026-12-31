# frozen_string_literal: true

require_relative "argument_inventory"
require_relative "compare_derived"

# A closed fixture with a separately stated caller coverage premise. The
# caller file supplies arguments only. No application plans are modified.
plans = []
["", "def reset; @count = dynamic; end"].each do |extra|
  source = "class Cart; def add(n); @count = n; end; #{extra}; end"
  ordinary = CompareDerived.plans_for(source).first
  raise "unexpected baseline" unless Sigfactory::PlanReader.run(ordinary) == [nil]
  plans << ordinary
  { "1" => "::Integer", '"x"' => "::String", ":x" => "::Symbol" }.each do |literal, expected|
    files = { "cart.rb" => source, "caller.rb" => "cart.add(#{literal})" }
    inventory = ArgumentInventory.scan(files, :add)
    premise = "H_all_callers_covered:add"
    result = ArgumentInventory.compare(files, :add, hypotheses: [premise])
    raise "missing site" unless result[:direct_write] == ["cart.rb", 1, "@count"]
    raise "unexpected type" unless result[:conditional] == expected
    specialized = CompareDerived.plans_for(source).first
    write = specialized.dig("program", "classes", 0, "methods", 0, "body", "exprs", 0)
    raise "unexpected write" unless write == {
      "tag" => "ivar_write", "name" => "@count", "rhs" => { "tag" => "lit", "ty" => "unknown" }
    }
    expression = inventory.fetch(:expressions).fetch(0)
    raise "unexpected argument" unless expression.fetch("tag") == "seq" && expression.fetch("exprs").one?
    rhs = expression.fetch("exprs").first
    raise "only literals" unless rhs.fetch("tag") == "lit"
    write["rhs"] = rhs
    answers = Sigfactory::PlanReader.run(specialized)
    raise "lost nil or ignored reset" unless answers == [extra.empty? ? "nil | #{expected}" : nil]
    puts JSON.generate(premise:, extra_write: !extra.empty?, literal:, answers:)
    plans << specialized
  end
end
CompareDerived.compare("Single direct write under caller coverage", plans)
