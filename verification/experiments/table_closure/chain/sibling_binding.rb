# frozen_string_literal: true

require_relative "formal_capture"
require_relative "entry_dispatch"

module Chain
  class SiblingBinding < EntryDispatch
    def self.bind(params,call)
      return unless params.posts.empty? && params.requireds.all? { |n| Prism::RequiredParameterNode === n }
      return if params.keyword_rest && !(Prism::KeywordRestParameterNode === params.keyword_rest)
      return if call.attribute_write? || call.safe_navigation?
      args = (call.arguments&.arguments || []).dup
      keywords = {}
      if Prism::KeywordHashNode === args.last
        return unless params.keyword_rest || params.keywords.any?
        args.pop.elements.each do |pair|
          return unless Prism::AssocNode === pair && Prism::SymbolNode === pair.key
          name = pair.key.unescaped.to_sym
          return if keywords.key?(name)
          keywords[name] = pair.value
        end
      end
      return if args.any? { |a| Prism::SplatNode === a || Prism::ForwardingArgumentsNode === a }
      positional = params.requireds + params.optionals
      return if args.size < params.requireds.size || (!params.rest && args.size > positional.size)
      return if !params.keyword_rest && (keywords.keys - params.keywords.map(&:name)).any?
      supplied = positional.map(&:name).zip(args).to_h.compact.merge(keywords.slice(*params.keywords.map(&:name)))
      (positional + params.keywords).to_h do |p|
        return unless supplied.key?(p.name) || p.respond_to?(:value)
        [p.name,supplied[p.name]]
      end
    end

    def inspect_sites(table,targets)
      @owners = {}.compare_by_identity
      defs.each { |k,rows| rows.each { |d| ResponseRoute.nodes(d).grep(Prism::CallNode).each { |c| @owners[c] = k } } }
      calls = @owners.keys.group_by(&:name)
      defs.each do |key,rows|
        next unless rows.one? && (params = rows.first.parameters)
        (params.requireds + params.optionals + params.keywords).each do |param|
          next unless param.respond_to?(:name)
          id = parameter_id(key,param.name)
          next unless targets.include?(id)
          name = key.last == "initialize" && !key[1] ? :new : key.last.to_sym
          sites = calls.fetch(name,[])
          labels = sites.filter_map do |call|
            binding = SiblingBinding.bind(params,call)
            next unless binding
            expr = binding.fetch(param.name)
            [destination(table,call,key),expr ? AllocationPool::LITERALS.fetch(expr.type,:unknown) : :omitted]
          end
          yield id,sites.size,labels
        end
      end
    end

    def self.report(data,roots,projects,tables)
      groups = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,base,_,_,known,_|
        _,ids,_,_,missing = data[i]
        targets = FormalCapture.partition(base,(ids-missing).to_set-known)[:sibling]
        scan = new
        root = roots[i]
        Dir.glob("#{root}/app/**/*.rb").reject { |f| f.include?("/vendor/") }.each do |file|
          scan.add_file(Prism.parse_file(file).value,file.sub(root,"/runbox/app"))
        end
        scan.inspect_sites(tables[i],targets) do |id,n,labels|
          key = n.zero? ? :absent : labels.empty? ? :unsupported : labels.uniq.sort_by(&:to_s)
          groups[key] << [i,id]
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |label,v| p [label,CohortCurve.counts(v,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(4).to_a
  runs = inputs.map { |root,project,*| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  tables = inputs.map { |_,_,probe,_| JSON.parse(File.read(File.join(probe,"out/table.json"))).fetch("modules") }
  Chain::SiblingBinding.report(data,inputs.map(&:first),inputs.map(&:last),tables)
end
