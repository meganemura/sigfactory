# frozen_string_literal: true

require "prism"

# Research only. Return conditional normal results separately from the
# original checker document. A caller supplies the nil failure premise
# and independently justified, zero-argument dispatch contracts.
module NullableChain
  module_function

  def span(node)
    loc = node.location
    [loc.start_line, loc.start_column, loc.end_line, loc.end_column]
  end

  def position(record)
    %w[start end].flat_map { |key| %w[line column].map { |part| record.dig(key, part) } }
  end

  def project(source, file, raises_on_nil:, contracts:)
    parsed = Prism.parse(source)
    return [] unless parsed.success? && file["status"] == "typed"

    calls = file.fetch("calls").group_by { |c| position(c) }
    rows = file.fetch("results").group_by { |r| r["start"] }
    queue = [parsed.value]
    found = []
    queue.each do |node|
      queue.concat(node.compact_child_nodes)
      next unless node.is_a?(Prism::DefNode) && !node.receiver
      next unless node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
      defs = rows[{"line" => node.location.start_line, "column" => node.location.start_column}]
      next unless defs&.one?
      row = defs.first
      next unless row["method_name"] == node.name.to_s && row["singleton"] == false
      next unless row["returns"] == [] && row["body_type"] == "untyped" && !row["chosen_by_untyped"]

      result = chain(node.body.body.first, calls, raises_on_nil, contracts)
      found << [row["class_name"], row["method_name"], result] if result
    end
    found
  end

  def chain(node, calls, raises_on_nil, contracts)
    sends = []
    while node.is_a?(Prism::CallNode)
      return if node.safe_navigation? || node.arguments || node.block
      records = calls[span(node)]
      return unless records&.one?
      call = records.first
      return unless call["node"] == "send" && call["method_name"] == node.name.to_s
      return unless call.values_at("arguments", "keywords", "keyword_splats") == [[], {}, []]
      return if call["chosen_by_untyped"]
      sends.unshift(call)
      node = node.receiver
    end
    return unless node.is_a?(Prism::ConstantReadNode) && sends.size >= 2

    root = sends.shift
    return unless root["kind"] == "typed" && !root["untyped_branch"] && root["method_decls"]&.one?
    match = /\A\((::[A-Z]\w*(?:::[A-Z]\w*)*) \| nil\)\z/.match(root["return_type"])
    return unless match
    type = match[1]
    first = sends.first
    return unless first["kind"] == "no_method" && first["receiver_type"] == root["return_type"]
    return unless raises_on_nil.include?(first["method_name"])

    sends.each_with_index do |send, i|
      return unless i.zero? || send["kind"] == "untyped"
      return unless /\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/.match?(type)
      type = contracts[[type, send["method_name"]]]
      return unless type && !type.include?("untyped")
    end
    type
  end
end
