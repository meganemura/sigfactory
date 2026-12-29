# frozen_string_literal: true

require_relative "residual_boundaries"
require_relative "call_shapes"
require_relative "joint_definitions"

module Chain
  class ResidualSends < CallShapes
    def edge(target,kind,key,expr,requires = [])
      start = graph.rows.fetch(target,[]).size
      result = super
      if Prism::CallNode === expr
        @origins ||= {}.compare_by_identity
        (@lexical ||= {}.compare_by_identity)[expr] ||= key
        graph.rows.fetch(target).drop(start).each { |e| @origins[e] ||= expr if e.stop }
      end
      result
    end

    def lexical(call) = @lexical[call]

    def terminal(edge,key,requests)
      return @origins[edge] unless edge.requires.include?(:free_result)
      matches = requests.fetch(key,[]).select { |req| req.first == edge.source }
      call_sites(matches.first)&.last if matches.one?
    end

    def self.report(pairs,projects,tables)
      runs,scans = pairs.map { collect_flow(*_1) }.transpose
      data = MemoSources.connect(PaidLimits.prepare(runs),runs)
      indexes = tables.map do |table|
        index = Hash.new { |h,k| h[k] = [] }
        table.each_value do |mod|
          %w[methods own].each { |side| mod.fetch(side).each { |name,info| index[name] << info } }
        end
        index
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      shared = Hash.new { |h,k| h[k] = Set.new }
      ResidualOrigins.report(data,projects) do |i,id,edges,known,independent,raw|
        sends = edges.select { |e| ResidualBoundaries.family(e.last) == :send }
        next if sends.empty?
        calls = sends.map do |key,j,_|
          edge = data[i].first.rows.fetch(key).reject { |e| e.kind == :gate }.fetch(j)
          scans[i].terminal(edge,key,runs[i][5])
        end
        states = calls.map do |call|
          next :unmapped unless call
          name = call.name.to_s
          entries = indexes[i][name]
          status = JointDefinitions.status(entries,name)
          shared[[i,entries.first]] << [i,id] if status == :single
          status
        end
        kind = %i[unmapped absent opaque multiple single].find { |s| states.include?(s) }
        groups[kind] << [i,id]
        yield i,id,calls,indexes[i],kind,scans[i],known,independent,raw if block_given?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      repeated = shared.values.select { |ids| ids.size > 1 }
      p repeated.map(&:size).tally,CohortCurve.counts(repeated.reduce(Set.new,:|),masks)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::ResidualSends.report(triples.map { _1.take(2) },triples.map { _1[1] },tables)
end
