# frozen_string_literal: true

# Two reads of a reader of Ruby's library with a change of the object between them that only a
# `retry` or a loop brings there (rule G14 of the hand-off), and a read that a writer gets. In the
# form of bin/probe. A name that starts with "right" is a control.
shape = ->(name, rows, value = "Q.new.get", more = "") { [name, "require \"uri\"\nclass Q\n  def note(uri) = uri.host = nil\n#{more}  def get(tries = [])\n    uri = URI(\"http://a/b\")\n#{rows.gsub(/^(?=.)/, "    ")}\n  end\nend\n", value, "Q#get"] }
again = "raise ArgumentError if tries.size < 2"
CASES = [
  shape.("right, no change", "return \"\" unless uri.host\nuri.host"),
  shape.("right, a retry before", "begin\n  tries << 1\n  #{again}\nrescue ArgumentError\n  retry\nend\nreturn \"\" unless uri.host\nuri.host"),
  shape.("a retry of the whole def", "tries << 1\nreturn \"\" unless uri.host || tries.size > 1\nkept = uri.host\nnote(uri)\n#{again}\nkept\nrescue ArgumentError\n  uri = URI(\"http://a/b\").tap { note(_1) }\n  retry"),
  shape.("a change in the rescue", "return \"\" unless uri.host\nbegin\n  tries << 1\n  #{again}\n  uri.host\nrescue ArgumentError\n  note(uri)\n  retry\nend"),
  shape.("a change in the rescue, the read after", "return \"\" unless uri.host\nbegin\n  tries << 1\n  #{again}\nrescue ArgumentError\n  note(uri)\n  retry\nend\nuri.host"),
  shape.("a change before the raise, the read after", "return \"\" unless uri.host\nbegin\n  note(uri) if tries.any?\n  tries << 1\n  #{again}\nrescue ArgumentError\n  retry\nend\nuri.host"),
  shape.("the read in the rescue", "return \"\" unless uri.host\nkept = \"\"\nbegin\n  tries << 1\n  #{again}\n  kept\nrescue ArgumentError\n  kept = uri.host\n  note(uri)\n  retry if tries.size < 2 || !(kept.nil? || tries.push(1).size > 3)\nend\nkept"),
  shape.("the read in the rescue, two rounds", "return \"\" unless uri.host\nkept = \"\"\nbegin\n  tries << 1\n  raise ArgumentError if tries.size < 3\nrescue ArgumentError\n  kept = uri.host\n  note(uri)\n  retry\nend\nkept"),
  shape.("the read in an else", "return \"\" unless uri.host\nbegin\n  tries << 1\n  #{again}\nrescue ArgumentError\n  note(uri)\n  retry\nelse\n  uri.host\nend"),
  shape.("the read in an ensure", "return \"\" unless uri.host\nkept = \"\"\nbegin\n  tries << 1\n  #{again}\nrescue ArgumentError\n  note(uri)\n  retry\nensure\n  kept = uri.host\nend\nkept"),
  shape.("a retry in a block", "return \"\" unless uri.host\n[1].map do\n  tries << 1\n  kept = uri.host\n  note(uri)\n  #{again}\n  kept\nrescue ArgumentError\n  retry\nend.first"),
  shape.("a retry in an inner begin, a loop around", "kept = \"\"\n2.times do\n  next kept if uri.host.nil? && tries.empty?\n  begin\n    tries << 1\n    #{again}\n  rescue ArgumentError\n    retry\n  end\n  kept = uri.host\n  note(uri)\nend\nkept"),
  shape.("a retry in a method that the def calls", "return \"\" unless uri.host\ntwice(uri, tries)\nuri.host", "Q.new.get", "  def twice(uri, tries)\n    tries << 1\n    note(uri) if tries.size > 1\n    raise ArgumentError if tries.size < 2\n  rescue ArgumentError\n    retry\n  end\n"),
  shape.("redo", "return \"\" unless uri.host\n[1].map do\n  tries << 1\n  kept = uri.host\n  note(uri)\n  redo if tries.size < 2\n  kept\nend.first"),
  shape.("a while around", "return \"\" unless uri.host\nkept = \"\"\nwhile tries.size < 2\n  tries << 1\n  kept = uri.host\n  note(uri)\nend\nkept"),
  shape.("a read a writer gets, then its own", "return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\nother.path = uri.host\nother.path\nuri.host", "Q.new.get"),
  shape.("a read a writer gets, in a test", "return \"\" unless uri.host\nnote(uri)\nother = URI(\"http://c/d\")\nother.query = uri.host\nuri.host.nil? ? nil : 1"),
  shape.("a writer of a class below", "return \"\" unless uri.host\nnote(uri)\nother = Wire.build(host: \"c\")\nother.query = uri.host\nother.kept", "Q.new.get", "  class Wire < URI::HTTP\n    def kept = @kept\n    def query=(one)\n      @kept = [one]\n    end\n  end\n"),
  shape.("a writer whose own variable is read", "return \"\" unless uri.host\nnote(uri)\nother = Wire.build(host: \"c\")\nother.query = uri.host\nother.kept", "Q.new.get", "  class Wire < URI::HTTP\n    def kept = @query\n  end\n")
].freeze
