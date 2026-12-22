require "sigfactory/literal_constants"
L = Sigfactory::LiteralConstants
{
  "control" => "",
  "define_method(:-)" => "class Integer\n  define_method(:-) { |o| :minus }\nend\n",
  "define_method(\"-\")" => "class Integer\n  define_method(\"-\") { |o| :minus }\nend\n",
  "alias_method :-, :minus" => "class Integer\n  def minus(o) = :minus\n  alias_method :-, :minus\nend\n",
  "send(:define_method, :-)" => "Integer.send(:define_method, :-) { |o| :minus }\n",
  "a method object for -" => "class Integer\n  def minus(o) = :minus\nend\nInteger.define_method(:-, Integer.instance_method(:minus))\n",
  "prepend of a module with def -" => "module Odd\n  def -(o) = :minus\nend\nInteger.prepend(Odd)\n",
  "freeze by a method object" => "class Array\n  def cold = 7\nend\nArray.define_method(:freeze, Array.instance_method(:cold))\n",
  "freeze by alias keyword" => "class Array\n  def cold = 7\n  alias freeze cold\nend\n",
  "freeze by a symbol array" => "class Array\n  def cold = 7\n  %i[freeze].each { |n| alias_method n, :cold }\nend\n",
  "freeze by a word array" => "class Array\n  def cold = 7\n  %w[freeze].each { |n| alias_method n, :cold }\nend\n",
}.each do |label, patch|
  r = L.types({ "lib/patch.rb" => patch, "app/models/other.rb" => "class Other\n  E = 2 - 1\n  LIST = [1].freeze\n  PLAIN = [1]\nend\n" }, [], [])
  puts "#{label}: #{%w[E LIST PLAIN].map { |n| "#{n}=#{r["Other::#{n}"] || "-"}" }.join(" ")}"
end
