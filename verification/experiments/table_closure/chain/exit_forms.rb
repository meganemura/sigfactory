# frozen_string_literal: true

require "prism"

module Chain
  # Edits use byte offsets and never change line numbers. Inputs are
  # for static checking only. A changed answer is not itself a proof.
  class ExitForms
    CONTROL = %i[if_node unless_node case_node return_node and_node or_node begin_node rescue_modifier_node].freeze
    STOP = %i[return_node break_node next_node redo_node retry_node].freeze
    attr_reader :edits

    def initialize
      @edits = []
    end

    def replace(node,text)
      throw :unsafe if node.slice.count("\n")!=text.count("\n")
      edits << [node.location.start_offset,node.location.end_offset,text]
    end

    def explicit(node)
      case node
      when Prism::StatementsNode then explicit(node.body.last)
      when Prism::IfNode, Prism::UnlessNode
        # Modifiers and ternaries require a single enclosing expression.
        ending = node.end_keyword_loc
        if ending && node.location.start_offset < node.statements&.location&.start_offset.to_i
          explicit(node.statements)
          other = Prism::IfNode===node ? node.subsequent : node.else_clause
          if other
            explicit(other)
          else
            edits << [ending.start_offset,ending.start_offset,"else; return nil; "]
          end
        else
          wrap(node)
        end
      when Prism::CaseNode
        node.conditions.each { |arm| explicit(arm.statements) }
        if node.else_clause
          explicit(node.else_clause)
        else
          pos = node.end_keyword_loc.start_offset
          edits << [pos,pos,"else; return nil; "]
        end
      when Prism::ElseNode then explicit(node.statements)
      when Prism::BeginNode
        explicit(node.else_clause || node.statements)
        handler = node.rescue_clause
        while handler
          explicit(handler.statements)
          handler = handler.subsequent
        end
      when nil then throw :unsafe
      else wrap(node)
      end
    end

    def wrap(node)
      return if STOP.include?(node.type)
      replace(node,"return (#{node.slice})")
    end

    # Only a final pair of sibling statements, with no binding that
    # would be parsed differently when its condition moves first.
    def joined(body)
      return unless Prism::StatementsNode===body && body.body.size>=2
      guard,tail = body.body.last(2)
      return unless Prism::IfNode===guard || Prism::UnlessNode===guard
      return if guard.end_keyword_loc || !guard.statements&.body&.one?
      ret = guard.statements.body.first
      return unless Prism::ReturnNode===ret
      args = ret.arguments&.arguments || []
      return if args.size>1 || Prism::SplatNode===args.first
      return if guard.slice.include?("\n") || guard.predicate.location.start_offset<=ret.location.start_offset
      return if nodes(guard).any? { |n| n.type.to_s.match?(/write|target|match|block|lambda/) }
      return if STOP.include?(tail.type)
      word = Prism::IfNode===guard ? "if" : "unless"
      replace(guard,"#{word} (#{guard.predicate.slice}); (#{args.first&.slice || 'nil'}); else")
      replace(tail,"(#{tail.slice}); end")
    end

    def nodes(root)
      queue = [root]
      queue.each { |n| queue.concat(n.compact_child_nodes) }
      queue
    end

    def plan(defn,mode)
      edits.clear
      return [] if !defn.body || defn.equal_loc
      parts = nodes(defn)
      return [] if parts.any? { |n| n!=defn && %i[def_node class_node module_node singleton_class_node].include?(n.type) }
      return [] if parts.any? { |n| n.respond_to?(:opening_loc) && n.opening_loc&.slice&.start_with?("<<") }
      catch(:unsafe) do
        mode==:joined ? joined(defn.body) : explicit(defn.body)
        return edits.dup
      end
      []
    end

    def self.edit(text,changes)
      buf = text.b
      boundary = buf.bytesize
      changes.sort.reverse_each do |start,finish,body|
        raise "overlap" unless finish<=boundary
        buf[start...finish] = body.b
        boundary = start
      end
      buf.force_encoding(text.encoding)
      return unless buf.valid_encoding? && buf.count("\n")==text.count("\n")
      buf if Prism.parse(buf).success?
    end
  end
end
