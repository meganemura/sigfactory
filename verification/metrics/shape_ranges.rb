# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require_relative "shape_binding"

# Compare static syntax only. No application code is executed.
module ShapeRanges
  def self.count(text, matches)
    return {} if matches.empty?
    return {encoding: matches.size} unless text.dup.force_encoding("UTF-8").valid_encoding?
    parsed = ShapeBinding.scan(text.dup.force_encoding("UTF-8"))
    return {encoding: matches.size} unless parsed && parsed.size == matches.size
    matches = parsed
    root = Steep::Source.new_parser.parse(Parser::Source::Buffer.new("sample.rb", 1, source: text.dup.force_encoding("UTF-8")))
    stack = [root].compact
    ranges = []
    until stack.empty?
      node = stack.pop
      stack.concat(node.children.grep(Parser::AST::Node))
      next unless node.type == :send
      loc = node.location.expression
      ranges << [node.children[1].to_s, loc.line, loc.column, loc.last_line, loc.last_column]
    end
    matches.map do |name, defs, calls|
      next :ambiguous unless defs.size == 1 && calls.size == 1
      loc = calls.first.location
      key = [name, loc.start_line, loc.start_character_column, loc.end_line, loc.end_character_column]
      ranges.count(key) == 1 ? :aligned : :different
    end.tally
  rescue Parser::SyntaxError
    {parser_failure: matches.size}
  end
end

ARGV.each do |root|
  counts = Hash.new(0)
  report = ShapeBinding.measure(root) do |text, matches|
    ShapeRanges.count(text, matches).each { |k, n| counts[k] += n }
  end
  puts JSON.generate(report.merge(ranges: counts))
end
