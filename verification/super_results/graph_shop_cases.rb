# frozen_string_literal: true

# What add_data of a plotted graph gives where the app gives it, its variable,
# or Array#<< another body while it runs. ONLY names the one form of the shop.
# The gem is not in the shop's bundle: put svg-graph 2.2.2 and rexml in its
# folder first. BASE is the checkout whose shop the cases copy.

LATE = "class Loader\n  def self.go\n%s\n  end\nend\n"
FORMS = {
  "control" => ["", "[{}]"],
  "control, below" => ["class Low < SVG::Graph::Plot\n  def odd = 3\nend\n#{LATE % "    Low"}", "[{}]"],
  "Array#<<" => [LATE % "    Array.define_method(:<<) { |_| 3 }", "3"],
  "Array#<< by a string" => [LATE % "    Array.class_eval(\"def <<(_) = 3\")", "3"],
  "Array#<< by an alias" => [LATE % "    Array.alias_method(:<<, :size)", "3"],
  "Array#<< by a prepend" => ["module Loud\n  def <<(_) = 3\nend\n#{LATE % "    Array.prepend(Loud)"}", "3"],
  "a refinement-like module on every object" => ["module Loud\n  def <<(_) = 3\nend\n#{LATE % "    Object.prepend(Loud)"}", "[{}]"],
  "add_data in a method" => [LATE % "    SVG::Graph::Plot.define_method(:add_data) { |_| 3 }", "3"],
  "add_data by class_eval" => [LATE % "    SVG::Graph::Plot.class_eval { def add_data(_) = 3 }", "3"],
  "add_data by a prepend" => ["module Loud\n  def add_data(_) = 3\nend\n#{LATE % "    SVG::Graph::Plot.prepend(Loud)"}", "3"],
  "add_data on one graph" => ["module Loud\n  def add_data(_) = 3\nend\n#{LATE % "    ObjectSpace.each_object(SVG::Graph::Plot) { |one| one.extend(Loud) }"}", "3"],
  "add_data below" => ["class Low < SVG::Graph::Plot\n  def add_data(_) = 3\nend\n#{LATE % "    Low"}", "3"],
  "add_data by an alias" => [LATE % "    SVG::Graph::Plot.alias_method(:add_data, :hash)", "3"],
  "add_data by a name in a string" => [LATE % "    SVG::Graph::Plot.class_eval(\"def add_data(_) = 3\")", "3"],
  "the variable" => [LATE % "    ObjectSpace.each_object(SVG::Graph::Plot) { |one| one.instance_variable_set(:@data, 3) }", "3"],
  "the variable below, by a writer" => ["class Low < SVG::Graph::Plot\n  attr_accessor :data\nend\n#{LATE % "    Low.new(data: 3)"}", "6"],
  "the variable below" => ["class Low < SVG::Graph::Plot\n  def clear_cache = @data = 3\nend\n#{LATE % "    Low"}", "6"],
  "the list of the variable" => [LATE % "    ObjectSpace.each_object(SVG::Graph::Plot) { |one| one.instance_variable_get(:@data).define_singleton_method(:<<) { |_| 3 } }", "3"],
  "the list by a reader below" => ["class Low < SVG::Graph::Plot\n  attr_reader :data\nend\n#{LATE % "    one = Low.new({})\n    def (one.data).<<(_) = 3\n    one"}", "3"]
}.freeze
ONLY = ENV.fetch("ONLY")
FIXTURE = "#{ENV.fetch("BASE")}/test/fixture/shop"
extra, value = FORMS.fetch(ONLY)
low = extra.match?(/class Low/)
lock = File.read("#{FIXTURE}/Gemfile.lock")
lock = lock.sub("    thor (1.5.0)\n", "    svg-graph (2.2.2)\n      rexml\n    thor (1.5.0)\n").sub(/^    (?=(?:rspec-core|ruby2|securerandom|sqlite3|stringio) \()/, "    rexml (3.5.2)\n    ").sub(/^  sqlite3 \(= [\d.]+\)\n/) { "#{_1}  svg-graph (= 2.2.2)\n" }
SUMS = <<~TEXT.gsub(/^/, "  ")
  rexml (3.5.2) sha256=29fd9a1f0562a45eb9c4244d814731bac8371e587d22bf4a10ba472222640d0a
  svg-graph (2.2.2) sha256=f928866403055e6539afdfdab5f6268d108b2abc9f002e0fc51b16511809513a
TEXT
lock = lock.sub(/^CHECKSUMS\n/) { |head| "#{head}#{SUMS}" }
SHOP = { "config" => "Sigfactory.infer_types = true\n", "write" => {
  "Gemfile" => "#{File.read("#{FIXTURE}/Gemfile")}\ngem \"svg-graph\", \"2.2.2\", require: \"SVG/Graph/TimeSeries\"\n",
  "Gemfile.lock" => lock,
  "app/models/loader.rb" => extra[/^class Loader.*/m] || "class Loader\nend\n",
  "app/models/loud.rb" => extra[/\Amodule Loud.*?^end\n/m] || "module Loud\nend\n",
  "app/models/low.rb" => extra[/\Aclass Low.*?^end\n/m] || "class Low\nend\n",
  "app/models/signpost.rb" => "class Signpost\n  def go = #{low ? "Low" : "SVG::Graph::Plot"}.new({}).add_data({ data: [1, 2] })\nend\n"
} }.freeze
CASES = [["graph: #{ONLY}", nil, value, "Signpost#go"]].freeze
