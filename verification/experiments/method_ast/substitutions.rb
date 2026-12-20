# frozen_string_literal: true

require_relative "constructor"
require "json"
require "strscan"

# Compare method-local return contents. No application code is loaded.
module Substitutions
  module_function

  class Unsupported < StandardError; end

  def decoded(node)
    text = node.unescaped
    unless text.valid_encoding? && (text.encoding == Encoding::UTF_8 || text.ascii_only?)
      raise Unsupported, "unsupported text encoding"
    end
    text
  end

  def pattern(node)
    if node.is_a?(Prism::StringNode)
      literal = decoded(node)
      raise Unsupported, "expected one literal character" unless literal.size == 1
      return [false, [[literal.ord, literal.ord]]]
    end
    unless node.is_a?(Prism::RegularExpressionNode) && node.opening == "/" && node.closing == "/"
      raise Unsupported, "unsupported pattern or flags"
    end
    raw = node.slice[1...-1]
    return [false, [[raw.ord, raw.ord]]] if raw.match?(/\A[a-zA-Z0-9_ :,-]\z/)
    match = /\A\[(\^?)([a-zA-Z0-9_ :,-]+)\]\z/.match(raw)
    raise Unsupported, "expected a simple ASCII character class" unless match
    scanner = StringScanner.new(match[2])
    spans = []
    until scanner.eos?
      token = scanner.scan(/[A-Za-z0-9]-[A-Za-z0-9]/) || scanner.scan(/[A-Za-z0-9_ :,]/)
      raise Unsupported, "ambiguous range" unless token && token[0].ord <= token[-1].ord
      spans << [token[0].ord, token[-1].ord]
    end
    [match[1] == "^", spans]
  end

  def encode(text)
    "[" + text.codepoints.map { "Char.ofNat #{_1}" }.join(", ") + "]"
  end

  def project(call)
    receiver = call.receiver
    args = call.arguments&.arguments
    unless !call.block && !call.safe_navigation? && args&.length == 2 &&
           receiver.is_a?(Prism::InterpolatedStringNode) && receiver.opening == '"' && receiver.closing == '"'
      raise Unsupported, "expected a direct fresh interpolation and two arguments"
    end
    matcher, replacement = args
    unless replacement.is_a?(Prism::StringNode) && !decoded(replacement).include?("\\")
      raise Unsupported, "expected a literal replacement without backreferences"
    end
    negated, spans = pattern(matcher)
    literals = []
    holes = 0
    parts = receiver.parts.map do |part|
      if part.is_a?(Prism::StringNode)
        literals << decoded(part)
        ".literal #{encode(literals.last)}"
      elsif part.is_a?(Prism::EmbeddedStatementsNode) && part.statements&.body&.one? &&
            [Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode].include?(part.statements.body.first.class)
        holes += 1
        ".hole #{holes}"
      else
        raise Unsupported, "unmodeled interpolation"
      end
    end
    raise Unsupported, "no dynamic interpolation" if holes.zero?
    witness = literals.join.each_codepoint.find do |c|
      spans.any? { |lo, hi| lo <= c && c <= hi } != negated
    end
    ranges = spans.map { |lo, hi| "(#{lo}, #{hi})" }.join(", ")
    ["ranges #{negated} [#{ranges}]", "[#{parts.join(', ')}]", encode(decoded(replacement)), witness]
  end

  def certificate(call, id)
    pat, parts, replacement, witness = project(call)
    check = "check (#{pat}) #{parts}"
    proof = if witness
              "def site#{id} := verified (hit := #{pat}) (ps := #{parts}) #{replacement} (by decide)"
            else
              "theorem site#{id} : ¬ Same (#{pat}) #{replacement} #{parts} := " \
                "fun h => (by decide : #{check} ≠ true) ((exact_check ..).mpr h)"
            end
    [proof + "\n#print axioms site#{id}\n", witness]
  end

  def visit(node, &block)
    yield node if node.is_a?(Prism::DefNode)
    node.compact_child_nodes.each { visit(_1, &block) }
  end

  def compare(before, after)
    parsed = Prism.parse(before)
    unless parsed.success? && Prism.parse(after).success? && parsed.value.location.slice.encoding == Encoding::UTF_8
      raise Unsupported, "expected valid UTF-8 Ruby"
    end
    calls = []
    visit(parsed.value) do |method|
      body = method.body
      next unless body.is_a?(Prism::StatementsNode) && body.body.one?
      call = body.body.first
      next unless call.is_a?(Prism::CallNode) && call.name == :gsub && call.message_loc&.slice == "gsub"
      calls << [method.name, call]
    end
    expected = before.b
    proofs = []
    rows = []
    calls.sort_by { |_, c| c.message_loc.end_offset }.each do |name, call|
      offset = call.message_loc.end_offset + rows.length
      next unless after.getbyte(offset) == 33
      expected.insert(offset, "!")
      row = { method: name, line: call.message_loc.start_line }
      rows << row
      begin
        proof, witness = certificate(call, rows.length)
        proofs << proof
        row[:status] = witness ? :verified_change : :match_not_guaranteed
        row[:match_codepoint] = witness if witness
      rescue Unsupported => e
        row.merge!(status: :unsupported, reason: e.message)
      end
    end
    raise Unsupported, "expected only gsub to gsub! edits" if rows.empty? || expected != after.b
    unless proofs.empty?
      Constructor.verify("import Substitution\nopen Substitution\n" + proofs.join, models: ["Substitution"])
    end
    { scope: :method_return_contents, verified: rows.all? { _1[:status] == :verified_change }, sites: rows }
  end
end

if $PROGRAM_NAME == __FILE__
  abort "Usage: ruby substitutions.rb BEFORE.rb AFTER.rb" unless ARGV.length == 2
  begin
    report = Substitutions.compare(*ARGV.map { File.read(_1) })
    puts JSON.pretty_generate(report)
    exit 1 unless report[:verified]
  rescue Substitutions::Unsupported => e
    puts JSON.generate(verified: false, reason: e.message)
    exit 1
  end
end
