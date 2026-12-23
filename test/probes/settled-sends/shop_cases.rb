# frozen_string_literal: true

# A send whose name a parameter gives calls the names that every caller of its
# method writes, and no other. Each crate has a private method that a call on
# self gives an Integer, and one more way for a send to reach it with a Symbol.
# Each form here settles its names, or says them, so one copy serves them all.
# A send that is not settled opens every private method of the copy and would
# hide the rest: test/settled_sends_test.rb has those forms.
# SS1, SS6, and SS6 are the controls, which keep their type.
crate = ->(name, code, more = "") { "class #{name}\n  def one = held_#{name.downcase}(1)\n\n  #{code}\n\n  private\n\n  def held_#{name.downcase}(item) = @kept = item\nend\n#{more}" }
send_to = ->(name, word = "relay_#{name.downcase}") { "def #{word}(target) = send(target, :odd)" }
APP = lambda do |name, code, more = "", files = {}|
  { "app/models/#{name.downcase}.rb" => crate.(name, code, more) }.merge(files)
end
FORMS = {
  "control" => APP.("Kept", send_to.("Kept"), "class KeptUser\n  def go = Kept.new.relay_kept(:size)\nend\n"),
  "named" => APP.("Named", "def relay_named(other, target) = other.send(target, :odd)", "class NamedUser\n  def go = Named.new.relay_named([], :push)\nend\n", "bin/crate_named" => "#!/usr/bin/env ruby\nNamed.new.relay_named(Named.new, :held_named)\n"),
  "erb" => APP.("Page", "def relay_page(other, target) = other.send(target, :odd)", "class PageUser\n  def go = Page.new.relay_page([], :push)\nend\n", "app/views/pages/_crate.html.erb" => "<p><%= Page.new.relay_page(Page.new, :held_page) %></p>\n"),
  "literal_erb" => APP.("Plate", "", "", "app/views/pages/_plate.html.erb" => "<p><%= Plate.new.send(:held_plate, :odd) %></p>\n"),
  "public" => APP.("Shown", "", "", "bin/crate_public" => "#!/usr/bin/env ruby\nclass Shown\n  public(*[[:held, :shown].join(\"_\")])\nend\nShown.new.held_shown(:odd)\n"),
  "receiver" => APP.("Apart", "", "", "bin/crate_receiver" => "#!/usr/bin/env ruby\n# held_apart\nArray.new.held_apart(:odd) rescue nil\n"),
  "parens" => APP.("Inner", "", "", "bin/crate_parens" => "#!/usr/bin/env ruby\nclass Inner\n  def two = (self).held_inner(:odd)\nend\n")
}.freeze
# The shop's vendored library mixes modules of its own into Rails, whose
# other methods no text of the app shows, so this copy goes without that.
TRACKING = File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__)).lines.grep_v(/on_load\(:action_mailer\)/).join
SHOP = { "write" => FORMS.values.reduce({ "vendor/tracking/tracking.rb" => TRACKING }, :merge) }.freeze
CASES = [
  ["SS1 every caller writes a name of another method", nil, "1", "Kept#held_kept"],
  ["SS2 a script that writes the name", nil, ":odd", "Named#held_named"],
  ["SS3 a template that writes the name", nil, ":odd", "Page#held_page"],
  ["SS4 a send in a template", nil, ":odd", "Plate#held_plate"],
  ["SS5 a computed name made public in a script", nil, ":odd", "Shown#held_shown"],
  ["SS6 a call on another receiver and a comment in a script", nil, "1", "Apart#held_apart"],
  ["SS7 a call on self in parentheses", nil, ":odd", "Inner#held_inner"]
].freeze
