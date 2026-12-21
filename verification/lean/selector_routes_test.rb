# frozen_string_literal: true

require_relative "selector_replay"

lines = ["import SelectorRoutes", "open Sigfactory.SelectorRoutes",
         'def path : Sigfactory.SelectorBound.Path := ⟨none, some ["a","b"], [some (.body 1)]⟩']
names = %i[a b]
cases = [2, 3, nil].repeated_permutation(2).map.with_index do |pair, i|
  klass = Class.new do
    private def method_missing(name, *)
      return 4 if %i[a b].include?(name)
      super
    end
  end
  names.zip(pair).each { |name, id| klass.define_method(name) { id } if id }
  obj = klass.new
  observations = names.map { obj.public_send(_1) }
  lines << "def t#{i} : Table"
  names.zip(pair).each do |name, id|
    entries = id ? "[.body true #{id}]" : "[]"
    lines << %Q(  | "#{name}" => some ⟨#{entries}, [some (.body 4)]⟩)
  end
  lines << "  | _ => none"
  observations
end
cases.each_with_index do |a, i|
  cases.each_with_index do |b, j|
    lines << "#guard comparePath 1 path t#{i} t#{j} == #{a == b}"
  end
end
lines.concat(<<~LEAN.lines)
  #guard !comparePath 1 path t0 (fun _ => none)
  #guard !comparePath 1 path t8 (fun _ => some ⟨[], [none]⟩)
  #guard !comparePath 1 { path with lookup := [none] } t0 t0
  #guard !comparePath 1 { path with guard := none } t0 t0
  #guard !comparePath 1 { path with entry := some ["z"] } t0 t0
  #guard comparePath 1 { path with entry := some ["a"] } t0 t1
LEAN
SelectorReplay.verify(lines)
puts "#{cases.size**2} ordered pairs and six controls"
