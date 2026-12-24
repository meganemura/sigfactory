# frozen_string_literal: true

# Syntax screen only. Callers must independently establish dispatch to
# MimeResponds and the standard Collector methods. Never evaluate input.
require "steep"
require_relative "../../lib/sigfactory/ends/format_arms"

module FormatOutput
  extend self
  KEYS = {any: 0, html: 1, json: 2}.freeze
  TAGS = {"nil" => 0, "::String" => 1}.freeze

  def parse(text)
    Steep::Source.new_parser.parse(Parser::Source::Buffer.new("(format)", 1, source: text))
  end

  def extract(root)
    return unless root&.type == :def
    _, params, body = root.children
    return unless params.children.empty? && body&.type == :block
    call, args, statements = body.children
    return unless call.type == :send && call.children == [nil, :respond_to] && statements
    slot = Sigfactory::FormatArms.block_parameter(args)
    return unless slot
    nodes = statements.type == :begin ? statements.children : [statements]
    nodes.map do |node|
      tag = 0
      if node.type == :block
        node, formals, result = node.children
        return unless formals.children.empty? && result && %i[str nil].include?(result.type)
        tag = 1 if result.type == :str
      end
      return unless node.type == :send && node.children.size == 2
      receiver, name = node.children
      return unless receiver&.type == :lvar && receiver.children == [slot] && KEYS.key?(name)
      [KEYS.fetch(name), tag]
    end
  end

  def infer(root)
    body = root.children.last
    rule = Sigfactory::FormatArms
    terminal = body.type == :begin ? body.children.last : body
    target = rule.place(terminal.children.first)
    # No application stands behind the text, so none of its names is replaced.
    type = rule.type(body, ->(key) { ["untyped", [rule::MIME_RESPONDS]] if key == target }, ->(_name) { false })
    return unless type
    parsed = RBS::Parser.parse_type(type, require_eof: true)
    arms = parsed.is_a?(RBS::Types::Union) ? parsed.types : [parsed]
    arms.map { TAGS.fetch(_1.to_s) }.uniq
  end
end
