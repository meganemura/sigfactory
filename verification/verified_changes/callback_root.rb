# frozen_string_literal: true

require_relative "association_targets"

module VerifiedChanges
  class CallbackRoot < AssociationTargets
    STEPS = { keep: [:keep], set: [:set], clear: [:clear], halt: [],
              optional: %i[set keep], guarded: %i[set halt], uncertain: %i[set clear] }.freeze

    # A reviewed effect sequence, independent of name-based diagnostics.
    def self.verify_steps(steps)
      raise Unknown, "too many branches" if steps.count { STEPS.fetch(_1).size > 1 } > 8
      states = [false]
      terms = steps.map do |step|
        choices = STEPS.fetch(step)
        states = states.flat_map do |x|
          choices.reject { _1 == :halt }.map { |c| c == :keep ? x : c == :set }
        end.uniq
        case choices.size
        when 0 then ".halt"
        when 1 then ".#{choices.first}"
        else "(.either .#{choices.first} .#{choices.last})"
        end
      end
      accepted = states == [true]
      Constructor.verify(<<~LEAN, models: ["CallbackRoot"])
        import CallbackRoot
        open CallbackRoot
        def steps : List Step := [#{terms.join(', ')}]
        example : initialized steps = #{accepted} := by decide
        example : (run steps false).isEmpty = #{states.empty?} := by decide
        def checked := criterion steps
      LEAN
      states.empty? ? :unreachable : (accepted ? :initialized : :unproven)
    end

    def self.diagnose(trees, ivar)
      writers = []
      hooks = []
      trees.each do |tree|
        GeneratedConstructors.walk(tree) do |node, parents|
          if node.is_a?(Prism::CallNode) && %i[before_action prepend_before_action].include?(node.name)
            hooks.concat((node.arguments&.arguments || []).grep(Prism::SymbolNode).map(&:unescaped))
          end
          next unless node.respond_to?(:name) && node.name == ivar && node.type.to_s.match?(/write|target/)
          method = parents.reverse.find { _1.is_a?(Prism::DefNode) }
          guarded = parents.any? { _1.is_a?(Prism::IfNode) || _1.is_a?(Prism::UnlessNode) }
          writers << [method&.name&.to_s, guarded]
        end
      end
      { writes: writers.size, inside_if_or_unless: writers.count(&:last),
        hook_name_matches: writers.count { |name, _| hooks.include?(name) } }
    end

    def self.report_root(root)
      roots = []
      inventory(root) do |route, method, scope, _|
        next unless route == :indirect && selectors(method, scope) != :unknown
        assignment = method.body.body.grep(Prism::LocalVariableWriteNode).find { _1.name == scope.receiver.name }
        receiver = assignment.value.receiver.receiver
        roots << receiver.name if receiver.is_a?(Prism::InstanceVariableReadNode)
      end
      trees = Dir.glob("app/controllers/**/*.rb", base: root).map { Prism.parse_file(File.join(root, _1)).value }
      { app: File.basename(root), root_reads: roots.size, diagnostics: roots.uniq.map { diagnose(trees, _1) } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  puts JSON.pretty_generate(ARGV.map { VerifiedChanges::CallbackRoot.report_root(_1) })
end
