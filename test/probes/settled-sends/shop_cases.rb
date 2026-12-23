# frozen_string_literal: true

# A send whose name a parameter gives calls the names that every caller of its
# method writes, and no other. Each crate has a private method that a call on
# self gives an Integer, and one more way for a send to reach it with a Symbol.
# The first is the control, which keeps its type.
crate = ->(name, code, more = "") { "class #{name}\n  def one = held_#{name.downcase}(1)\n\n  #{code}\n\n  private\n\n  def held_#{name.downcase}(item) = @kept = item\nend\n#{more}" }
send_to = ->(name, word = "relay_#{name.downcase}") { "def #{word}(target) = send(target, :odd)" }
APP = lambda do |name, code, more = "", files = {}|
  { "app/models/#{name.downcase}.rb" => crate.(name, code, more) }.merge(files)
end
SHOP = {
  "control" => APP.("Kept", send_to.("Kept"), "class KeptUser\n  def go = Kept.new.relay_kept(:size)\nend\n"),
  "string" => APP.("Grown", send_to.("Grown"), "class GrownUser\n  def go\n    word = +\"held\"\n    word << \"_grown\"\n    Grown.new.relay_grown(word)\n  end\nend\n"),
  "computed" => APP.("Made", send_to.("Made"), "class MadeUser\n  def go = Made.new.relay_made([:held, :made].join(\"_\").to_sym)\nend\n"),
  "written" => APP.("Wrote", "def relay_wrote(target)\n    target = [:held, :wrote].join(\"_\")\n    send(target, :odd)\n  end", "class WroteUser\n  def go = Wrote.new.relay_wrote(:size)\nend\n"),
  "send" => APP.("Sent", send_to.("Sent"), "class SentUser\n  def go = Sent.new.relay_sent(:size)\n  def by(name, value) = Sent.new.public_send(name, value)\n  def run = by([:relay, :sent].join(\"_\"), [:held, :sent].join(\"_\"))\nend\n"),
  "method" => APP.("Object1", send_to.("Object1"), "class Object1User\n  def go = Object1.new.relay_object1(:size)\n  def by(name) = Object1.new.method(name)\n  def run = by([:relay, :object1].join(\"_\")).call([:held, :object1].join(\"_\"))\nend\n"),
  "handed" => APP.("Passed", send_to.("Passed"), "class PassedUser\n  def go = Passed.new.relay_passed(:size)\n  def by(object, call) = object.method(call)\n  def run = by(Passed.new, :public_send).call([:relay, :passed].join(\"_\"), [:held, :passed].join(\"_\"))\nend\n"),
  "eval" => APP.("Ran", send_to.("Ran"), "class RanUser\n  def go = Ran.new.relay_ran(:size)\n  def by(code) = Ran.new.instance_eval(code)\n  def run = by([\"relay\", \"ran([:held, :ran].join('_'))\"].join(\"_\"))\nend\n"),
  "binding" => APP.("Bound", "def relay_bound(target)\n    change(-> {})\n    send(target, :odd)\n  end\n\n  def change(code) = code.binding.local_variable_set(:target, [:held, :bound].join(\"_\"))", "class BoundUser\n  def go = Bound.new.relay_bound(:size)\nend\n"),
  "again" => APP.("Twice", send_to.("Twice"), "class TwiceUser\n  def go = Twice.new.relay_twice(:size)\nend\nclass TwiceBelow < Twice\n  def relay_twice(target) = super([:held, :twice].join(\"_\"))\nend\n"),
  "script" => APP.("Script", send_to.("Script"), "class ScriptUser\n  def go = Script.new.relay_script(:size)\nend\n", "bin/crate" => "#!/usr/bin/env ruby\nScript.new.relay_script([:held, :script].join(\"_\"))\n"),
  "named" => APP.("Named", "def relay_named(other, target) = other.send(target, :odd)", "class NamedUser\n  def go = Named.new.relay_named([], :push)\nend\n", "bin/crate" => "#!/usr/bin/env ruby\nNamed.new.relay_named(Named.new, :held_named)\n"),
  "erb" => APP.("Page", "def relay_page(other, target) = other.send(target, :odd)", "class PageUser\n  def go = Page.new.relay_page([], :push)\nend\n", "app/views/pages/_crate.html.erb" => "<p><%= Page.new.relay_page(Page.new, :held_page) %></p>\n"),
  "literal_erb" => APP.("Plate", "", "", "app/views/pages/_plate.html.erb" => "<p><%= Plate.new.send(:held_plate, :odd) %></p>\n"),
  "code" => APP.("Coded", "def self.relay_coded(target)\n    class_eval \"def go\\n  \#{target}(:odd)\\nend\"\n  end\n  relay_coded :held_coded"),
  "code_control" => APP.("Filled", "def self.relay_filled(target)\n    class_eval \"def go\\n  \#{target}\\nend\"\n  end\n  relay_filled :to_s"),
  "public" => APP.("Shown", "", "", "bin/crate" => "#!/usr/bin/env ruby\nclass Shown\n  public(*[[:held, :shown].join(\"_\")])\nend\nShown.new.held_shown(:odd)\n"),
  "receiver" => APP.("Apart", "", "", "bin/crate" => "#!/usr/bin/env ruby\n# held_apart\nArray.new.held_apart(:odd) rescue nil\n"),
  "parens" => APP.("Inner", "", "", "bin/crate" => "#!/usr/bin/env ruby\nclass Inner\n  def two = (self).held_inner(:odd)\nend\n")
}.freeze
CASES = [
  ["SS1 every caller writes a name of another method", nil, "1", "Kept#held_kept"],
  ["SS2 a string that grows", nil, ":odd", "Grown#held_grown"],
  ["SS3 a computed name", nil, ":odd", "Made#held_made"],
  ["SS4 the parameter written again", nil, ":odd", "Wrote#held_wrote"],
  ["SS5 a caller by a computed send", nil, ":odd", "Sent#held_sent"],
  ["SS6 a caller by a method object", nil, ":odd", "Object1#held_object1"],
  ["SS7 a send handed on by its name", nil, ":odd", "Passed#held_passed"],
  ["SS8 a caller in a string", nil, ":odd", "Ran#held_ran"],
  ["SS9 a binding", nil, ":odd", "Bound#held_bound"],
  ["SS10 a super of a second def", nil, ":odd", "Twice#held_twice"],
  ["SS11 a caller in a script", nil, ":odd", "Script#held_script"],
  ["SS12 a script that writes the name", nil, ":odd", "Named#held_named"],
  ["SS13 a template that writes the name", nil, ":odd", "Page#held_page"],
  ["SS14 a send in a template", nil, ":odd", "Plate#held_plate"],
  ["SS15 a name in a string", nil, ":odd", "Coded#held_coded"],
  ["SS16 a string with another name in it", nil, "1", "Filled#held_filled"],
  ["SS17 a computed name made public in a script", nil, ":odd", "Shown#held_shown"],
  ["SS18 a call on another receiver and a comment in a script", nil, "1", "Apart#held_apart"],
  ["SS19 a call on self in parentheses", nil, ":odd", "Inner#held_inner"]
].freeze
