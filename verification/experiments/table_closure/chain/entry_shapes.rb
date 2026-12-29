# frozen_string_literal: true

require_relative "entry_stores"
require_relative "default_agreement"

module Chain
  module EntryShapes
    def self.classify(param,bindings)
      unless param.respond_to?(:value)
        return [param.type,:no_default] unless Prism::RequiredParameterNode === param || Prism::RequiredKeywordParameterNode === param
        matches = bindings.grep(Hash)
        return [param.type,:no_named_call] if bindings.empty?
        return [param.type,:no_match] if matches.empty?
        tags = matches.map { |args| AllocationPool::LITERALS[args.fetch(param.name).last.type] }.uniq
        status = if tags.include?(nil)
                   :unknown
                 elsif tags.one?
                   :one_tag
                 else
                   :multiple_tags
                 end
        return [param.type,status]
      end
      tag = AllocationPool::LITERALS.fetch(param.value.type,:unknown)
      [param.type,tag,DefaultAgreement.compare(param,bindings)]
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,scan,entries,kinds|
        singles = entries.values.select(&:one?).flatten.to_set
        calls = scan.defs.values.flatten.flat_map { |d| ResponseRoute.nodes(d).grep(Prism::CallNode) }.uniq.group_by(&:name)
        seen = Set.new
        scan.defs.each do |key,defs|
          next unless defs.one? && (params = defs.first.parameters)
          params.compact_child_nodes.each do |param|
            next unless param.respond_to?(:name) && param.name
            id = scan.parameter_id(key,param.name)
            next unless singles.include?(id)
            raise "Duplicate parameter" unless seen.add?(id)
            name = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
            bindings = calls.fetch(name,[]).map { |c| Binding.match(params,c) }
            label = classify(param,bindings)
            groups[[kinds[id],*label]] << [i,id]
          end
        end
        (singles - seen).each { |id| groups[:missing] << [i,id] }
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryShapes.report(data,inputs.map(&:first),inputs.map(&:last))
end
