# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

def fixture(body, gamma)
  text = "class Shop\n  def pack(x, y) = #{body}\nend"
  scope = Module.new
  scope.module_eval(text)
  translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma)
  program = translator.translate_files([text])
  checker = Sigfactory::Semantics::IvarChecker.new
  plan = checker.build_result_plan(program, hypotheses: gamma, translator: translator)
  [plan, scope.const_get(:Shop).new]
end

def shape(value)
  case value
  when Hash then value.transform_values(&:class)
  when Array then value.map(&:class)
  else raise
  end
end

pairs = [
  ["[x, y]", "[y, x]", "array"],
  ["[x, x]", "[x, y]", "array"],
  ["{ x => 1, y => 2 }", "{ x => 1, x => 2 }", "hash"],
  ["{ fruit: x }", "{ price: x }", "hash"],
  ["{ fruit: x, price: y }", "{ fruit: y, price: x }", "hash"]
]
plans = []
expected = {}
comparisons = 0
values = [1, "pear", :fruit, nil]
[[], %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]].each do |gamma|
  # Splat is a control. Its plan ends in an extra unknown marker.
  plain, first_shop = fixture("[x, y]", gamma)
  splat, second_shop = fixture("[x, *y]", gamma)
  raise if plain == splat
  raise unless first_shop.pack(1, [2, 3]).size == 2 && second_shop.pack(1, [2, 3]).size == 3

  id = "splat-#{gamma.size}"
  plans << splat.merge("id" => id)
  expected[id] = nil
  pairs.each do |left, right, tag|
    a, first = fixture(left, gamma)
    b, second = fixture(right, gamma)
    raise unless a == b

    values.permutation(2) do |x, y|
      raise if shape(first.pack(x, y)) == shape(second.pack(x, y))

      comparisons += 1
    end
    id = plans.size.to_s
    plans << a.merge("id" => id)
    expected[id] = [tag]
  end
end

rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
rows.each do |row|
  pack = row.fetch("results").find { |r| r["klass"] == "Shop" && r["method"] == "pack" }
  raise unless pack.fetch("types") == expected.delete(row.fetch("id")) { raise }
end
raise unless expected.empty?
puts "#{pairs.size * 2} equal plan pairs, 2 splat controls, #{comparisons} distinct runtime shape pairs"
