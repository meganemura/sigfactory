# frozen_string_literal: true

require_relative "../lean/selector_replay"

def replace_with(error, mode, other)
  case mode
  when :omit then raise error
  when :nil then raise error, cause: nil
  when :explicit then raise error, cause: other
  end
end

def guard(right, caught)
  raise caught
rescue ArgumentError
  raise if "x" == right
  :continued
end

def example(history, route, mode)
  caught = ArgumentError.new
  target = ArgumentError.new
  prior = IOError.new
  other = TypeError.new
  begin
    replace_with(target, history, prior) unless history == :fresh
  rescue ArgumentError
    raise unless $!.equal?(target)
  end
  right = Object.new
  right.define_singleton_method(:respond_to?) do |name|
    raise "unexpected query" unless name == :to_str
    replace_with(target, mode, other) if route == :probe
    route != :skip
  end
  right.define_singleton_method(:==) do |_|
    replace_with(target, mode, other) if route == :delegate
    route == :again
  end
  result = begin
    raise unless guard(right, caught) == :continued
    ".inr ()"
  rescue ArgumentError => e
    raise unless e.equal?(target) || e.equal?(caught)
    e.equal?(target) ? ".inl 1" : ".inl 0"
  end
  cause = [caught, target, prior, other, nil].index { |x| x.equal?(target.cause) } or raise
  "(#{result}, #{cause == 4 ? 'none' : "some #{cause}"})"
end

lines = ["import DirectCause", "open Sigfactory.DirectCause"]
routes = { probe: [".inl 1", ".inl 1"], delegate: [".inr true", ".inl 1"],
           skip: [".inr false", ".inl 1"], again: [".inr true", ".inr (.other 0)"],
           continue: [".inr true", ".inr .nil_"] }
changes = 0
[:fresh, :omit, :nil, :explicit].product(routes.keys).each do |history, route|
  old = history == :explicit ? "(some 2)" : "none"
  probe, reply = routes.fetch(route)
  rows = { omit: "none", nil: "(some none)", explicit: "(some (some 3))" }.map do |mode, term|
    observed = example(history, route, mode)
    lines << "#guard observe 0 1 #{old} (#{probe}) (#{reply}) #{term} == #{observed}"
    observed
  end
  changes += 1 if rows[0] != rows[1]
end
SelectorReplay.verify(lines)
puts "#{changes}/20 omission vs nil changes, 60 observations"
