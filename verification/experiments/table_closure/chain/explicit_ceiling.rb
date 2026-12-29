# frozen_string_literal: true

require_relative "sibling_binding"

module Chain
  class ExplicitCeiling < SiblingBinding
    def self.bind(params,call)
      standard = Binding.match(params,call)
      return super unless Hash === standard
      standard.transform_values { |kind,node| node if kind == :actual }
    end

    def self.category(n,labels)
      return :absent if n.zero?
      return :unsupported if labels.empty?
      explicit = labels.reject { |_,tag| tag == :omitted }
      return :omitted if explicit.empty?
      matched = explicit.select { |kind,_| kind == :match }
      return :other if matched.empty?
      matched.any? { |_,tag| tag != :unknown } ? :literal : :unknown
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,_,entries,_,known,_|
        graph,ids,_,_,missing = data[i]
        model = Minimum.new(graph)
        open = (model.inputs.keys.to_set & (ids - missing)) - known
        parameters = open.grep(/^p:/).to_set
        statuses = parameters.to_h { |id| [id,:unmapped] }
        scan = new
        root = roots[i]
        Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
          scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
        end
        scan.inspect_sites(tables[i],parameters) { |id,n,labels| statuses[id] = category(n,labels) }
        yield i,scan,statuses,known if block_given?
        statuses.each { |id,label| groups[label] << [i,id] }
        {any: %i[other literal unknown],matched: %i[literal unknown],tagged: [:literal]}.each do |k,labels|
          grants = statuses.select { |_,v| labels.include?(v) }.keys.to_set
          extra = (model.close(known | (open - parameters) | grants) & parameters) - grants
          {direct: grants,extra: extra,focus: grants & entries.values.flatten,remaining: parameters - grants - extra}.each do |part,keys|
            groups[[k,part]].merge(keys.map { |id| [i,id] })
          end
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::ExplicitCeiling.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
