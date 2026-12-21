# frozen_string_literal: true

# Counts source definitions, including singleton and nested definitions.
# No application code is loaded. This is not a count of inference slots.
require "prism"
require_relative "selector_replay"

module SelectorCensus
  extend self

  def classify(params, lines)
    return :unsupported if params&.keyword_rest.is_a?(Prism::ForwardingParameterNode)
    pre = params&.requireds.to_a.length
    post = params&.posts.to_a.length
    opt = params&.optionals.to_a.length
    rest = !params&.rest.nil?
    required = params&.keywords.to_a.any? { _1.is_a?(Prism::RequiredKeywordParameterNode) }
    # Only presence of a required keyword matters for an empty keyword list.
    kind = required ? '(.named ["key"] [] false)' : ".hash"
    bucket = if required
      :required_keyword
    elsif pre + post > 1
      :too_many_required
    elsif !rest && pre + post + opt == 0
      :no_positional
    else
      :binds
    end
    lines << %Q(#guard retain 1 [⟨⟨none, none, [some (.body 1)]⟩, .direct 0 [1]⟩] "any" ⟨#{pre},#{opt},#{rest},#{post}⟩ #{kind} == #{bucket == :binds})
    bucket
  end

  def run(roots)
    abort "expected application roots" if roots.empty?
    checks = []
    results = roots.map do |root|
      files = Dir.glob("{app,lib}/**/*.rb", base: root)
      abort "missing sources" if files.empty?
      rows = []
      files.each do |file|
        parsed = Prism.parse_file(File.join(root, file))
        abort "parse failed: #{file}" unless parsed.success?
        stack = [parsed.value]
        until stack.empty?
          node = stack.pop
          rows << classify(node.parameters, checks) if node.is_a?(Prism::DefNode)
          stack.concat(node.compact_child_nodes)
        end
      end
      [File.basename(root), rows.size, rows.tally]
    end
    lines = ["import SelectorBinding", "open Sigfactory.SelectorBinding", *checks.uniq]
    SelectorReplay.verify(lines)
    results.each { p _1 }
  end
end

SelectorCensus.run(ARGV) if $PROGRAM_NAME == __FILE__
