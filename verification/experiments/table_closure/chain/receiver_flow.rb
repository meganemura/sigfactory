# frozen_string_literal: true

require_relative "allocation_pool"

module Chain
  class ReceiverFlow
    UNKNOWN = :unknown
    def self.root(request)
      slot,_,syntax = request
      return Set[UNKNOWN] if slot
      Set[AllocationPool::LITERALS.fetch(syntax,UNKNOWN)]
    end

    def self.steps(request,modules,values = root(request))
      request.last.map do |message|
        receivers = values
        values = Set[UNKNOWN]
        targets = receivers.map do |klass|
          next UNKNOWN if klass == UNKNOWN
          _,owner,info = FieldLookup.first(modules,["::#{klass}",false,message])
          owner && info[2] == message && info[1].is_a?(Integer) ? owner : UNKNOWN
        end.to_set
        [receivers,targets]
      end
    end

    def self.status(steps)
      return :unknown if steps.empty? || steps.any? { |values,_| values.empty? || values.include?(UNKNOWN) }
      return :indexed if steps.all? { |_,owners| owners.one? && !owners.include?(UNKNOWN) }
      :finite
    end

    def self.groups(project,row,run)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      graph,ids,_,fees = row
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }
        next if gates.empty?
        requests = run[5].fetch(id,[])
        mapped = requests.each_with_index.flat_map { |r,i| PathPrice.keys(id,i,r,false) }
        paths = requests.flat_map { |request| steps(request,modules,block_given? ? yield(request) : root(request)) }
        raise "Unexpected check" unless (mapped - gates).empty?
        (gates - mapped).each { paths << [Set[UNKNOWN],Set[UNKNOWN]] }
        [status(paths),paths]
      end
    end

    def self.report(groups)
      rows = groups.flatten(1)
      p rows: rows.map(&:first).tally
      p steps: rows.flat_map(&:last).map { |step| status([step]) }.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::ReceiverFlow.groups(pair.last,data[i],runs[i]) }
  Chain::ReceiverFlow.report(groups)
end
