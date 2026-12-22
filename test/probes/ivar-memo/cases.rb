# [name, source, run-time expression]: the type written for Q#get must hold the value.
# A def that ends with `@x ||= value` gives the old value where it is truthy,
# else the value; it takes the variable's decided type without nil and false,
# joined with the value's. A write from outside the checked code (instance_variable_set
# or instance_eval in the expression) breaks the variable's own type too, and
# is not among them.
CASES = [
  ["IM1 plain memo", "class Q; def get = (@x ||= 1); end", "Q.new.get"],
  ["IM2 other write of another type", "class Q; def set = (@x = 'a'); def get = (@x ||= 1); end", "q = Q.new; q.set; q.get"],
  ["IM3 subclass writes", "class Q; def get = (@x ||= 1); end\nclass R < Q; def initialize = (@x = :s); end", "R.new.get"],
  ["IM4 attr_writer", "class Q; attr_writer :x; def get = (@x ||= 1); end", "q = Q.new; q.x = 'a'; q.get"],
  ["IM5 falsy value", "class Q; def get = (@x ||= nil); end", "Q.new.get"],
  ["IM6 mixin writes", "module M; def init = (@x = 'a'); end\nclass Q; include M; def get = (@x ||= 1); end", "q = Q.new; q.init; q.get"],
  ["IM7 reopened class writes", { "probe.rb" => "class Q; def get = (@x ||= 1); end\nrequire_relative 'more'", "more.rb" => "class Q; def set = (@x = 'a'); end" }, "q = Q.new; q.set; q.get"],
  ["IM8 computed send of a writer", "class Q; attr_writer :x; def get = (@x ||= 1); end", "q = Q.new; q.send(['x', '='].join, 'a'); q.get"],
  ["IM9 &&= then ||=", "class Q; def initialize = (@x = 2); def cut = (@x &&= 'a'); def get = (@x ||= 1); end", "q = Q.new; q.cut; q.get"],
  ["IM10 memo of a method result", "class Q; def calc = 3; def get = (@x ||= calc); end", "Q.new.get"],
  ["IM11 class-level memo", "class Q; def self.get = (@x ||= 1); def self.set = (@x = 'a'); end", "Q.set; Q.get", "Q.get"],
  ["IM12 define_method writer", "class Q; define_method(:set) { @x = 'a' }; def get = (@x ||= 1); end", "q = Q.new; q.set; q.get"],
  ["IM13 false kept by another write", "class Q; def off = (@x = false); def get = (@x ||= 'on'); end", "q = Q.new; q.off; q.get"],
  ["IM14 true kept by another write", "class Q; def on = (@x = true); def get = (@x ||= 'on'); end", "q = Q.new; q.on; q.get"],
  ["IM15 nil written later", "class Q; def reset = (@x = nil); def get = (@x ||= 'v'); end", "q = Q.new; q.get; q.reset; q.get"],
  ["IM16 rescue in the def", "class Q; def get\n  @x ||= Integer('z')\nrescue ArgumentError\n  'no'\nend\nend", "Q.new.get"],
  ["IM17 write in a block", "class Q; def set(a) = a.each { @x = _1 }; def get = (@x ||= 1); end", "q = Q.new; q.set(['s']); q.get"],
  ["IM18 instance_variable_set in the code", "class Q; def set = instance_variable_set(:@x, 'a'); def get = (@x ||= 1); end", "q = Q.new; q.set; q.get"],
  ["IM19 another memo after it on the line", "class Q; def get = (@x ||= 's'); def other = (@y ||= 1); end", "Q.new.get"],
  ["IM20 another memo before it on the line", "class Q; def other = (@y ||= 1); def get = (@x ||= 's'); end", "Q.new.get"],
  ["IM21 a class method of its name on the line", "class Q; def get = (@x ||= 's'); def self.get = (@x ||= 1); end", "Q.new.get"],
  ["IM22 another class on the line", "class P; def get = (@x ||= 1); end; class Q; def get = (@x ||= 's'); end", "Q.new.get"],
  ["IM23 two writes of it on the line", "class Q; def set = (@x = 1); def get = (@x ||= 's'); end", "q = Q.new; q.set; q.get"],
  ["IM24 a write in the memo's value", "class Q; def get = (@x ||= (@x = 1; 's')); end", "q = Q.new; q.get"],
  ["IM25 another write on the line of the memo", "class Q; def get\n@x ||= nil; end; def reset; @x = 1; end; end", "Q.new.get"]
].freeze

