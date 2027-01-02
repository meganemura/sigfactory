# frozen_string_literal: true

# `rows[3] = row` fills the places before it in a shorter list with nil, which
# the signature of Array#[]= does not say.
CASES = [
  ["past the end", "class Q\n  def run\n    rows = Array.new(1) { 1 }\n    rows[3] = 2\n    rows.map { _1 }\n  end\nend\n", "Q.new.run", "Q#run"],
  ["past the end, another name", "class Q\n  def run\n    rows = [1].map { _1 }\n    more = rows\n    more[3] = 2\n    rows[1]\n  end\nend\n", "Q.new.run", "Q#run"],
  ["past the end, a symbol with a question mark", "class Q\n  def run\n    rows = Array.new(1) { :big? }\n    rows[3] = :big?\n    rows.map { _1 }\n  end\nend\n", "Q.new.run", "Q#run"],
  ["a hash has no places", "class Q\n  def run\n    rows = [1].to_h { [_1, 1] }\n    rows[3] = 2\n    rows.values\n  end\nend\n", "Q.new.run", "Q#run"]
].freeze
