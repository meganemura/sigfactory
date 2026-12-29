# frozen_string_literal: true

require_relative "root_limits"

module Chain
  class LookupLimits
    def self.index(modules,names)
      sites = Hash.new { |h,k| h[k] = Set.new }
      unknown = Set.new
      modules.each do |owner,row|
        %w[methods own].each do |side|
          row.fetch(side,{}).to_h.each do |name,info|
            next unless names.include?(name)
            if info.is_a?(Array) && info.first.is_a?(String) && info[1].is_a?(Integer) && info[2] == name
              sites[name] << [owner,side,info.first,info[1]]
            else
              unknown << name
            end
          end
        end
      end
      names.to_h do |name|
        entries = sites[name]
        kind = if entries.empty?
                 :absent
               elsif unknown.include?(name)
                 :opaque
               elsif entries.one?
                 :single
               elsif entries.map { _1.last(2) }.uniq.one?
                 :same_line
               else
                 :distinct
               end
        [name,kind]
      end
    end

    def self.classify(run,project, signatures: nil)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      demands = run[5]
      names = demands.values.flatten(1).flat_map(&:last).to_set
      classes = signatures ? signatures.call(modules,names) : index(modules,names)
      demands.to_h do |id, requests|
        pairs = requests.each_with_index.flat_map do |request,i|
          next [] unless request.first
          PathPrice.keys(id,i,request,false).zip(request.last.map { classes.fetch(_1) })
        end
        [id,pairs]
      end
    end

    def self.trials(data,groups)
      counts = groups.flat_map { _1.values.flatten(1).map(&:last) }.tally
      p counts
      counts.keys.to_h do |kind|
        selected = groups.map do |row|
          row.transform_values { |pairs| [kind, pairs.filter_map { |fee,k| fee if k == kind }] }
        end
        [kind,PaidLimits.measure(RootLimits.relax(data,selected,kind),nil)]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = runs.zip(pairs).map { |r,(_,p)| Chain::LookupLimits.classify(r,p) }
  Chain::PaidLimits.report(data, Chain::LookupLimits.trials(data,groups), pairs.map(&:last))
end
