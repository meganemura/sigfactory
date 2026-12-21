# frozen_string_literal: true

require_relative "stringify_callers"

module VerifiedChanges
  class RestReceivers < StringifyCallers
    def self.stable?(method, name)
      !method.breadth_first_search do |node|
        (node.respond_to?(:name) && node.name == name && node.type.to_s.match?(/write|target/)) ||
          node.is_a?(Prism::MatchWriteNode) ||
          (node.is_a?(Prism::CallNode) && %i[binding eval local_variable_set].include?(node.name))
      end
    end

    def self.trace(method, read, ancestors)
      owner = ancestors.reverse.find { _1.is_a?(Prism::ClassNode) }
      return [] unless owner && owner.body.is_a?(Prism::StatementsNode) && !method.receiver
      defs = owner.body.body.grep(Prism::DefNode).reject(&:receiver)
      return [] unless defs.include?(method) && defs.count { _1.name == method.name } == 1
      params = method.parameters.compact_child_nodes
      return [] unless params.all? { _1.is_a?(Prism::RequiredParameterNode) } &&
                       params.first.name == read.receiver.name && stable?(method, read.receiver.name)
      paths = []
      defs.each do |outer|
        rest = outer.parameters&.rest
        next unless rest.is_a?(Prism::RestParameterNode) && rest.name && outer.parameters.compact_child_nodes.one?
        next unless stable?(outer, rest.name)
        GeneratedConstructors.walk(outer) do |call, parents|
          next unless call.is_a?(Prism::CallNode) && call.name == method.name && !call.receiver && !call.block
          args = call.arguments&.arguments
          next unless args && args.size == params.size && args.none? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
          arg = args.first
          next unless arg.is_a?(Prism::LocalVariableReadNode) && stable?(outer, arg.name)
          next if parents.any? { |n| n.is_a?(Prism::LambdaNode) || (n.is_a?(Prism::DefNode) && !n.equal?(outer)) ||
                                      n.is_a?(Prism::ClassNode) || n.is_a?(Prism::ModuleNode) }
          blocks = parents.grep(Prism::BlockNode)
          next unless blocks.size == arg.depth + 1
          block = blocks.first
          next unless block.parameters.is_a?(Prism::BlockParametersNode)
          binding = block.parameters.parameters
          next unless binding&.compact_child_nodes&.one? && binding.requireds.first.is_a?(Prism::RequiredParameterNode) &&
                      binding.requireds.first.name == arg.name
          iterator = parents[parents.index(block) - 1]
          next unless iterator.is_a?(Prism::CallNode) && iterator.name == :each && !iterator.arguments &&
                      iterator.receiver.is_a?(Prism::LocalVariableReadNode) && iterator.receiver.name == rest.name
          paths << [outer.name, arg.depth]
        end
      end
      paths
    end

    def self.verify_depths(depths)
      return if depths.empty?
      code = +"import RestReceiver\nopen RestReceiver\n"
      depths.each_with_index do |depth, i|
        raise Unknown, "invalid depth" unless depth.is_a?(Integer) && depth.between?(0, 32)
        frames = Array.new(depth) { |j| "v#{j}" }
        args = (frames + ["item"]).join(" ")
        code << <<~LEAN
          theorem path#{i} {α : Type} (#{args} : α) (items tail : List α)
              (n : Nat) (hit : items[n]? = some item) (P : α → Prop) (ok : ∀ x ∈ items, P x) :
              ∃ x, receiver ([#{frames.join(', ')}] ++ [item]) #{depth} tail = some x ∧ P x :=
            propagate items n item hit [#{frames.join(', ')}] [] tail P ok
        LEAN
      end
      Constructor.verify(code, models: ReaderContracts::MODELS + %w[StringifyDelta StringifyCaller RestReceiver])
    end

    def self.inventory(root)
      paths = []
      scan(root) { |method, read, parents| paths.concat(trace(method, read, parents)) }
      verify_depths(paths.map(&:last))
      names = paths.map(&:first).uniq
      sites = 0
      unless names.empty?
        Dir.glob("{app,lib}/**/*.rb", base: root).each do |file|
          GeneratedConstructors.walk(Prism.parse_file(File.join(root, file)).value) do |node, _|
            sites += 1 if node.is_a?(Prism::CallNode) && names.include?(node.name)
          end
        end
      end
      { app: File.basename(root), path_depths: paths.map(&:last).tally, incoming_name_matches: sites }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::RestReceivers.inventory(_1) })
end
