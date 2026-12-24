# frozen_string_literal: true

# A reader of Ruby's library that is read again in a def with a `retry`, and
# one whose second read only a writer of another URI gets.
SHAPE = ->(rows) { "require \"uri\"\nclass Q\n  def note(uri) = uri.host = nil\n  def get(tries = [])\n    uri = URI(\"http://a/b\")\n#{rows.gsub(/^/, "    ")}\n  end\nend\n" }
CASES = [
  ["RR1 a retry before both reads", SHAPE.("begin\n  tries << 1\n  raise ArgumentError if tries.size < 2\nrescue ArgumentError\n  retry\nend\nreturn \"\" unless uri.host\nuri.host"), "Q.new.get", "Q#get"],
  ["RR2 a retry around the second read", SHAPE.("return \"\" unless uri.host\nbegin\n  seen = uri.host\n  note(uri)\n  tries << 1\n  raise ArgumentError if tries.size < 2\n  seen\nrescue ArgumentError\n  retry\nend"), "Q.new.get", "Q#get"],
  ["RR3 a retry around the first read", SHAPE.("begin\n  return \"\" if uri.host.nil? && tries.empty?\n  tries << 1\n  note(uri) if tries.size > 1\n  raise ArgumentError if tries.size < 2\nrescue ArgumentError\n  retry\nend\nuri.host"), "Q.new.get", "Q#get"],
  ["RR4 a retry in a rescue of a rescue", SHAPE.("return \"\" unless uri.host\nbegin\n  seen = uri.host\n  raise KeyError\nrescue KeyError\n  begin\n    note(uri)\n    tries << 1\n    raise ArgumentError if tries.size < 2\n    seen = uri.host\n  rescue ArgumentError\n    retry\n  end\nend\nseen"), "Q.new.get", "Q#get"],
  ["RR5 a read that a writer gets", SHAPE.("return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\nother.fragment = uri.host\nother.to_s"), "Q.new.get", "Q#get"],
  ["RR6 what the writer got, read back", SHAPE.("return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\nother.fragment = uri.host\nother.fragment"), "Q.new.get", "Q#get"],
  ["RR7 the value of the write", SHAPE.("return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\nother.fragment = uri.host"), "Q.new.get", "Q#get"],
  ["RR8 a write in a condition", SHAPE.("return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\n(other.fragment = uri.host) ? 1 : nil"), "Q.new.get", "Q#get"],
  ["RR9 a write kept in a block's value", SHAPE.("return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\n[1].map { other.fragment = uri.host }.first"), "Q.new.get", "Q#get"]
].freeze
