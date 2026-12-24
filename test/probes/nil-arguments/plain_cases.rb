# frozen_string_literal: true

# A call that the checker refuses for a nil, whose value is another than the signature says (the rule
# of NilArguments). Each class is built with nil and with "a" or 1, so its reader gives `String?` or
# `Integer?`. In the form of bin/probe. A name that starts with "right" is a control. PART (0, 1, 2)
# takes a third of them.
w = lambda do |name, body, value, with: "\"a\"", pre: ""|
  [name, "#{pre}class Box\n  def initialize(got) = @got = got\n  def got = @got\n  def made\n    #{body}\n  end\nend\nBox.new(nil)\nBox.new(#{with})\n", value, "::Box#made"]
end
n = ->(name, body, value, pre: "") { w.(name, body, value, with: "1", pre:) }
ALL = [
  w.("right, File.join", "File.join(got, \"a\")", "\"a/a\""),
  n.("right, Array#rotate", "[1, 2].rotate(got)", "[2, 1]"),
  # A nil that stands for "not given" reaches the body of a shorter overload.
  n.("max of a list", "[1, 2].max(got)", "2"),
  n.("min of a list", "[1, 2].min(got)", "1"),
  n.("max of names", "%w[a b].max(got)", "\"b\""),
  n.("max with a block", "[1, 2].max(got) { |a, b| a <=> b }", "2"),
  n.("max_by", "[1, 2].max_by(got) { |a| -a }", "1"),
  n.("min_by", "[1, 2].min_by(got) { |a| -a }", "2"),
  n.("max of a range", "(1..3).max(got)", "3"),
  n.("max of a hash", "{ a: 1 }.max(got)", "[:a, 1]"),
  n.("div of a BigDecimal", "BigDecimal(\"1.5\").div(1, got)", "1", pre: "require \"bigdecimal\"\n"),
  n.("JSON.dump with two", "JSON.dump(1, got, got)", "\"1\"", pre: "require \"json\"\n"),
  # The value of an assignment is what was given, whatever the writer returns.
  w.("a writer that ends a body", "URI(\"http://a.example\").host = got", "nil", pre: "require \"uri\"\n"),
  w.("the path of an address", "URI(\"http://a.example\").path = got", "nil", pre: "require \"uri\"\n"),
  n.("a timeout", "Net::HTTP.new(\"a\").read_timeout = got", "nil", pre: "require \"net/http\"\n"),
  n.("a timeout, kept in a local", "(kept = (Net::HTTP.new(\"a\").open_timeout = got)); kept", "nil", pre: "require \"net/http\"\n"),
  w.("a logger's name", "Logger.new($stdout).datetime_format = got", "nil", pre: "require \"logger\"\n"),
  w.("the text of a buffer", "StringIO.new.string = got", "nil", pre: "require \"stringio\"\n"),
  w.("a banner", "OptionParser.new.banner = got", "nil", pre: "require \"optparse\"\n"),
  n.("a value of a hash", "{ a: 1 }[:b] = got", "nil"),
  n.("a value of a list", "[1][0] = got", "nil"),
  n.("a priority", "Thread.current.name = got", "nil"),
  # A list or a hash keeps the nil that its type leaves out.
  n.("push", "[1].push(got)", "[1, nil]"),
  n.("<<", "[1] << got", "[1, nil]"),
  n.("append", "[1].append(got)", "[1, nil]"),
  n.("unshift", "[1].unshift(got)", "[nil, 1]"),
  n.("insert", "[1].insert(0, got)", "[nil, 1]"),
  n.("fill", "[1].fill(got)", "[nil]"),
  n.("store", "{ a: 1 }.store(:b, got)", "nil"),
  n.("a set's add", "Set[1].add(got)", "Set[1, nil]"),
  n.("a set's <<", "Set[1] << got", "Set[1, nil]"),
  n.("a list in a local, pushed", "all = [1]\n    all.push(got)\n    all", "[1, nil]"),
  n.("a list in a local, written", "all = [1]\n    all[0] = got\n    all", "[nil]"),
  n.("a hash in a local, written", "all = { a: 1 }\n    all[:a] = got\n    all", "{ a: nil }"),
  n.("a hash in a local, stored", "all = { a: 1 }\n    all.store(:a, got)\n    all", "{ a: nil }"),
  # A method that gives back what it cannot use.
  w.("CGI.escapeElement", "CGI.escapeElement(got)", "nil", pre: "require \"cgi\"\n"),
  w.("CGI.unescapeElement", "CGI.unescapeElement(got)", "nil", pre: "require \"cgi\"\n"),
  w.("yaml_tag", "Box.yaml_tag(got)", "nil", pre: "require \"yaml\"\n"),
  w.("set_banner", "OptionParser.new.set_banner(got)", "nil", pre: "require \"optparse\"\n"),
  n.("set_summary_width", "OptionParser.new.set_summary_width(got)", "nil", pre: "require \"optparse\"\n"),
  # What the object made with a nil answers later.
  w.("the address of a connection", "Net::HTTP.new(got).address", "nil", pre: "require \"net/http\"\n"),
  w.("the key of an error", "KeyError.new(\"a\", key: got).key", "nil"),
  w.("the host of a built address", "URI::HTTP.build(host: got).host", "nil", pre: "require \"uri\"\n"),
  w.("the name of a script", "ERB.new(\"a\", trim_mode: got).filename", "nil", pre: "require \"erb\"\n"),
  w.("the port of a connection not started", "Net::HTTP.new(\"a.example\").local_port", "nil", pre: "require \"net/http\"\n"),
  w.("the text of an IO made with a nil", "StringIO.new(got, \"r\").string", "nil", pre: "require \"stringio\"\n"),
  w.("the same through a local", "io = StringIO.new(got, \"r\"); io.string", "nil", pre: "require \"stringio\"\n"),
  w.("the width of a printer", "PrettyPrint.new(+\"\", got).maxwidth", "nil", pre: "require \"prettyprint\"\n"),
  w.("the reason of an error", "LocalJumpError.new(\"a\").reason", "nil"),
  w.("the backtrace of an error not raised", "KeyError.new(\"a\").backtrace", "nil"),
  # An own body in the place of Ruby's.
  w.("an own body, included", "File.join(got, \"a\")", "1", pre: "module Loud\n  def join(*) = 1\nend\nFile.singleton_class.prepend(Loud)\n"),
  w.("a refinement", "\"a\".center(got.to_s.size, got)", "1", pre: "module Loud\n  refine(String) { def center(*) = 1 }\nend\nusing Loud\n"),
  w.("a subclass of String", "Name.new(\"a\").tr(got, \"\")", "1", pre: "class Name < String\n  def tr(*) = 1\nend\n")
].freeze
CASES = (ENV["PART"] ? ALL.select.with_index { |_, at| at % 3 == ENV["PART"].to_i } : ALL).freeze
