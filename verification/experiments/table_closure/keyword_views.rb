# frozen_string_literal: true

require "json"
require "prism"
require "rbs"
require_relative "response"

module KeywordViews
  module_function

  def members(text, owner, method, params)
    hits = RBS::Parser.parse_signature(text).last.select { _1.name.to_s == owner }.flat_map do |decl|
      decl.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s == method && _1.kind == :instance }
    end
    raise "Expected a unique declaration" unless hits.one?
    loc = hits.first.location
    raise "Expected a keyword rest" unless loc.source.scan(/\*\*untyped \w+/).one?
    copy = text.dup
    copy[loc.start_pos...loc.end_pos] = loc.source.sub(/\*\*untyped \w+/, params)
    RBS::Parser.parse_signature(copy)
    copy
  end

  def change(source, line, col, name, keyword)
    tree = Prism.parse(source)
    raise "Invalid input" unless tree.success?
    calls = ResponseRoute.nodes(tree.value).grep(Prism::CallNode).select do |n|
      ResponseRoute.key(n) == [line, col, name] && !n.receiver
    end
    raise "Expected a unique call" unless calls.one?
    hash = calls.first.arguments.arguments.last
    return unless hash.is_a?(Prism::KeywordHashNode)
    raise "Splat or repeated key" unless hash.elements.one? && hash.elements.first.is_a?(Prism::AssocNode)
    pair = hash.elements.first
    raise "Dynamic key" unless pair.key.is_a?(Prism::SymbolNode)
    value = pair.value
    return unless pair.key.value == keyword
    raise "Unexpected value" unless value.is_a?(Prism::SymbolNode) && value.slice.start_with?(":")
    replacement = "1".ljust(value.location.length)
    copy = source.b
    copy[value.location.start_offset...value.location.end_offset] = replacement
    copy.force_encoding(source.encoding)
    raise "Invalid mutation" unless Prism.parse(copy).success?
    [copy, value.location.start_line, value.location.start_character_column]
  end
end
