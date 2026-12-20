# frozen_string_literal: true

require "prism"

# A deliberately narrow source language for the pinned witness. Reject
# other uses of the constant even when their effect is unknown.
class ConstructorPath
  OWNER = "GitBranchnameGenerator"
  MODEL = "app/models/git_branchname_generator.rb"
  CALLER = "app/controllers/doc_methods_controller.rb"

  def initialize
    @events = []
    @definitions = 0
    @calls = 0
  end

  def inspect_file(path, text, program)
    mentions = text.scan(OWNER).size
    pending = [program]
    while (node = pending.pop)
      pending.concat(node.compact_child_nodes)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        raise "core reopening" if %i[Object BasicObject Class Kernel].include?(node.name)
        next unless node.name.to_s == OWNER

        unless path == MODEL && program.statements.body == [node] &&
               node.is_a?(Prism::ClassNode) && node.superclass.nil? &&
               node.constant_path.is_a?(Prism::ConstantReadNode)
          raise "constructor hierarchy"
        end
        methods = node.body&.body || []
        unless methods.all? { |m| m.is_a?(Prism::DefNode) && !m.receiver } &&
               methods.map(&:name) == %i[initialize branchname]
          raise "non-instance definition or class hook"
        end
        body = methods.first.body
        unless body.is_a?(Prism::StatementsNode) && body.body.map(&:slice) == ["@username = username", "@doc_path = doc_path"]
          raise "initializer body changed"
        end
        args = methods.first.parameters
        unless args && args.compact_child_nodes == args.keywords &&
               args.keywords.all? { _1.is_a?(Prism::RequiredKeywordParameterNode) } &&
               args.keywords.map(&:name) == %i[username doc_path]
          raise "initializer changed"
        end
        @definitions += 1
        mentions -= 1
        methods.each { @events << ".instanceDef" }
      when Prism::SingletonClassNode
        raise "singleton class"
      when Prism::DefNode
        raise "constructor override" if %i[new allocate].include?(node.name) && node.receiver
      when Prism::CallNode
        raise "dynamic definition" if %i[define_method define_singleton_method refine using class_eval module_eval instance_eval extend].include?(node.name)
        next unless path == CALLER && node.location.start_line == 12 && node.name == :new &&
                    node.receiver.is_a?(Prism::ConstantReadNode) && node.receiver.name.to_s == OWNER

        @calls += 1
        mentions -= 1
        @events << ".directNew"
      end
    end
    raise "unclassified constructor reference in #{path}" unless mentions.zero?
  end

  def events
    raise "expected one class and one direct call" unless @definitions == 1 && @calls == 1

    @events
  end
end
