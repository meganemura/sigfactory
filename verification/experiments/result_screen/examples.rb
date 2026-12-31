# frozen_string_literal: true

require_relative "screen"

known = { "tag" => "lit", "ty" => "int" }
unknown = { "tag" => "lit", "ty" => "unknown" }
empty = { "tag" => "seq", "exprs" => [] }
raise unless Screen.viable?(empty)

[known, unknown].repeated_permutation(2) do |first, last|
  seq = { "tag" => "seq", "exprs" => [first, last] }
  branch = { "tag" => "branch", "cond" => unknown, "then" => first, "else" => last }
  raise unless Screen.viable?(seq) == (last == known)
  raise unless Screen.viable?(branch) == (first == known && last == known)
end

[nil, known].product([[], [known]], [nil, known]).each do |recv, args, blk|
  call = { "tag" => "call", "name" => "price", "recv" => recv, "args" => args, "blk" => blk }
  raise unless Screen.viable?(call) == (recv.nil? && args.empty? && blk.nil?)
end

# A synthetic class body and a namesake in another class must not
# authorize the unknown price on Shop.
methods = [{ "name" => "__body__", "body" => known }, { "name" => "price", "body" => unknown }]
owners = [{ "name" => "Shop", "methods" => methods },
          { "name" => "Store", "methods" => [{ "name" => "price", "body" => known }] }]
queries = [{ "klass" => "Shop", "canon" => "Shop", "method" => "price" },
           { "klass" => "Alias", "canon" => "Store", "method" => "price" }]
plan = { "program" => { "classes" => owners }, "queries" => queries }
raise unless Screen.candidates(plan) == Set[["Alias", "price"]]
puts "passed"
