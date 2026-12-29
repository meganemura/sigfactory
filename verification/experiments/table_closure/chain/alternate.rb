# frozen_string_literal: true

require_relative "view_inputs"

module Chain
  class Alternate < ViewInputs
    def self.associations(tree, modules)
      result = {}
      ResponseRoute.nodes(tree).grep(Prism::ClassNode).each do |klass|
        next unless klass.body.is_a?(Prism::StatementsNode)
        scope = klass.constant_path.slice.delete_prefix("::")
        declarations = klass.body.body.grep(Prism::CallNode)
        names = declarations.filter_map do |node|
          next unless node.name == :belongs_to && !node.receiver && !node.block
          args = node.arguments&.arguments
          args.first.unescaped if args&.one? && args.first.is_a?(Prism::SymbolNode)
        end
        declarations.select { _1.name == :validate && !_1.receiver && _1.block.is_a?(Prism::BlockNode) }.each do |node|
          ResponseRoute.nodes(node.block).grep(Prism::CallNode).each do |read|
            next if read.receiver || read.arguments || read.block || !names.include?(read.name.to_s)
            kind, owner, = FieldLookup.first(modules, [scope, false, read.name.to_s])
            result[read] = kind == :gem && owner.first == "::#{scope}::GeneratedAssociationMethods"
          end
        end
      end
      result
    end

    def forwarded(expr, caller)
      return unless caller && expr.is_a?(Prism::LocalVariableReadNode)
      method = defs.fetch(caller).first
      levels = ResponseRoute.nodes(method).count do |n|
        (n.is_a?(Prism::BlockNode) || n.is_a?(Prism::LambdaNode)) &&
          n.location.start_offset <= expr.location.start_offset && n.location.end_offset >= expr.location.end_offset
      end
      return unless levels == expr.depth
      return unless method.parameters&.requireds&.any? { _1.is_a?(Prism::RequiredParameterNode) && _1.name == expr.name }
      return if ResponseRoute.nodes(method).any? do |node|
        (node.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && node.name == expr.name) ||
          (node.is_a?(Prism::CallNode) && %i[eval binding local_variable_set].include?(node.name))
      end
      parameter_id(caller, expr.name)
    end

    def audit_inputs(tree, root, modules, routes = slots)
      associations = Alternate.associations(tree, modules)
      counts = Hash.new(0)
      challenge(tree, root, modules, routes) do |_, _, expected, fields|
        check_tree(tree, calls_for(expected.keys), expected) do |_, status, expr, caller|
          next if status == :same_field
          if associations[expr]
            counts[:association] += 1
          elsif (id = forwarded(expr, caller))
            counts[:forwarded] += 1
            inputs = { id => fields }
            check_tree(tree, calls_for([id]), inputs).each { |row| counts[row[1]] += 1 }
            views = inspect_views(root, inputs)
            counts[:views] += views[:same_name]
            counts[:unresolved] += views.fetch(:parse_failed, 0) + views.fetch(:different, 0) +
                                   views.fetch(:written, 0) + views.fetch(:other, 0)
          else
            counts[:unresolved] += 1
          end
        end
      end
      counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  root, project = ARGV
  scan = Chain::Alternate.new.initialize_mode([:branch, :short_circuit])
  tree = Prism.parse(Input.read(root)).value
  scan.scan(tree)
  scan.index_files(root, project)
  modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  scan.converge(modules)
  p scan.audit_inputs(tree, root, modules)
end
