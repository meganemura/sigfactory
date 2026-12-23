# An enumerator or a delegator of a name that the text computes may call new,
# also where the name stands under the key of an action.
BOX = "class Box\n  def initialize(item) = @item = item\n  def item = @item\nend\ndef go = Box.new(1)\nOPTIONS = { only: :new }.freeze\n"
CASES = [
  ["enum table", "#{BOX}def odd = Box.enum_for(OPTIONS[:only], :odd).each { nil }\n", "odd.item", "Box#item"],
  ["send table", "#{BOX}def odd = Box.public_send(OPTIONS[:only], :odd)\n", "odd.item", "Box#item"],
  ["enum literal", "#{BOX}def odd = Box.enum_for(:new, :odd).each { nil }\n", "odd.item", "Box#item"],
  ["enum local", "#{BOX}def odd\n  n = OPTIONS[:only]\n  Box.enum_for(n, :odd).each { nil }\nend\n", "odd.item", "Box#item"],
  ["enum param", "#{BOX}def odd(n) = Box.enum_for(n, :odd).each { nil }\n", "odd(:new).item", "Box#item"],
  ["enum fetch", "#{BOX}def odd = Box.enum_for(OPTIONS.fetch(:only), :odd).each { nil }\n", "odd.item", "Box#item"],
  ["method table", "#{BOX}def odd = Box.method(OPTIONS[:only]).call(:odd)\n", "odd.item", "Box#item"],
  ["map table", "#{BOX}def odd = [Box].map(&OPTIONS[:only]).first\n", "odd.item", "Box#item"],
  ["reduce table", "#{BOX}def odd = [Box, :odd].reduce(OPTIONS[:only])\n", "odd.item", "Box#item"],
  ["delegator table", "require \"forwardable\"\n#{BOX}class Desk\n  extend Forwardable\n  def held = Box\n  def_delegator :held, OPTIONS[:only], :make\nend\ndef odd = Desk.new.make(:odd)\n", "odd.item", "Box#item"],
].freeze
