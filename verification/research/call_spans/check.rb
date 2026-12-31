# frozen_string_literal: true
require "tmpdir"
require_relative "../../../lib/sigfactory"
source = <<~'SRC'
  ["x".unpack1("m"), 1.unpack1("m")]
  [1.unpack1("m"), "x".unpack1("m")]
  "雪"; "x".unpack1("m"); 1.unpack1("m")
  "x"
    .unpack1("m")
  "x".strip.strip
  s = +"YQ=="
  def s.unpack1(format, offset: 0) = 42
  s.unpack1("m").upcase
  ("x").unpack1("m")
  "x"&.unpack1("m")
  "x".scan(/x/) { |m| m }
  "x".scan(/x/) do |m| m end
  (<<~TEXT).unpack1("m")
    abc
  TEXT
  "x".unpack1 "m"
  "x".unpack1("m").unpack1("m")
  "x".scan /x/ do |m| m end
  "x".scan(
    /x/
  ) { |m| m }
SRC

NAMES = %w[strip scan unpack1].freeze

def span(node, finish)
  loc = node.location
  [node.name.to_s, loc.start_line, loc.start_character_column, finish.end_line, finish.end_character_column]
end

def candidates(node)
  spans = [span(node, node.location)]
  if node.block.is_a?(Prism::BlockNode)
    last = node.closing_loc || node.arguments&.location || node.message_loc
    spans << span(node, last)
  end
  spans.uniq
end

def reported(row)
  [row.fetch("method_name"), *row.fetch("start").values_at("line", "column"),
   *row.fetch("end").values_at("line", "column")]
end

tree = Prism.parse(source)
raise tree.errors.inspect unless tree.success?
nodes = [tree.value]
nodes.each { |node| nodes.concat(node.compact_child_nodes) }
sites = nodes.select { |node| node.is_a?(Prism::CallNode) && NAMES.include?(node.name.to_s) }
raise sites.size.inspect unless sites.size == 20

Dir.mktmpdir do |dir|
  File.write(File.join(dir, "a.rb"), source)
  File.write(File.join(dir, "a.rbs"), "")
  File.write(File.join(dir, "Steepfile"), "target :app do\n  check 'a.rb'\n  signature 'a.rbs'\nend\n")
  observations = [Sigfactory::Project, Sigfactory::ScarpProject].map do |klass|
    project = klass.new(dir)
    project.reading([])
    file = project.call_files(["a.rb"]).fetch(0)
    raise unless file.fetch("path") == "a.rb"
    rows = file.fetch("calls").select { |row| NAMES.include?(row["method_name"]) }
    matched = {}
    shortened = 0
    rows.each do |row|
      range = reported(row)
      hits = sites.select { |site| candidates(site).include?(range) }
      raise "ambiguous or missing site: #{range}" unless hits.one?
      site = hits.first
      raise "duplicate report: #{range}" if matched.key?(site)
      shortened += 1 unless range == span(site, site.location)
      matched[site] = [row.fetch("kind"), Array(row["method_decls"])]
    end
    raise "missing reports" unless matched.size == sites.size
    puts "#{klass}: #{matched.size} matched, #{shortened} ending before a block"
    matched
  end
  raise "checker disagreement" unless observations.first == observations.last
  observations.first.each do |node, (kind, owners)|
    if node.receiver.is_a?(Prism::IntegerNode) || node.receiver.is_a?(Prism::CallNode) && node.receiver.name == :unpack1
      raise node.slice unless kind == "no_method" && owners.empty?
    else
      raise node.slice unless kind == "typed" && owners == ["::String##{node.name}"]
    end
  end
end
