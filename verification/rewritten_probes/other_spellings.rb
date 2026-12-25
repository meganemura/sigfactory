# frozen_string_literal: true

# Writes the plain case files of test/probes again with one form of code in
# another spelling that gives the same value, for bin/probe:
#   targets  `@x = v` as `@x, _ = v, nil` where the write is a statement
#   safe     `list.push(x)` as `list&.push(x)`, on a local or a variable
#   returns  the last expression of a def as `return (...)`
#   parens   the value of a write as `(v)`, and a receiver `list` as `(list)`
# Usage: ruby other_spellings.rb KIND CHECKOUT OUT_FOLDER [PARTS]
require "prism"

kind, root, out, parts = ARGV

statement = lambda do |tree, &found|
  nodes = [tree]
  nodes.each do |node|
    nodes.concat(node.compact_child_nodes)
    node.body[..-2].each(&found) if node.is_a?(Prism::StatementsNode)
  end
end
every = lambda do |tree|
  nodes = [tree]
  nodes.each { |node| nodes.concat(node.compact_child_nodes) }
end
named = ->(node) { node.is_a?(Prism::LocalVariableReadNode) || node.is_a?(Prism::InstanceVariableReadNode) }
exits = [Prism::IfNode, Prism::UnlessNode, Prism::CaseNode, Prism::CaseMatchNode, Prism::BeginNode, Prism::WhileNode, Prism::UntilNode, Prism::ReturnNode, Prism::DefNode, Prism::ClassNode, Prism::ForNode,
  Prism::MatchRequiredNode, Prism::MultiWriteNode, Prism::AliasMethodNode]

# [offset, bytes to replace, text]
EDITS = {
  "targets" => lambda do |tree|
    edits = []
    statement.(tree) do |node|
      next unless node.is_a?(Prism::InstanceVariableWriteNode) || node.is_a?(Prism::LocalVariableWriteNode)
      next if node.value.is_a?(Prism::ArrayNode) && node.value.opening_loc.nil?
      next if every.(node.value).any? { _1.respond_to?(:heredoc?) && _1.heredoc? }

      value = node.value.location
      edits << [node.name_loc.end_offset, 0, ", _"] << [value.start_offset, 0, "("] << [value.end_offset, 0, "), nil"]
    end
    edits
  end,
  "safe" => lambda do |tree|
    every.(tree).filter_map do |node|
      next unless node.is_a?(Prism::CallNode) && node.receiver && named.(node.receiver) && node.call_operator == "."

      [node.call_operator_loc.start_offset, 1, "&."]
    end
  end,
  "returns" => lambda do |tree|
    every.(tree).flat_map do |node|
      next [] unless node.is_a?(Prism::DefNode) && node.end_keyword_loc && node.body.is_a?(Prism::StatementsNode)

      last = node.body.body.last
      next [] if exits.include?(last.class) || every.(last).any? { _1.respond_to?(:heredoc?) && _1.heredoc? }

      [[last.location.start_offset, 0, "return ("], [last.location.end_offset, 0, ")"]]
    end
  end,
  "parens" => lambda do |tree|
    every.(tree).flat_map do |node|
      part = case node
      when Prism::InstanceVariableWriteNode, Prism::LocalVariableWriteNode then node.value unless node.value.is_a?(Prism::ArrayNode) && node.value.opening_loc.nil?
      when Prism::CallNode then node.receiver if node.receiver && named.(node.receiver) && node.call_operator
      end
      next [] if part.nil? || every.(part).any? { _1.respond_to?(:heredoc?) && _1.heredoc? }

      [[part.location.start_offset, 0, "("], [part.location.end_offset, 0, ")"]]
    end
  end
}.freeze

rows = []
Dir[File.join(root, "test/probes/**/*cases*.rb")].sort.each do |file|
  next if File.read(file).include?("SHOP")

  box = Module.new
  begin
    load(file, box)
    list = box.const_get(:CASES, false)
  rescue Exception => e
    warn "#{file}: #{e.class}"
    next
  end
  list.each do |name, source, run, target|
    next unless source.is_a?(String) && (parsed = Prism.parse(source)).success?

    edits = EDITS.fetch(kind).(parsed.value)
    next if edits.empty?

    made = source.b
    edits.each_with_index.sort_by { |(at, _, text), index| [-at, text.start_with?(")") ? -index : index] }.each { |(at, taken, text), _| made[at, taken] = text }
    made.force_encoding(source.encoding)
    next unless Prism.parse(made).success?

    rows << ["#{file.delete_prefix(root).delete_prefix("/test/probes/")}: #{name}", made, run, target]
  end
end
warn "#{kind}: #{rows.size} rows"
rows.each_slice((rows.size / (parts || 6).to_f).ceil).with_index do |part, at|
  File.write("#{out}/c#{at}_cases.rb", "CASES = Marshal.load(File.binread(#{"#{out}/c#{at}.bin".dump}))\n")
  File.binwrite("#{out}/c#{at}.bin", Marshal.dump(part))
end
