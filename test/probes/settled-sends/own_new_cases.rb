# frozen_string_literal: true

# A method of the class's own, under a name that Rails gives an action to or
# that compares, takes :new and runs it: `render(:new)` then builds a Card
# with no call of new that the checker reads.
CARD = <<~RUBY
  class Card
    def initialize(size) = @size = size
    def size = @size
    def self.small = Card.new(1)
  end
RUBY
OWN = ->(name, call) { "#{CARD}class Card\n  class << self\n    def #{name}(way) = public_send(way, :odd)\n    def odd = #{call}\n  end\nend\n" }
CASES = [
  *{ "render" => "render(:new)", "it" => "it(:new)", "==" => "self == :new", "!=" => "self != :new", "===" => "self === :new" }.map { |name, call| ["NW own #{name}", OWN.(name, call), "Card.odd.size", "Card#size"] },
  *%w[only action].map { |key| ["NW key #{key}", "#{CARD}class Card\n  def self.pick(#{key}:) = public_send(#{key}, :odd)\n  def self.odd = pick(#{key}: :new)\nend\n", "Card.odd.size", "Card#size"] },
  ["NW a list", "#{CARD}class Card\n  def self.===(ways) = ways.map { |way| public_send(way, :odd) }.first\n  def self.odd = self === [:new]\nend\n", "Card.odd.size", "Card#size"],
  ["NW a stored name", "#{CARD}class Card\n  def self.===(way) = @way = way\n  def self.odd = (self === :new; public_send(@way, :odd))\nend\n", "Card.odd.size", "Card#size"],
  ["NW a name handed to a block", "#{CARD}class Card\n  def self.===(way) = yield(way)\n  def self.odd = self.===(:new) { |way| public_send(way, :odd) }\nend\n", "Card.odd.size", "Card#size"],
  ["NW control: a send of an object's own", "#{CARD}class Card\n  attr_accessor :weight\n  def put(name, value) = public_send(name, value)\nend\n", "Card.small.tap { _1.put(:weight=, 2) }.size", "Card#size"],
  ["NW control: writers in a block", "#{CARD}class Card\n  attr_accessor :weight\n  def put(all) = all.each { |name, value| public_send(\"\#{name}=\", value) }\nend\n", "Card.small.tap { _1.put(weight: 2) }.size", "Card#size"]
].freeze
