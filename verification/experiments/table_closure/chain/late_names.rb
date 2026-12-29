# frozen_string_literal: true

require_relative "definition_inventory"

module Chain
  class LateNames < DefinitionInventory
    attr_reader :named, :leaks

    def initialize
      super
      @named = Set.new
      @leaks = Hash.new(0)
    end

    def read(path,label)
      parsed = Prism.parse_file(path)
      return leaks[:unreadable] += 1 unless parsed.success?
      @loaded ||= JSON.parse(File.read(File.join(@dir,"out/load.json")))[1].to_set
      visit(parsed.value,nil,!@loaded.include?(label.start_with?("/") ? label : "/runbox/app/#{label}"))
    rescue SystemCallError,ArgumentError,SystemStackError
      leaks[:unreadable] += 1
    end

    def inventory(dir,gems)
      @dir = dir
      super
    end

    def visit(node,owner,late)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        path = node.constant_path.slice
        owner = path.start_with?("::") ? path.delete_prefix("::") : [owner,path].compact.join("::")
      when Prism::DefNode
        target = node.receiver && !node.receiver.is_a?(Prism::SelfNode) ? node.receiver.slice.delete_prefix("::") : owner
        named << [target,node.name.to_s] if late
        late = true
      when Prism::BlockNode, Prism::LambdaNode
        late = true
      when Prism::SingletonClassNode
        owner = node.expression.slice.delete_prefix("::") unless node.expression.is_a?(Prism::SelfNode)
      when Prism::CallNode
        if late && %i[define_method define_singleton_method alias_method remove_method undef_method attr_writer attr_reader attr_accessor].include?(node.name)
          target = node.receiver && !node.receiver.is_a?(Prism::SelfNode) ? node.receiver.slice.delete_prefix("::") : owner
          args = node.arguments&.arguments || []
          args = args.take(1) unless node.name.to_s.start_with?("attr")
          args.each do |arg|
            if arg.is_a?(Prism::SymbolNode) || arg.is_a?(Prism::StringNode)
              named << [target,arg.unescaped]
              named << [target,arg.unescaped+"="] if %i[attr_writer attr_accessor].include?(node.name)
            else
              leaks[:computed] += 1
            end
          end
        elsif late && %i[eval instance_eval class_eval module_eval].include?(node.name)
          leaks[:eval] += 1
        end
      end
      node.compact_child_nodes.each { |child| visit(child,owner,late) }
    end
  end
end
