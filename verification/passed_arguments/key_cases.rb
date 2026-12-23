# frozen_string_literal: true
# Which part gives the wrong type of a key: the literal, the checker, or a second local.
bb = ->(body) { "class Box\n  def one(k = :label)\n#{body.gsub(/^(?=.)/, "    ")}\n  end\n\n  private\n\n  def stow(label: 1, **) = label\n  def held(item) = item\nend\n" }
D = "n = 1\n2.times { n = :s }\n"
CASES = [["computed key, no doubt", bb["stow(label: 1, k => :s)"], "Box.new.one", "Box#stow"],
         ["computed key, doubted line", bb["#{D}stow(label: 1, k => :s)"], "Box.new.one", "Box#stow"],
         ["parts, no doubt", bb["stow(label: 1, \"la\#{\"bel\"}\": :s)"], "Box.new.one", "Box#stow"],
         ["shorthand, no doubt", bb["label = :s\nstow(label: 1, label:)"], "Box.new.one", "Box#stow"],
         ["twice, no doubt", bb["stow(label: 1, label: :s)"], "Box.new.one", "Box#stow"],
         ["second local, own line", bb["#{D}m = n\nstow(label: m)"], "Box.new.one", "Box#stow"],
         ["second local, a place", bb["#{D}m = n\nheld(m)"], "Box.new.one", "Box#held"],
         ["shorthand, own line", bb["#{D}label = n\nstow(label:)"], "Box.new.one", "Box#stow"],
         ["shorthand twice, own line", bb["#{D}label = n\nstow(label: 1, label:)"], "Box.new.one", "Box#stow"],
         ["the doubted local", bb["#{D}stow(label: n)"], "Box.new.one", "Box#stow"]].freeze
