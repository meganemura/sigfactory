# frozen_string_literal: true

require_relative "unsupplied_protocol"
require_relative "entry_continuation"

module Chain
  class ProtocolShapes
    def self.shape(node,call)
      return :unknown unless node
      args = call.arguments&.arguments || []
      return :unknown if call.safe_navigation? || call.attribute_write? ||
        args.any? { |a| Prism::SplatNode === a || Prism::ForwardingArgumentsNode === a }
      unless node.parameters
        return :unknown if args.any? { |a| Prism::KeywordHashNode === a }
        return args.empty? ? :accept : :reject
      end
      return :accept if SiblingBinding.bind(node.parameters,call)
      status = Binding.match(node.parameters,call)
      %i[arity unknown_keyword missing_keyword].include?(status) ? :reject : :unknown
    end

    def initialize(table,reader,scan)
      @table,@reader,@scan = table,reader,scan
      @cache = {}
    end

    def lookup(klass,call)
      kind,key,info = FieldLookup.first(@table,[klass,false,call.name.to_s])
      return :unknown unless key && info[2] == key.last
      @cache.fetch([key,info,call]) do |k|
        body = if kind == :gem
                 @reader.body(key,info)
               elsif kind == :app
                 @scan.recorded_body(key,info)
               end
        @cache[k] = self.class.shape(body,call)
      end
    end

    def self.report(data,roots,projects,tables)
      rows = data.map { {} }
      scans = []
      UnsuppliedUses.report(data,roots,projects,tables) do |i,scan,_,node,name,id,usage|
        next unless usage == :receiver
        scans[i] = scan
        rows[i][id] = EagerLimits.required(node.body).select do |call|
          EntryContinuation.local?(call.receiver,name)
        end
      end
      groups = Hash.new { |h,k| h[k] = Set.new }
      totals = Hash.new(0)
      rows.each_with_index do |entries,i|
        model = new(tables[i],PinnedDispatch.new(roots[i],projects[i]),scans[i])
        classes,masks = Ordinary.index(tables[i],entries.values.flatten.map { |c| c.name.to_s }.to_set)
        entries.each do |id,calls|
          next if calls.empty?
          mask = calls.map { |c| masks[c.name.to_s] }.reduce(:&)
          states = classes.each_with_index.filter_map do |klass,j|
            next unless mask[j] == 1
            verdicts = calls.map { |c| model.lookup(klass,c) }
            %i[reject unknown accept].find { |v| verdicts.include?(v) }
          end
          states.each { |v| totals[v] += 1 }
          kept = states.size - states.count(:reject)
          label = [states.size.clamp(0,2),kept.clamp(0,2),states.include?(:unknown),states.include?(:reject)]
          groups[label] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p totals
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::ProtocolShapes.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
