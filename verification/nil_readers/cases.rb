# frozen_string_literal: true

# More ways to build an object of Ruby's own with a nil, and more ways to
# read it, beside those of test/probes/ruby-signatures/nil_readers_cases.rb.
# `got` takes a nil and a value. In the form of bin/probe; PART (0, 1, 2).
HEAD = "require \"net/http\"\nrequire \"stringio\"\nrequire \"optparse\"\nrequire \"erb\"\nrequire \"yaml\"\nrequire \"delegate\"\nrequire \"forwardable\"\nrequire \"ipaddr\"\nrequire \"logger\"\nrequire \"tempfile\"\n"
box = lambda do |body, before = "", more = "", with: "\"a\""|
  "#{HEAD}#{before}class Box\n  def initialize(got) = @got = got\n  def got = @got\n  def held = @held\n  def go\n#{body.gsub(/^(?=.)/, "    ")}\n  end\n#{more}end\nBox.new(nil)\nBox.new(#{with})\n"
end
go = "Box.new(nil).go"
kept = "b = Box.new(nil); b.go; b.held"
BUILT = {
  "public_send of new" => "StringIO.public_send(:new, got)",
  "send of a name in a value" => "StringIO.send([:new].first, got)",
  "a method object" => "StringIO.method(:new).call(got)",
  "a method object over a list" => "[got].map(&StringIO.method(:new)).first",
  "open" => "StringIO.open(got)",
  "a class in a local" => "StringIO.then { |kind| kind.new(got) }",
  "a class in a list" => "[StringIO].first.new(got)",
  "a class in a hash" => "{ a: StringIO }[:a].new(got)",
  "a constant" => "KIND.new(got)",
  "a class made by a call" => "Class.new(StringIO).new(got)",
  "a dup" => "StringIO.new(got).dup",
  "a clone" => "StringIO.new(got).clone",
  "a safe call of the class" => "StringIO&.new(got)",
  "a nil or a value" => "StringIO.new(got || nil)",
  "a condition" => "StringIO.new(got.nil? ? nil : \"a\")",
  "a hash's value" => "StringIO.new({ a: \"b\" }[:c])",
  "a list's value" => "StringIO.new([\"b\"][3])",
  "a match" => "StringIO.new($~&.pre_match)",
  "a reopen" => "StringIO.new(\"b\").tap { |io| io.reopen(got) }",
  "a string written" => "StringIO.new(\"b\").tap { |io| io.string = got }",
  "a string written by an operator" => "StringIO.new(\"b\").tap { |io| io.string &&= got }",
  "instance_exec" => "StringIO.new(\"b\").tap { |io| io.instance_exec(got) { |v| self.string = v } }",
  "a method object of the writer" => "StringIO.new(\"b\").tap { |io| io.method(:string=).call(got) }",
  "a private helper's argument" => "StringIO.new(zpick(got))"
}.freeze
READ = {
  "public_send" => "io.public_send(:string)",
  "a method object" => "io.method(:string).call",
  "then by its name" => "io.then(&:string)",
  "a symbol's proc" => ":string.to_proc.call(io)",
  "each" => "[io].each { |one| @held = one.string }.then { @held }",
  "map in a chain" => "[io].lazy.map(&:string).first",
  "filter_map" => "[io].map { |one| one.string }.first",
  "group_by" => "[io].group_by(&:string).keys.first",
  "to_h" => "[io].to_h { |one| [1, one.string] }[1]",
  "transform_values" => "{ a: io }.transform_values(&:string)[:a]",
  "instance_eval" => "io.instance_eval { string }",
  "a safe call" => "io&.string",
  "inject" => "[1, io].inject { |_, one| one.string }",
  "a pattern" => "case io\nin StringIO => one then one.string\nend",
  "a private method" => "zread(io)",
  "a class that delegates" => "Front.new(io).string",
  "SimpleDelegator" => "SimpleDelegator.new(io).string",
  "in a list" => "[io.string].first",
  "each_with_object" => "[io].each_with_object([]) { |one, all| all << one.string }.first",
  "a struct" => "Struct.new(:io).new(io).io.string",
  "tap and a variable" => "io.tap { @held = _1.string }.then { @held }"
}.freeze
OTHERS = {
  "OptionParser's banner" => "OptionParser.new.tap { |o| o.banner = got }.banner",
  "OptionParser's program_name" => "OptionParser.new.tap { |o| o.program_name = got }.program_name",
  "OptionParser's version" => "OptionParser.new.tap { |o| o.version = got }.version",
  "ERB's filename" => "ERB.new(\"a\").tap { |e| e.filename = got }.filename",
  "ERB's lineno" => "ERB.new(\"a\").tap { |e| e.lineno = got }.lineno",
  "ERB's location" => "ERB.new(\"a\").tap { |e| e.location = [got, 1] }.filename",
  "Logger's progname" => "Logger.new(nil, progname: got).progname",
  "Logger's datetime_format" => "Logger.new(nil, datetime_format: got).datetime_format",
  "Logger's formatter" => "Logger.new(nil).formatter",
  "Tempfile's path" => "Tempfile.new(\"a\").tap(&:close!).path",
  "Thread's name" => "Thread.new { 1 }.name",
  "a request's body" => "Net::HTTP::Get.new(\"/a\").body",
  "a request's header" => "Net::HTTP::Get.new(\"/a\")[\"x\"]",
  "a proxy" => "Net::HTTP.new(\"a\").proxy_address",
  "a proxy's port" => "Net::HTTP.new(\"a\").proxy_port",
  "a certificate" => "Net::HTTP.new(\"a\").ca_file",
  "a certificate, set" => "Net::HTTP.new(\"a\").tap { |h| h.ca_file = got }.ca_file",
  "max_retries" => "Net::HTTP.new(\"a\").tap { |h| h.ssl_timeout = nil }.ssl_timeout",
  "an address of the class method" => "Net::HTTP.newobj(got).address",
  "a URI's host" => "URI(\"mailto:a@b.c\").host",
  "a URI's port" => "URI(\"/a\").port",
  "a URI, set" => "URI(\"http://a/b\").tap { |u| u.query = got }.query",
  "a URI's path, set" => "URI(\"http://a/b\").tap { |u| u.send(:set_path, nil) }.path",
  "a key error's receiver" => "(begin; {}.fetch(:a); rescue KeyError => e; e.backtrace_locations&.first&.path; end).then { nil }",
  "a name error's name" => "NameError.new(\"a\").name",
  "a stop's result" => "StopIteration.new.result",
  "a frozen error's receiver" => "(FrozenError.new(\"a\", receiver: got).receiver)",
  "a system exit's message" => "SystemExit.new.message",
  "an exception's cause" => "StandardError.new(\"a\").cause",
  "an exception's detailed message" => "StandardError.new(got).message",
  "a queue" => "Queue.new.tap(&:close).pop",
  "a class's name" => "Class.new.name",
  "a module's name" => "Module.new.name",
  "a struct class's name" => "Struct.new(:a).name",
  "a range's begin" => "Range.new(got, nil).begin",
  "a proc's location" => "method(:puts).source_location",
  "an enumerator's size" => "Enumerator.new { |y| y << 1 }.size",
  "an io's external encoding" => "StringIO.new(\"a\").tap { |io| io.set_encoding(nil) }.external_encoding",
  "an io's internal encoding" => "StringIO.new(\"a\").internal_encoding",
  "gets" => "StringIO.new(\"\").gets",
  "read of a length" => "StringIO.new(\"\").read(1)",
  "getc" => "StringIO.new(\"\").getc",
  "a year's zone" => "Time.new(2024, 1, 1, 0, 0, 0, \"+09:00\").zone",
  "a yaml document" => "YAML.parse(\"\")",
  "a yaml node's tag" => "YAML.parse(\"a\").children.first.tag",
  "a cookie's name" => "Struct.new(:a, :b).new(1).b",
  "a data's value" => "Data.define(:a).new(a: got).a",
  "a weak ref" => "ObjectSpace::WeakMap.new[\"a\"]",
  "a trap" => "Signal.trap(\"USR1\", nil)",
  "a string's index" => "\"abc\".byteindex(\"z\")",
  "slice!" => "\"abc\".slice!(\"z\")",
  "a sub's change" => "+\"abc\".dup.sub!(\"z\", \"\").to_s && \"abc\".dup.sub!(\"z\", \"\")",
  "a line number" => "Thread.current.backtrace_locations(500, 1)&.first",
  "a process's status" => "Process.last_status",
  "an argument parser's order" => "OptionParser.new.order!([])&.first"
}.freeze
front = "class Front\n  extend Forwardable\n  def initialize(io) = @io = io\n  def_delegator :@io, :string\nend\n"
more = "  private def zpick(one) = one\n  private def zread(io) = io.string\n"
all = BUILT.map { |name, made| ["built: #{name}", box.("#{made}.string", "KIND = StringIO\n", more), go, "Box#go"] } +
  READ.map { |name, read| ["read: #{name}", box.("io = StringIO.new(got)\n#{read}", front, more), go, "Box#go"] } +
  READ.map { |name, read| ["read, a nil in sight: #{name}", box.("io = StringIO.new([nil, \"a\"].first)\n#{read}", front, more), go, "Box#go"] } +
  OTHERS.map { |name, value| ["other: #{name}", box.(value), go, "Box#go"] } +
  [["right, a string", box.("StringIO.new(\"a\").string"), go, "Box#go"], ["right, an address", box.("Net::HTTP.new(\"a\").address"), go, "Box#go"]]
CASES = (part = ENV["PART"]) ? all.select.with_index { |_, at| at % 3 == part.to_i } : all
