# frozen_string_literal: true

require_relative "finder_bytecode"

module VerifiedChanges
  class FinderConstant < FinderBytecode
    # The nesting must come from the definition site, not a split class name.
    def self.with_evidence(controller, nesting, path, model)
      return false unless nesting.first.equal?(controller) && nesting.all? { _1.is_a?(Module) }
      return false unless model.is_a?(Class) && path.any?
      ids = {}.compare_by_identity
      ids[model] = 1
      hops = []
      owner = 0
      scopes = (nesting + controller.ancestors).uniq
      path.each_with_index do |name, index|
        slots = []
        hit = nil
        scopes.each do |scope|
          if scope.autoload?(name, false)
            slots << "none"
            break
          elsif !scope.const_defined?(name, false)
            slots << "some .miss"
            next
          elsif index.positive? && !scope.constants(false).include?(name)
            slots << "some .blocked"
            break
          end
          hit = scope.const_get(name, false)
          break unless hit.is_a?(Module)
          slots << "some (.body #{ids[hit] ||= ids.size + 1})"
          break
        end
        return false unless hit.is_a?(Module)
        hops << "(#{owner}, [#{slots.join(', ')}])"
        owner = ids.fetch(hit)
        scopes = [hit] # No inherited qualified lookup in this fragment.
      end
      return false unless owner == 1
      yield hops
    end

    def self.matches?(controller, nesting, path, model)
      with_evidence(controller, nesting, path, model) do |hops|
        code = <<~LEAN
          import FinderConstant
          open FinderConstant
          def evidence : List Hop := [#{hops.join(', ')}]
          theorem selected (chains) (valid : fits evidence chains) :
              walk chains 0 = some 1 := sound valid (by decide)
        LEAN
        Constructor.verify(code, models: %w[Lookup PartialLookup FinderConstant])
        true
      end
    end

    def self.bind(controller, routes, node, nesting:, model:)
      body = source(node)
      return unless body
      base, sends = body.receiver
      return unless base.first == :constant && sends.empty?
      return unless matches?(controller, nesting, base.drop(1), model)
      capture(controller, routes, node)
    end

    def self.inventory(root)
      counts = Hash.new(0)
      measure(root) do |node|
        next unless key(node)
        body = source(node)
        if body
          base, sends = body.receiver
          counts[if base.first != :constant then :field
                 elsif sends.any? then :sends
                 elsif base.size == 2 then :simple
                 else :qualified
                 end] += 1
        else
          counts[:unsupported] += 1
        end
      end
      { app: File.basename(root), reads: counts }
    end
  end
end

puts JSON.pretty_generate(ARGV.map { VerifiedChanges::FinderConstant.inventory(_1) }) if $PROGRAM_NAME == __FILE__
