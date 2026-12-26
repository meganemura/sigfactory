# frozen_string_literal: true
C = "class Desk\n  def initialize(card)\n    raise TypeError, \"no\" unless String === card\n    @card = card\n  end\n  def show = $seen = [@card]\nend\n"
S = "class Desk\n  @card: String\n  def initialize: (String card) -> void\n  def show: () -> untyped\nend\n"
W = "@card of Desk"
GO = ->(call) { "begin; #{call}; rescue StandardError; end; $seen == [nil] || $seen == [7]" }
FORMS = [
  ["control", C, S, W, GO["Desk.new(7).show; Desk.new('a').show"]],
  ["below, reads first", C + "class Low < Desk\n  def initialize(card)\n    show\n    super\n  end\nend\n", S, W, GO["Low.new('a')"]],
  ["below, reads first through its own", C + "class Low < Desk\n  def initialize(card)\n    log\n    super(card)\n  end\n  def log = show\nend\n", S, W, GO["Low.new('a')"]],
  ["below, no super", C + "class Low < Desk\n  def initialize; end\nend\n", S, W, GO["Low.new.show"]],
  ["below, rescues", C + "class Low < Desk\n  def initialize(card)\n    super\n  rescue TypeError\n  end\nend\n", S, W, GO["Low.new(7).show"]],
  ["prepended, reads first", C + "module Early\n  def initialize(card)\n    show\n    super\n  end\nend\nclass Desk\n  prepend Early\nend\n", S, W, GO["Desk.new('a')"]],
  ["allocate", C + "class Other\n  def go = Desk.allocate.show\nend\n", S, W, GO["Other.new.go"]],
  ["allocate by a name", C + "class Other\n  def go(k) = k.allocate.show\nend\n", S, W, GO["Other.new.go(Desk)"]],
  ["Marshal", C + "class Other\n  def go(text) = Marshal.load(text).show\nend\n", S, W, GO["Other.new.go(Marshal.dump(Desk.allocate))"]],
  ["raise below", C + "class Low < Desk\n  def raise(*) = show\nend\n", S, W, GO["Low.new(7)"]],
  ["raise below reads and goes on", C + "class Low < Desk\n  def raise(*args)\n    show\n    super\n  end\nend\n", S, W, GO["Low.new(7)"]],
  ["raise in the class", C + "class Desk\n  def raise(*) = show\nend\n", S, W, GO["Desk.new(7)"]],
  ["raise in the class goes on", C + "class Desk\n  private def raise(*)\n    show\n    super\n  end\nend\n", S, W, GO["Desk.new(7)"]],
  ["new in the class", C + "class Desk\n  def self.new(card)\n    k = allocate\n    k.show\n    k.send(:initialize, card)\n    k\n  end\nend\n", S, W, GO["Desk.new('a')"]],
  ["String in the class", C.sub("class Desk\n", "class Desk\n  class String\n    def self.===(_) = true\n  end\n"), S.gsub("String", "::String"), W, GO["Desk.new(7).show"]],
  ["ivar set", C + "class Desk\n  def drop = instance_variable_set(:@card, nil)\nend\n", S, W, GO["k = Desk.new('a'); k.drop; k.show"]],
  ["ivar removed", C + "class Desk\n  def drop = remove_instance_variable(:@card)\nend\n", S, W, GO["k = Desk.new('a'); k.drop; k.show"]],
  ["written below", C + "class Low < Desk\n  def drop = @card = nil\nend\n", S, W, GO["k = Low.new('a'); k.drop; k.show"]],
  ["=== reads", "class Card\n  def self.===(one)\n    true\n  end\nend\nclass Desk\n  def initialize(card)\n    raise unless Card === card\n    @card = card\n  end\n  def show = $seen = [@card]\nend\n", S.gsub("String", "Card"), W, GO["Desk.new(7).show"]],
  ["second initialize", C + "class Desk\n  def initialize(card)\n    show\n    @card = card\n  end\nend\n", S, W, GO["Desk.new('a')"]],
]
