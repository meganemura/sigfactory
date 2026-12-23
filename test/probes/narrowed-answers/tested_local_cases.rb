# frozen_string_literal: true

# A local whose write has no type is of the class that a test of it found,
# until something writes it again. In the form of bin/probe.
run = ->(body, given, go = "Q.new.run({ a: 'one', b: 2 })") { ["class Q\n  def run(h)\n    x = h[:a]\n#{body.gsub(/^/, "    ")}\n  end\nend\n", given ? go.sub("'one'", given) : go, "Q#run"] }
TEXT = "x.is_a?(String)"
CASES = [
  ["an arm (right)", *run.("#{TEXT} ? x : ''", nil)],
  ["after a return (right)", *run.("return '' unless #{TEXT}\nx", nil)],
  ["after a raise (right)", *run.("raise ArgumentError unless #{TEXT}\nx", nil)],
  ["a case (right)", *run.("case x\nwhen String then x\nwhen Integer then x\nend", "1")],
  ["one of two (right)", *run.("x if h[:b] && #{TEXT}", nil)],
  ["not (right)", *run.("!#{TEXT} ? '' : x", nil)],
  ["the other arm", *run.("#{TEXT} ? '' : x", "1")],
  ["either of two", *run.("x if h[:b] || #{TEXT}", "1")],
  ["written in the arm", *run.("if #{TEXT}\n  x = h[:b]\n  x\nend", nil)],
  ["written after the return", *run.("return '' unless #{TEXT}\nx = h[:b] if h[:b]\nx", nil)],
  ["written by the next statement", *run.("return '' unless #{TEXT}\nx = h ? h[:b] : 'a'\nx", nil)],
  ["written by a match after the return", *run.("return '' unless #{TEXT}\n/(?<x>q)/ =~ x\nx", nil)],
  ["written by a block called", *run.("change = -> { x = h[:b] }\nreturn '' unless #{TEXT}\nchange.call\nx", nil)],
  ["written by a block handed on", *run.("return '' unless #{TEXT}\n[1].each { x = h[:b] }\nx", nil)],
  ["written in a loop", *run.("return '' unless #{TEXT}\nwhile h[:b]\n  x = h.delete(:b)\nend\nx", nil)],
  ["written below, in a loop around the arm", *run.("got = nil\n2.times.each do\n  got = x if #{TEXT}\n  x = h[:b]\nend\ngot", nil)],
  ["written below, in a loop inside the arm", *run.("if #{TEXT}\n  got = nil\n  while h\n    got = x\n    x = h[:b]\n    h = h[:b] == got ? nil : h\n  end\n  got\nend", nil)],
  ["written below the read, and a retry", *run.("tries = 0\nreturn '' unless #{TEXT}\nbegin\n  tries += 1\n  got = x\n  x = h[:b]\n  raise 'again' if tries < 2\n  got\nrescue RuntimeError\n  retry\nend", nil)],
  ["written by an operator", *run.("if x.is_a?(Integer)\n  x += h[:b]\n  x\nend", "1.5.to_i", "Q.new.run({ a: 'one', b: 2.5 })")],
  ["written with others", *run.("if #{TEXT}\n  x, _y = h[:b], 1\n  x\nend", nil)],
  ["written by a rescue", *run.("if #{TEXT}\n  begin\n    Integer('z')\n  rescue => x\n  end\n  x\nend", nil)],
  ["written by a match", *run.("if #{TEXT}\n  /(?<x>q)/ =~ x\n  x\nend", nil)],
  ["written by a pattern", *run.("if #{TEXT}\n  h => { b: x }\n  x\nend", nil)],
  ["written by a binding", *run.("return '' unless #{TEXT}\nbinding.local_variable_set(:x, 2)\nx", nil)],
  ["written by an eval", *run.("return '' unless #{TEXT}\neval('x = 2')\nx", nil)],
  ["written by a for", *run.("return '' unless #{TEXT}\nfor x in [h[:b]] do end\nx", nil)],
  ["written after the test in the test", *run.("#{TEXT} && (x = h[:b]) ? x : ''", nil)],
  ["a test that does not leave", *run.("(1.then { next } unless #{TEXT})\nx", "1")],
  ["a raise of its own", "class Q\n  def raise(*) = nil\n  def run(h)\n    x = h[:a]\n    raise ArgumentError unless #{TEXT}\n    x\n  end\nend\n", "Q.new.run({ a: 1 })", "Q#run"],
  ["a raise caught", *run.("begin\n  raise ArgumentError unless #{TEXT}\nrescue ArgumentError\n  nil\nend\nx", "1")],
  ["a module's own is_a?", "class P\n  def is_a?(_) = true\nend\nclass Q\n  def run(h)\n    x = h[:a]\n    #{TEXT} ? x : ''\n  end\nend\n", "Q.new.run({ a: P.new })", "Q#run"],
  ["a constant given another class", "class Q\n  Kind = [Integer, String].first\n  def run(h)\n    x = h[:a]\n    x.is_a?(Kind) ? x : 1\n  end\nend\n", "Q.new.run({ a: 1 })", "Q#run"],
  ["a constant put over the class", "class Q\n  String = Integer\n  def run(h)\n    x = h[:a]\n    #{TEXT} ? x : ''\n  end\nend\n", "Q.new.run({ a: 1 })", "Q#run"]
].freeze
