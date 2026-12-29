# frozen_string_literal: true

require_relative "opaque_chains"

module Chain
  class OpaqueInputs
    def self.root(call,scan)
      first = OpaqueChains.path(call).first
      key = scan.lexical(call)
      form = OpaqueReceivers.receiver(first,key).first
      return [form,nil] unless %i[field local].include?(form)
      return [:scope,nil] unless key && scan.defs.fetch(key,[]).one?
      recv = first.receiver
      return key[1] ? [:class_field,nil] : [:field,scan.field(key,recv.name)] if form == :field
      node = scan.defs[key].first
      parts = ResponseRoute.nodes(node)
      writes = parts.select { |n| n.class.name.match?(/LocalVariable.*(?:Write|Target)Node/) && n.name == recv.name }
      return [:written,nil] unless writes.empty?
      return [:local,nil] unless node.parameters&.requireds&.any? { |p| Prism::RequiredParameterNode === p && p.name == recv.name }
      return [:shadow,nil] if parts.any? { |n| Prism::BlockNode === n || Prism::LambdaNode === n || (Prism::DefNode === n && n != node) }
      [:parameter,scan.parameter_id(key,recv.name)]
    end

    def self.report(pairs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      any = Hash.new { |h,k| h[k] = Set.new }
      OpaqueReceivers.report(pairs,projects,tables) do |i,id,calls,scan,_,known,independent|
        states = calls.map do |call|
          kind,key = root(call,scan)
          level = if key
                    independent.include?(key) ? :base : known.include?(key) ? :paid : :open
                  end
          any[kind] << [i,id]
          [kind,level]
        end.uniq
        groups[states.one? ? states.first : :mixed] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p any.transform_values(&:size)
    end
  end
end
