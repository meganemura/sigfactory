q = ->(body, more = "") { "class Q\n  def initialize\n#{body}\n  end\n  def w = @x = \"s\"\n  def get = @x\n#{more}end\n" }
CASES = [
  ["when, control", q["    case 1\n    when Integer then @x = 1\n    end"], "Q.new.get", "Q@x"],
  ["in", q["    case [1]\n    in [Integer] then @x = 1\n    end"], "Q.new.get", "Q@x"],
  ["in, else", q["    case [1]\n    in [String] then 2\n    else @x = 1\n    end"], "Q.new.get", "Q@x"],
  ["the guard", q["    case [1]\n    in [a] if (@x = a) then 1\n    end"], "Q.new.get", "Q@x"],
  ["the matched", q["    (@x = 1) in Integer"], "Q.new.get", "Q@x"],
  ["a return in a branch", "class Q\n  def get\n    case [1]\n    in [Integer] then return 1\n    in [String] then nil\n    end\n    \"s\"\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a call in a branch", "class Q\n  def go\n    case [1]\n    in [Integer] then hold(1)\n    end\n  end\n  def two = hold(\"s\")\n  private def hold(a)\n    @z = a\n  end\nend\n", "q = Q.new; q.go; q.instance_variable_get(:@z)", "Q@z"],
  ["a list changed in a branch", "class Q\n  def get\n    l = [1]\n    case [1]\n    in [Integer] then l << \"s\"\n    end\n    l\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a local written in a branch", "class Q\n  def get\n    l = 1\n    case [1]\n    in [Integer] then l = \"s\"\n    end\n    l\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a local a pattern writes", "class Q\n  def get\n    l = 1\n    case [\"s\"]\n    in [l] then nil\n    end\n    l\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a throw in a branch", "class Q\n  def get\n    [1].each do |e|\n      case [e]\n      in [Integer] then return \"s\"\n      end\n    end\n    1\n  end\nend\n", "Q.new.get", "Q#get"],
  ["a short module name", "class Shed\n  module Keeps\n    def w = @x = \"s\"\n  end\nend\nclass Q < Shed\n  include Keeps\n  def initialize = @x = 1\n  def get = @x\nend\n", "q = Q.new; q.w; q.get", "Q@x"],
  ["the full module name, control", "class Shed\n  module Keeps\n    def w = @x = \"s\"\n  end\nend\nclass Q < Shed\n  include Shed::Keeps\n  def initialize = @x = 1\n  def get = @x\nend\n", "q = Q.new; q.w; q.get", "Q@x"],
  ["a short class name, new", "class Shed\n  class Lid\n    def v = \"s\"\n  end\nend\nclass Lid\n  def v = 1\nend\nclass Q < Shed\n  def get = Lid.new.v\nend\n", "Q.new.get", "Q#get"],
  ["a short name, a param", "class Shed\n  class Lid\n    def initialize(a) = @z = a\n    attr_reader :z\n  end\n  def go = Lid.new(1).z\nend\nclass Q < Shed\n  def get = Lid.new(\"s\").z\nend\n", "Q.new.get", "Shed::Lid@z"],
  ["a short superclass name", "class Shed\n  class Lid\n    def v = 1\n  end\nend\nclass Q < Shed\n  class Low < Lid\n    def v = \"s\"\n  end\n  def get = [Lid.new, Low.new].last.v\nend\n", "Q.new.get", "Q#get"],
  ["a reopen by a short name", "class Shed\n  class Lid\n    def initialize = @x = 1\n    def get = @x\n  end\nend\nclass Q < Shed\n  Lid.class_eval { def poke = @x = \"s\" }\nend\n", "l = Shed::Lid.new; l.poke; l.get", "Shed::Lid@x"],
  ["a constant by a short name", "class Shed\n  K = [1]\n  def get = K\nend\nclass Q < Shed\n  def add = K << \"s\"\nend\n", "Q.new.add; Shed.new.get", "Shed#get"],
  ["extend by a short name", "class Shed\n  module Keeps\n    def v = \"s\"\n  end\n  def v = 1\nend\nclass Q < Shed\n  def get = Shed.new.extend(Keeps).v\n  def two = Shed.new.v\nend\n", "Q.new.get", "Q#get"],
  ["prepend by a short name", "class Shed\n  module Keeps\n    def v = \"s\"\n  end\nend\nclass Q < Shed\n  prepend Keeps\n  def v = 1\n  def get = v\nend\n", "Q.new.get", "Q#get"]
].freeze
