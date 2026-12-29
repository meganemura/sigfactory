# frozen_string_literal: true

require_relative "residual_sends"
require_relative "field_lookup"
require_relative "base_premises"

module Chain
  class OpaqueReceivers
    def self.receiver(call,key)
      recv = call.receiver
      case recv
      when nil,Prism::SelfNode then [:self,key&.take(2)]
      when Prism::ConstantReadNode,Prism::ConstantPathNode then [:constant,[recv.slice,true]]
      when Prism::CallNode then [:send,nil]
      when Prism::LocalVariableReadNode then [:local,nil]
      when Prism::InstanceVariableReadNode then [:field,nil]
      else
        name = BasePremises::LITERAL[recv.type]
        name && name.start_with?("::") ? [:literal,[name,false]] : [:other,nil]
      end
    end

    def self.report(pairs,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      counts = Hash.new(0)
      ResidualSends.report(pairs,projects,tables) do |i,id,calls,index,kind,scan,known,independent,raw|
        next unless kind == :opaque
        counts[[calls.map { |c| index[c.name.to_s].count(0) }.max,2].min] += 1
        states = calls.map do |call|
          form,key = receiver(call,scan.lexical(call))
          next form unless key
          status,_,info = FieldLookup.first(tables[i],[*key,call.name.to_s])
          next :indexed if %i[app gem].include?(status) && info.last == call.name.to_s
          :unresolved
        end
        category = %i[send local field other self unresolved indexed].find { |s| states.include?(s) }
        groups[category] << [i,id]
        yield i,id,calls,scan,category,known,independent,raw if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::OpaqueReceivers.report(triples.map { _1.take(2) },triples.map { _1[1] },tables)
end
