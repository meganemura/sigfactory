# A call with no receiver in a block, in a class that has a method of the
# name: the checker reads it on the class around, and instance_eval,
# class_eval, or define_singleton_method runs it on another object, whose
# method takes the 5. The controls pass "a" alone.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/plain/case1.rb" => "class Cart1\n  def self.show = loud1(\"a\")\n  def self.loud1(text)\n        text.to_s + text.upcase\n  end\nend\n",
    "lib/plain/case26.rb" => "class Cart26\n  def self.show = loud26(\"a\")\n  def self.loud26(text)\n        text.to_s + text.upcase\n  end\nend\nclass Other26\n  def self.go(k) = k.class_eval { loud26(5) }\n  def self.loud26(x) = x\nend\n",
    "lib/plain/case31.rb" => "class Cart31\n  def self.show = loud31(\"a\")\n  def self.loud31(text)\n        text.to_s + text.upcase\n  end\nend\nclass Other31\n  def self.go(k) = nil\n  def self.loud31(x) = x\n  def self.make(k)\n    body = -> { loud31(5) }\n    k.instance_exec(&body)\n  end\nend\n",
    "lib/plain/case32.rb" => "class Cart32\n  def self.show = loud32(\"a\")\n  def self.loud32(text)\n        text.to_s + text.upcase\n  end\nend\nclass Other32\n  def self.go(k) = k.define_singleton_method(:shout32) { loud32(5) }\n  def self.loud32(x) = x\nend\n",
    "lib/plain/case35.rb" => "module Loud35\n  def loud35(x) = super(5)\nend\nclass Cart35\n  class << self\n    prepend Loud35\n  end\n  def self.show = loud35(\"a\")\n  def self.loud35(text)\n        text.to_s + text.upcase\n  end\nend\n",
    "lib/plain/case38.rb" => "module Loud38\n  def go = loud38(5)\n  def loud38(x) = x\nend\nclass Cart38\n  extend Loud38\n  def self.show = loud38(\"a\")\n  def self.loud38(text)\n        text.to_s + text.upcase\n  end\nend\n",
    "lib/plain/case39.rb" => "class Cart39\n  def self.show = loud39(\"a\")\n  def self.loud39(text)\n        text.to_s + text.upcase\n  end\nend\nclass Other39\n  def self.go(k) = k.class_eval { def self.shout39 = loud39(5) }\n  def self.loud39(x) = x\nend\n",
    "lib/plain/case60.rb" => "class Cart60\n  def show = loud60(\"a\")\n  def loud60(text) = text.upcase\nend\nclass Other60\n  def go(k) = k.instance_eval { loud60(5) }\n  def loud60(x) = x\nend\n",
    "lib/plain/case61.rb" => "class Cart61\n  def show = loud61(\"a\")\n  def loud61(text) = text.upcase\nend\nclass Other61\n  def go(k) = [1].map { loud61(5) }\n  def loud61(x) = x\nend\n"
  }
}.freeze
CASES = [
  ["control, no block", nil, "\"a\"", "Cart1#self.loud1(text)"],
  ["class_eval beside a method of the name", nil, "5", "Cart26#self.loud26(text)"],
  ["a lambda", nil, "5", "Cart31#self.loud31(text)"],
  ["define_singleton_method", nil, "5", "Cart32#self.loud32(text)"],
  ["a module prepended to the singleton class", nil, "5", "Cart35#self.loud35(text)"],
  ["a module it extends calls it", nil, "5", "Cart38#self.loud38(text)"],
  ["a def in class_eval", nil, "5", "Cart39#self.loud39(text)"],
  ["instance_eval beside an instance method of the name", nil, "5", "Cart60#loud60(text)"],
  ["control, an iterator runs its block on the same self", nil, "\"a\"", "Cart61#loud61(text)"]
].freeze
