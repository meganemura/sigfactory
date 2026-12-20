# frozen_string_literal: true

require "digest"
require_relative "../experiments/method_ast/substitutions"

module VerifiedChanges
  module GsubBang
    module_function

    RULE = {
      id: "gsub_to_gsub_bang/v2",
      theorem: "Substitution.verified",
      scope: "method_return_contents unless site specifies expression_contents",
      receiver_theorem: "Owned.change",
      premises: ["fresh interpolation or modeled allocator without publication", "ordinary String dispatch", "compatible Unicode encodings"]
    }.freeze

    def visit(node, tail = nil, &block)
      if node.is_a?(Prism::CallNode) && node.name == :gsub
        yield node, tail
      end
      if node.is_a?(Prism::DefNode) && node.body.is_a?(Prism::StatementsNode) && node.body.body.one?
        target = node.body.body.first
        node.compact_child_nodes.each do |child|
          if child.equal?(node.body)
            visit(target, node, &block)
          else
            visit(child, &block)
          end
        end
      else
        node.compact_child_nodes.each { visit(_1, &block) }
      end
    end

    def exclusion(call, method)
      return :block if call.block
      return :method_result_receiver if call.receiver.is_a?(Prism::CallNode)
      return :local_receiver if call.receiver.is_a?(Prism::LocalVariableReadNode)
      return :receiver_not_interpolation unless call.receiver.is_a?(Prism::InterpolatedStringNode)
      return :outside_direct_return unless method
      return :unsupported_selector unless call.message_loc&.slice == "gsub"
      nil
    end

    def scan(path, source, skipped)
      parsed = Prism.parse(source)
      raise ArgumentError, "cannot parse #{path}" unless parsed.success?
      proposals = []
      visit(parsed.value) do |call, method|
        reason = exclusion(call, method)
        if reason
          skipped[reason] += 1
        else
          proposals << [call.message_loc.end_offset, method.name, call.message_loc.start_line]
        end
      end
      return [] if proposals.empty?

      # Original byte offsets stay valid when inserting from right to left.
      proposals.sort!
      candidate = source.b
      proposals.reverse_each { |offset,| candidate.insert(offset, "!") }
      rows = Substitutions.compare(source, candidate.force_encoding(source.encoding)).fetch(:sites)
      raise "certificate count mismatch" unless rows.length == proposals.length
      digest = Digest::SHA256.hexdigest(source)
      rows.zip(proposals).filter_map do |row, (offset, name, line)|
        raise "certificate location mismatch" unless row[:method] == name && row[:line] == line
        unless row[:status] == :verified_change
          skipped[row[:reason] || row[:status]] += 1
          next
        end
        row.merge(file: path, sha256: digest, edit: { byte_offset: offset, insert: "!" })
      end
    end
  end
end
