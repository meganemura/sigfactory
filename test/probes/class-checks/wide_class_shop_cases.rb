# frozen_string_literal: true

# Classes that answer === in their own way: a time with a zone passes for
# Time and an error of the system for SystemCallError, by a method of theirs.
SHOP = {
  "write" => {
    "app/models/gate.rb" => "class Gate\n  def enter(row)\n    raise TypeError unless Time === row\n\n    row.to_s\n  end\n\n  def failed(row)\n    raise TypeError unless Errno::ENOENT === row\n\n    row.to_s\n  end\n\n  def ruby_time(row)\n    raise TypeError unless row.is_a?(Time)\n\n    row.to_s\n  end\nend\n"
  }
}.freeze
CASES = [
  ["CC Time takes a time with a zone", nil, "1", "Gate#enter(row!)"],
  ["CC an error of the system asks for its number", nil, "1", "Gate#failed(row!)"],
  ["CC a time with a zone says that it is a Time", nil, "1", "Gate#ruby_time(row!)"]
].freeze
