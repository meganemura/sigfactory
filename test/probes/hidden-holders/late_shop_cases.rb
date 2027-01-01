# frozen_string_literal: true

# A string that runs after the boot gives each module to another class, in a
# copy of the shop where nothing else unsettles the types, as Alone shows. The
# booted app shows no such holder, and neither may what reads the bodies.
m = ->(mod, name) { "module #{mod}\n  def #{name} = title\nend\n" }
card = ->(name, mod, title = "1") { "class #{name}\n  include #{mod}\n  def title = #{title}\nend\n" }
SHOP = { "write" => {
  "app/models/concerns/alone.rb" => m.("Alone", "alone_told"), "app/models/alone_card.rb" => card.("AloneCard", "Alone"),
  "app/models/concerns/late.rb" => m.("Late", "late_told"), "app/models/late_card.rb" => card.("LateCard", "Late"),
  "app/models/concerns/twice.rb" => m.("Twice", "twice_told"), "app/models/twice_card.rb" => card.("TwiceCard", "Twice"), "app/models/twice_note.rb" => card.("TwiceNote", "Twice", "'n'"),
  "app/models/concerns/paged.rb" => m.("Paged", "paged_told"), "app/models/paged_card.rb" => card.("PagedCard", "Paged"),
  "app/views/orders/_paged.html.erb" => "<% Leaf.class_eval('include Paged') %>\n",
  "app/models/leaf.rb" => "class Leaf\n  def title = :late\n  def self.turn = class_eval('include Late')\n  def self.turn_twice = class_eval('include Twice')\nend\n"
} }
CASES = [["control", nil, "1", "Alone#alone_told"], ["late", nil, ":late", "Late#late_told"], ["two classes", nil, ":late", "Twice#twice_told"], ["template", nil, ":late", "Paged#paged_told"]]
