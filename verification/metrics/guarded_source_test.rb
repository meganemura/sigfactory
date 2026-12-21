# frozen_string_literal: true

require_relative "guarded_source"

child = "def read(x) = x || super"
before = 'def read(a) = "old"'
after = 'def read(b) = "fresh"'
pair = GuardedSource.method(:pair)
a, b = pair.call(child, before, after)
raise unless [a, b] == ["old", "fresh"].map { |s| ("\x01" + s).unpack1("H*").to_i(16) }
raise unless pair.call(child, before, before) == [a, a]
["x || super()", "x || super(x)", "x || super {}", "y || super",
 "x = nil; x || super", "x && super", "x || super rescue nil"].each do |expr|
  raise if pair.call("def read(x); #{expr}; end", before, after)
end
["def read(x = nil) = x || super", "def self.read(x) = x || super",
 "def read(x, &block) = x || super"].each do |text|
  raise if pair.call(text, before, after)
end
['def other(x) = "fresh"', 'def read(x) = "#{x}"', 'def read = "fresh"'].each do |text|
  raise if pair.call(child, before, text)
end

SelectorReplay.verify(["import GuardedSuper", "open Sigfactory.GuardedSuper",
                       "example := sourceDiff .nil_ #{a} #{b}",
                       "#guard diff id (lower .nil_ #{a}) (lower .nil_ #{b}) == some true",
                       "#guard diff id (lower .false_ #{a}) (lower .false_ #{a}) == some false"])
puts "2 pairs and 13 refusals passed"
