# frozen_string_literal: true

# A send by a computed name that hands on nothing gives a parameter no value:
# an optional one takes its default, and a rest is empty. One that hands on a
# value stands in a shop of its own, since it may reach any public method. In
# the form of bin/probe.
# name => [the parameters, what the body gives, a call, what Ruby gives]
FORMS = {
  "a rest, read by its first" => ["*items", "items.first", "(1)", "nil"],
  "a rest, read by its last with a default" => ["*items", "items.last || :none", "(1)", ":none"],
  "a rest, each value" => ["*items", "items.each { |item| return item }", "(1)", "[]"],
  "a default of its own" => ["item = \"d\"", "item", "(1)", "\"d\""],
  "a default that a call gives" => ["item = Desk.pick", "item", "(1)", ":picked"],
  "a keyword with a default" => ["item: :d", "item", "(item: 1)", ":d"],
  "a rest of keywords" => ["**items", "items[:item]", "(item: 1)", "nil"],
  "a default that reads another" => ["item = 1, other = item", "other", "(1, \"o\")", "1"]
}.freeze
NAMES = ("a".."z").first(FORMS.size)
SHOP = {
  "write" => {
    "app/models/desk.rb" => "class Desk\n  def self.pick = :picked\n  def serve(box, way) = box.public_send(way)\n  def all(way) = [#{NAMES.map { |name| "serve(Crate#{name}.new, way)" }.join(", ")}]\nend\n"
  }.merge(NAMES.zip(FORMS.values).to_h do |name, (takes, body, call, _)|
    ["app/models/crate#{name}.rb", "class Crate#{name}\n  def go = held_#{name}#{call}\n  def held_#{name}(#{takes}) = #{body}\nend\n"]
  end)
}.freeze
CASES = NAMES.zip(FORMS).map { |name, (form, (*, value))| [form, nil, value, "Crate#{name}#held_#{name}"] }.freeze
