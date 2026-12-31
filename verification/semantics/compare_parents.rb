# frozen_string_literal: true

require_relative "compare_derived"
require_relative "parent_inventory"

plans = []
["a.rb", "z.rb"].each do |file|
  texts = {
    "defs.rb" => "class Cart; def price; 3; end; end; module Shop; class Cart; def price; 7; end; end; end",
    file => "module Shop; class Basket < Cart; def price; :free; end; end; end"
  }
  t = Sigfactory::Semantics::Translator.new
  program = t.translate_files(texts.keys.sort.map { texts.fetch(_1) })
  b = Sigfactory::Semantics::LinePlanBuilder.new(texts)
  [[], [nil], ["Shop::Cart", "Cart"], ["Other"], ["Shop::Basket"], ["Cart"], ["Shop::Cart"]].each do |names|
    p, premises = ParentInventory.resolve(texts, program, { "Shop::Basket" => names })
    plan = b.build_result_plan(p, translator: t, hypotheses: premises)
    answers = plan.fetch("queries").zip(Sigfactory::PlanReader.run(plan)).to_h { |q, a| [q.fetch("klass"), a] }
    plans << plan
    unless [["Cart"], ["Shop::Cart"]].include?(names)
      raise "accepted unknown parent" unless premises.empty? && answers.values.compact.empty?
      next
    end
    raise "missing parent dependency" unless premises.one?
    raise "missed override" if answers.fetch(names.first)
    independent = names.first == "Cart" ? "Shop::Cart" : "Cart"
    raise "lost independent result" unless answers.fetch(independent) == "::Integer"
    missing = plan.merge("hypotheses" => [])
    raise "missing premise accepted" if Sigfactory::PlanReader.run(missing).any?
    plans << missing
  end
end
CompareDerived.compare("Direct parent assumptions", plans)
