# frozen_string_literal: true

require "open3"

# The same bit order is used for input sets and returned values.
domain = [nil, false, true, :item]
sets = (1..15).map { |mask| domain.select.with_index { |_, i| mask[i] == 1 } }
proof = File.read(File.join(__dir__, "Demand.lean")) + <<~LEAN
  open Demand
  def encode (vs : List V) : Nat :=
    [V.nilV, .falseV, .trueV, .other].foldr
      (fun v n => 2 * n + (if vs.contains v then 1 else 0)) 0
  def sets : List Plan :=
    ((List.range 15).map fun i => Plan.leaf
      ([V.nilV, .falseV, .trueV, .other].zipIdx.filterMap fun (v, j) =>
        if (i+1).testBit j then some v else none))
  #eval show IO Unit from do
    for left in [true, false] do
      for outer in [true, false] do
        for inner in [true, false] do
          for a in sets do
            for b in sets do
              let answers := sets.map fun c =>
                let p := if left then Plan.branch outer (.branch inner a b) c
                         else Plan.branch outer a (.branch inner b c)
                toString (encode (possible p))
              IO.println (String.intercalate "," answers)
LEAN
log, status = Open3.capture2e("lean", "--stdin", stdin_data: proof, chdir: File.expand_path("../../lean", __dir__))
abort log unless status.success?
predictions = log.split(/[\n,]/).map { |n| Integer(n) }
abort "Wrong number of predictions" unless predictions.size == 27_000

count = 0
runs = 0
boolean = 0
recovered = 0
%i[left right].product(%w[&& ||], %w[&& ||]).each do |shape, outer, inner|
  expr = shape == :left ? "(a #{inner} b) #{outer} c" : "a #{outer} (b #{inner} c)"
  shop = Class.new
  shop.class_eval("def decide(a,b,c) = #{expr}")
  receiver = shop.new
  sets.product(sets, sets).each do |a, b, c|
    mask = 0
    a.product(b, c).each do |args|
      mask |= 1 << domain.index(receiver.decide(*args))
      runs += 1
    end
    abort "Mismatch for #{expr} on #{[a, b, c].inspect}" unless predictions.fetch(count) == mask
    count += 1
    next unless (mask & 9).zero?

    boolean += 1
    # Compare with checking the same leaf obligations even on skipped paths.
    excludes = ->(op, vs) { !vs.include?(op == "&&" ? nil : :item) }
    if shape == :left
      left_ok = (outer != inner || excludes.call(inner, a)) && excludes.call(outer, b)
    else
      left_ok = excludes.call(outer, a) && excludes.call(inner, b)
    end
    recovered += 1 unless left_ok && (c - [true, false]).empty?
  end
end
puts "#{count} plans, #{runs} executions, #{boolean} Boolean plans, #{recovered} recovered"

# Tie the first and last positions to one local. Independent bounds
# may then include results that no consistent assignment can produce.
safe = lost = seen = 0
%i[left right].product(%w[&& ||], %w[&& ||]).each_with_index do |(shape, outer, inner), i|
  expr = shape == :left ? "(x #{inner} b) #{outer} x" : "x #{outer} (b #{inner} x)"
  shop = Class.new
  shop.class_eval("def decide(x,b) = #{expr}")
  receiver = shop.new
  sets.each_with_index do |x, j|
    sets.each_with_index do |b, k|
      bound = predictions.fetch(((i * 15 + j) * 15 + k) * 15 + j)
      mask = x.product(b).reduce(0) { |m, args| m | (1 << domain.index(receiver.decide(*args))) }
      abort "Bound missed a result" unless (mask & bound) == mask
      split = x.reduce(0) do |m, value|
        singleton = (1 << domain.index(value)) - 1
        m | predictions.fetch(((i * 15 + singleton) * 15 + k) * 15 + singleton)
      end
      abort "Splitting a stable read lost precision" unless split == mask
      seen += 1
      next unless (mask & 9).zero?

      safe += 1
      lost += 1 unless (bound & 9).zero?
    end
  end
end
puts "#{seen} repeated reads, #{safe} Boolean plans, #{lost} lost to independent bounds"
abort "Unexpected counts" unless [count, runs, boolean, recovered, seen, safe, lost] ==
                                 [27_000, 262_144, 3384, 1872, 1800, 264, 4]
