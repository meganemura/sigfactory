# frozen_string_literal: true

require_relative "terminal_support"
require_relative "normal_arms"

module Chain
  class TerminalExits
    def self.screen(node,types)
      return :nonlinear unless ResultGuards.single_exit?(node)
      allowed = types.include?("bool") ? types | %w[true false] : types
      tags = NormalArms.tags(node.body)
      return :outside unless (tags - NormalArms::UNKNOWN - allowed).empty?
      return :falsey_risk unless ((tags & NormalArms::FALSEY) - allowed).empty?
      tags.include?(:unknown) ? :open : :covered
    end

    def self.report(data,runs,projects,pairs)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      TerminalSupport.report(data,runs,projects,pairs) do |i,table,allowed,targets|
        scan = Source.new
        scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
        bodies = scan.defs.to_h { |key,nodes| [scan.method_id(key),nodes] }
        states = Hash.new { |h,id| h[id] = Set.new }
        table.support.each do |key,uses|
          relevant = uses & targets
          next if relevant.empty?
          raise unless allowed.include?(key)
          nodes = bodies.fetch(key,[])
          kind = if key.start_with?("p:") then :entry
                 elsif key.start_with?("v:") then :write
                 elsif !nodes.one? then :unknown
                 else screen(nodes.first,table.values.fetch(key)) end
          counts[kind] += 1
          relevant.each { |id| states[id] << kind }
        end
        raise unless states.keys.to_set == targets
        states.each { |id,kinds| groups[kinds.to_a.sort] << [i,id] }
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p counts
    end
  end
end
