# frozen_string_literal: true

require_relative "constant_results"

module Chain
  # Supply candidate bodies only. NormalResults still requires the active
  # owner, side, original name, pinned file and start line before use.
  class CoordinateResults < ConstantResults
    attr_reader :recovered

    def initialize(table,late)
      super
      @extra = {}.compare_by_identity
      @recovered = {}
    end

    def declarations(node,owner="",singleton=false,out=[])
      super
      return out unless Prism::ProgramNode===node
      counts = ResponseRoute.nodes(node).grep(Prism::DefNode).map { |d| [d.location.start_line,d.name] }.tally
      candidates(node,"").each do |key,body,kind|
        next unless counts[[body.location.start_line,body.name]]==1
        next if out.any? { |k,_| k==key }
        entry = lookup(key.first.delete_prefix("::"),key[1],key.last)
        next unless entry && entry[0]==key.first.delete_prefix("::") && entry[1]==key[1]
        info = entry.last
        next unless Array===info && info[1..]==[body.location.start_line,key.last]
        out << [key,body]
        @extra[body] = kind
      end
      out
    end

    def candidates(node,owner,out=[])
      return out unless node
      case node
      when Prism::ProgramNode,Prism::StatementsNode
        node.compact_child_nodes.each { |n| candidates(n,owner,out) }
      when Prism::ModuleNode,Prism::ClassNode
        path = node.constant_path.slice
        return out unless path.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
        return out if !owner.empty? && path.include?("::") && !path.start_with?("::")
        name = path.start_with?("::") ? path : "#{owner}::#{path}"
        candidates(node.body,name,out)
        return out unless Prism::ModuleNode===node && Prism::StatementsNode===node.body
        statements = node.body.body
        copies = statements.grep(Prism::CallNode).select { |c| c.name==:module_function && !c.receiver && !c.block }
        statements.grep(Prism::DefNode).each do |d|
          next if d.receiver
          next unless copies.any? { |c| c.arguments ? c.arguments.arguments.any? { |a| Prism::SymbolNode===a && a.unescaped==d.name.to_s } : c.location.start_offset<d.location.start_offset }
          out << [[name,true,d.name.to_s],d,:module_copy]
        end
        statements.grep(Prism::CallNode).each do |c|
          next unless c.name==:class_methods && !c.receiver && !c.arguments && Prism::BlockNode===c.block
          next unless Prism::StatementsNode===c.block.body
          c.block.body.body.grep(Prism::DefNode).each do |d|
            out << [["#{name}::ClassMethods",false,d.name.to_s],d,:concern] unless d.receiver
          end
        end
      end
      out
    end

    def summarize(body,key,host,eigen,depth)
      if (kind = @extra[body])
        (@recovered[@current] ||= Set.new) << kind
        @needs << :coordinate_body
      end
      super
    end

    def proof(id)
      result = super
      throw :stop,:unused unless @needs.include?(:coordinate_body)
      result
    end
  end
end
