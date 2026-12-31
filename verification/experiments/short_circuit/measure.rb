# frozen_string_literal: true

require "open3"
require_relative "../../../lib/sigfactory/core/translator"

# Only the fixed grammar below supplies source to Ruby and Lean.
operators = { "&&" => "andThen", "||" => "orElse_" }
atoms = { "b" => ".localVar 0", "x" => ".localVar 1", "true" => ".literal (some true)",
          "false" => ".literal (some false)", "nil" => ".literal none" }
inputs = [true, false].product([nil, true, false])
proof = File.read(File.join(__dir__, "ShortCircuit.lean")) + "\nopen ShortCircuit\n"
rows = operators.keys.product(operators.keys, atoms.keys, %w[b x]).map do |outer, inner, last, first|
  source = "class Shop; def decide(b,x) = #{first} #{outer} (x #{inner} #{last}); end"
  program = Sigfactory::Semantics::Translator.new.translate(source)
  abort "Unexpected havoc in #{source}" unless program.havocs.empty?

  shop = Module.new
  shop.module_eval(source)
  receiver = shop.const_get(:Shop).new
  expr = "(.#{operators.fetch(outer)} (#{atoms.fetch(first)}) " \
         "(.#{operators.fetch(inner)} (.localVar 1) (.leaf (#{atoms.fetch(last)}))))"
  values = inputs.map do |b, x|
    value = receiver.decide(b, x)
    env = "(fun i => if i == 0 then some #{b} else #{x.nil? ? 'none' : "some #{x}"})"
    proof << "example : check #{env} (compile #{expr}) = #{!value.nil?} := by decide\n"
    value
  end
  { program:, outer:, inner:, first:, last_read: (%w[b x].include?(last) ? last : nil), nullable: values.include?(nil) }
end

# Use the repository's pinned toolchain. A mismatch fails the corresponding example.
log, status = Open3.capture2e("lean", "--stdin", stdin_data: proof, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
puts "#{rows.size * inputs.size} Ruby and Lean results agree on nil."

def measure(rows, fields)
  groups = rows.group_by { |row| row.values_at(:program, *fields) }.values
  safe = groups.reject { |group| group.any? { |row| row.fetch(:nullable) } }.sum(&:size)
  nullable = groups.select { |group| group.all? { |row| row.fetch(:nullable) } }.sum(&:size)
  [groups.size, safe, nullable, rows.size - safe - nullable]
end

fields = %i[outer inner first last_read]
{ [] => [3, 0, 8, 32], fields.take(2) => [12, 4, 24, 12], fields => [32, 9, 31, 0] }.each do |extra, expected|
  result = measure(rows, extra)
  puts "#{[:program, *extra].join(' + ')} => #{result.inspect}"
  abort "Expected #{expected.inspect}" unless result == expected
end
fields.each do |field|
  abort "No mixed group without #{field}" if measure(rows, fields - [field]).last.zero?
end
