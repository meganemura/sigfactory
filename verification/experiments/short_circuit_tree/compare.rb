# frozen_string_literal: true

require "open3"
require_relative "../../../lib/sigfactory/core/translator"

atoms = { "b" => ".var 0", "x" => ".var 1", "true" => ".lit (some true)",
          "false" => ".lit (some false)", "nil" => ".lit none" }
operators = { "&&" => "both", "||" => "either" }
inputs = [true, false].product([nil, true, false])
lean = File.read(File.join(__dir__, "Tree.lean")) + <<~LEAN
  open Shop.ShortCircuit
  def results (e : Expr) : String :=
    String.ofList ([true, false].flatMap fun b =>
      [none, some true, some false].map fun x =>
        let env : Env := fun i => if i == 0 then some b else x
        if truth env e then 'T' else if present env e then 'F' else 'N')
LEAN

rows = []
groups = Hash.new { |h, key| h[key] = Hash.new { |g, tag| g[tag] = [] } }
%w[left right].product(operators.keys, operators.keys, *([atoms.keys] * 3)).each do |shape, op, sub, a, b, c|
  ruby = shape == "left" ? "(#{a} #{sub} #{b}) #{op} #{c}" : "#{a} #{op} (#{b} #{sub} #{c})"
  src = "class Shop; def decide(b,x) = #{ruby}; end"
  program = Sigfactory::Semantics::Translator.new.translate(src)
  abort "Unexpected havoc for #{ruby}" unless program.havocs.empty?
  scope = Module.new
  scope.module_eval(src)
  receiver = scope.const_get(:Shop).new
  actual = inputs.map { |args| { true => "T", false => "F", nil => "N" }.fetch(receiver.decide(*args)) }.join
  x, y, z = [a, b, c].map { |key| "(#{atoms.fetch(key)})" }
  outer, inner = [op, sub].map { |key| ".#{operators.fetch(key)}" }
  expr = shape == "left" ? "(#{outer} (#{inner} #{x} #{y}) #{z})" : "(#{outer} #{x} (#{inner} #{y} #{z}))"
  rows << [ruby, expr, actual]
  # Each key keeps the program as well as the selected source facts.
  bindings = [a, b, c].map { |s| %w[b x].include?(s) ? s : nil }
  [[], [op, sub], [op, sub, bindings], [op, sub, bindings, a], [op, sub, bindings, a, b]].each_with_index do |facts, i|
    groups[[shape, i]][[program, *facts]] << actual.include?("N")
  end
end

rows.each_slice(50) do |batch|
  lean << "#eval IO.println (String.intercalate \",\" (([" + batch.map { |row| row[1] }.join(", ") + "] : List Expr).map results))\n"
end
log, status = Open3.capture2e("lean", "--stdin", stdin_data: lean, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
answers = log.lines.flat_map { |line| line.strip.split(",") }
abort "Unexpected number of results" unless answers.size == rows.size
rows.zip(answers).each do |(ruby, _, actual), answer|
  abort "#{ruby} Ruby #{actual}, Lean #{answer}" unless actual == answer
end
puts "#{rows.size} expressions, #{rows.size * inputs.size} results agree"
groups.each do |(shape, level), partitions|
  mixed = partitions.values.select { |values| values.uniq.size > 1 }.sum(&:size)
  puts "#{shape} level #{level}, #{partitions.size} groups, #{mixed} methods in mixed groups"
  abort "Lost a distinction" if level == 4 && mixed.positive?
end
