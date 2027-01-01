# frozen_string_literal: true

# The first candidate can supply the parameter type of the lambda.
def self.row(name, argument, signatures, method = "pick(f) = f.call(['s'])")
  files = {
    "probe.rb" => "require_relative 'picker'\nclass Q\n  def get = Picker.new.pick(#{argument})\nend\n",
    "picker.rb" => "class Picker\n  def #{method}\nend\n",
    "sig/picker.rbs" => "class Picker\n  def pick: #{signatures}\nend\n"
  }
  [name, files, "Q.new.get", "Q#get"]
end

FIRST = "(^(Array[Integer]) -> Integer) -> Integer"
SECOND = "(^(Array[String]) -> String) -> String"
READ = "->(list) { list.first }"
CASES = [
  row("lambda", READ, "#{FIRST} | #{SECOND}"),
  row("kernel lambda", "lambda { |list| list.first }", "#{FIRST} | #{SECOND}"),
  row("one signature", READ, SECOND),
  row("same result", READ, "(^(Array[Integer]) -> Integer) -> String | #{SECOND}", "pick(f) = f.call(['s']).to_s"),
  row("different arity", READ, "(Integer, Integer) -> Integer | #{SECOND}")
].freeze
