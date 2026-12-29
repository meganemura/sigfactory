# frozen_string_literal: true

require_relative "nil_sites"

# Restrict this trial to a single fixture read in a direct setup statement.
# Never refine the field outside the marked test uses.
module SetupReads
  BASE = "::ActiveSupport::TestCase"
  module_function

  def declared(calls, node, target)
    return unless node.is_a?(Prism::CallNode) && !node.receiver
    hits = calls.select do |call|
      call["method_name"] == node.name.to_s &&
        call["start"].values_at("line", "column") == ResponseRoute.key(node).take(2)
    end
    return unless hits.one?
    row = hits.first
    row["return_type"] if row["kind"] == "typed" && row["receiver_type"] == "self" &&
                          row["method_decls"] == [target]
  end

  # Traverse only callbacks whose receiver and invocation have been reviewed.
  def assertion_terms(node, calls)
    case node
    when Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode,
         Prism::ModuleNode, Prism::SingletonClassNode
      return []
    when Prism::CallNode
      if node.block && %i[assert_difference assert_no_difference].include?(node.name) &&
         declared(calls, node, "::ActiveSupport::Testing::Assertions##{node.name}") &&
         node.block.is_a?(Prism::BlockNode)
        first = node.arguments&.arguments&.first
        parts = [node.block.body]
        parts << first.body if first.is_a?(Prism::LambdaNode)
        return parts.compact.flat_map { assertion_terms(_1, calls) }
      end
    end
    [node] + node.compact_child_nodes.flat_map { assertion_terms(_1, calls) }
  end

  def candidates(source, calls, locations, assertions: false)
    parsed = Prism.parse(source)
    raise "Invalid test source" unless parsed.success?
    nodes = ResponseRoute.nodes(parsed.value)
    fields = nodes.select { _1.class.name.start_with?("Prism::InstanceVariable") }
    writes = fields.reject { _1.is_a?(Prism::InstanceVariableReadNode) }.group_by(&:name)
    nodes.grep(Prism::ClassNode).flat_map do |klass|
      statements = klass.body&.body
      next [] unless statements.is_a?(Array)
      known = {}
      statements.flat_map do |stmt|
        next [] unless stmt.is_a?(Prism::CallNode) && stmt.block.is_a?(Prism::BlockNode) &&
                       stmt.block.body.is_a?(Prism::StatementsNode)
        if stmt.name == :setup && !stmt.arguments && declared(calls, stmt, "#{BASE}.setup")
          stmt.block.body.body.grep(Prism::InstanceVariableWriteNode).each do |write|
            next unless writes.fetch(write.name).one?
            rhs = write.value
            next unless rhs.is_a?(Prism::CallNode) && !rhs.block
            args = rhs.arguments&.arguments
            next unless args&.one? && args.first.is_a?(Prism::SymbolNode) && args.first.value != "reload"
            type = declared(calls, rhs, "#{BASE}##{rhs.name}")
            next unless type&.match?(/\A::[A-Z]\w*(?:::[A-Z]\w*)*\z/)
            known[write.name] = [type, write.location.start_line]
          end
          next []
        end
        next [] unless stmt.name == :test && declared(calls, stmt, "#{BASE}.test")
        stmt.block.body.body.flat_map do |s|
          terms = assertions ? assertion_terms(s, calls) : ResponseRoute.nodes(s)
          next [] if terms.any? { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) ||
                                   _1.is_a?(Prism::DefNode) || _1.is_a?(Prism::ClassNode) }
          terms.grep(Prism::CallNode).filter_map do |call|
            read = call.receiver
            next unless read.is_a?(Prism::InstanceVariableReadNode) && known.key?(read.name) &&
                        call.message_loc && !call.safe_navigation?
            loc = call.message_loc
            row = locations[[loc.start_line, loc.start_character_column]]
            next unless row && row["nullable"] && row["kind"] == "Prism::InstanceVariableReadNode"
            type, line = known.fetch(read.name)
            original = calls.select do |c|
              c["kind"] == "no_method" && c["method_name"] == call.name.to_s &&
                c["start"].values_at("line", "column") == [read.location.start_line, read.location.start_character_column]
            end
            next unless original.one? && original.first["receiver_type"] == "(#{type} | nil)"
            { id: row.fetch("id"), type: type, field: read.name, setup: line, read: read.location, message: loc, method: call.name.to_s }
          end
        end
      end
    end
  end

  def plan(project, files, sites, assertions: false)
    targets = sites.group_by { _1.fetch("site").split(":").first }
    files.filter_map do |file|
      path = file.fetch("path")
      next unless file["status"] == "typed" && targets.key?(path)
      next unless path.match?(%r{\Atest/[\w./-]+\.rb\z}) && !path.split("/").include?("..")
      locations = targets.fetch(path).group_by { _1.fetch("site").split(":").drop(1).map(&:to_i) }
      locations = locations.select { |_, v| v.one? }.transform_values(&:first)
      matches = candidates(File.read(File.join(project, path)), file.fetch("calls"), locations, assertions: assertions)
      [path, matches] unless matches.empty?
    end.to_h
  end
end

if $PROGRAM_NAME == __FILE__
  project, report, rows, flag = ARGV
  files = JSON.parse(File.read(report)).fetch("files")
  result = SetupReads.plan(project, files, JSON.parse(File.read(rows)), assertions: flag == "--assertions")
  p files: result.size, reads: result.values.sum(&:size),
    writes: result.values.sum { |sites| sites.map { _1[:setup] }.uniq.size }
end
