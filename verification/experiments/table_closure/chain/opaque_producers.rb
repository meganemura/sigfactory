# frozen_string_literal: true

require_relative "opaque_receivers"
require_relative "residual_tails"

module Chain
  class OpaqueProducers < ResidualTails
    def self.producer(call,scan,table)
      inner = call.receiver
      return :chain if Prism::CallNode === inner.receiver
      key = scan.lexical(call)
      return :no_owner unless key
      dest = scan.origin(inner,key)
      return :dynamic unless dest
      return :constructor if inner.name == :new && dest.last == "initialize"
      kind,_,info = FieldLookup.first(table,dest)
      return :opaque unless %i[app gem].include?(kind) && info.last == dest.last
      info
    end

    def self.report(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      OpaqueReceivers.report(pairs,projects,tables) do |i,id,calls,scan,category|
        next unless category == :send
        states = calls.filter_map do |call|
          next unless Prism::CallNode === call.receiver
          source = producer(call,scan,tables[i])
          next source unless Array === source
          shape = cache[[i,source]] ||= lookup(source,dirs[i],gems[i])
          Array === shape ? :forward : shape
        end
        key = %i[chain no_owner dynamic opaque unknown unmatched].find { |s| states.include?(s) }
        groups[key || (states.uniq.one? ? states.first : :mixed)] << [i,id]
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::OpaqueProducers.report(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
