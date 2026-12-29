# frozen_string_literal: true

require_relative "entry_stores"
require_relative "allocation_pool"
require_relative "indirect_tuples"

module Chain
  module EntryRoutes
    def self.route(key,call,params,view)
      kind = IndirectTuples.candidate(key,call)
      if kind
        return :shape unless Hash === Binding.match(params,call)
        return kind if kind != :name
        return view ? :view : :ruby
      end
      args = call.arguments&.arguments || []
      args.each_with_index do |arg,j|
        next unless Prism::SymbolNode === arg || Prism::StringNode === arg
        next unless arg.unescaped == key.last
        return :forward if j.zero? && %i[send public_send __send__ method public_method].include?(call.name)
        return :registration if call.name.to_s.match?(/\A(before_|after_|around_|delegate\z|alias_method\z|helper_method\z|rescue_from\z)/)
        return :mention
      end
      nil
    end

    def self.report(data,roots,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      skipped = 0
      supplies = Hash.new { |h,k| h[k] = Set.new }
      EntryStores.report(data,roots,projects) do |i,scan,entries,_|
        names = scan.defs.values.flatten.flat_map { |d| ResponseRoute.nodes(d).grep(Prism::CallNode).map(&:name) }.to_set
        sites = Dir.glob("#{roots[i]}/{app,config,lib}/**/*.{rb,rake,erb}").flat_map do |path|
          next [] if File.symlink?(path) || path.include?("/vendor/")
          if path.end_with?(".erb")
            ViewLimits.calls(File.read(path)).map { |c| [c,true] }
          else
            tree = Prism.parse_file(path)
            unless tree.success?
              skipped += 1
              next []
            end
            ResponseRoute.nodes(tree.value).grep(Prism::CallNode).map { |c| [c,false] }
          end
        end
        scan.defs.each do |key,rows|
          ids = entries.fetch(scan.method_id(key),[])
          next unless ids.size > 1 && rows.one?
          next if names.include?(key.last == "initialize" && !key[1] ? :new : key.last.to_sym)
          labels = sites.filter_map do |call,view|
            params = rows.first.parameters
            label = route(key,call,params,view)
            if %i[ruby view job constructor].include?(label)
              actuals = Binding.match(params,call).filter_map do |name,(mode,node)|
                id = scan.parameter_id(key,name)
                [[i,id],node] if mode == :actual && ids.include?(id)
              end
              if actuals.size >= 2
                supplies[label].merge(actuals.map(&:first))
                literals = actuals.select { |_,node| AllocationPool::LITERALS.key?(node.type) }
                supplies[:literal_pair].merge(literals.map(&:first)) if literals.size >= 2
              end
            end
            label
          end.uniq.sort
          groups[labels].merge(ids.map { |id| [i,id] })
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,v| p [k,v.map { |i,id| [i,SignatureFloor.method_key(id)] }.uniq.size,CohortCurve.counts(v,masks)] }
      supplies.each { |k,v| p [k,CohortCurve.counts(v,masks)] }
      p skipped_ruby: skipped
    end
  end
end
if $PROGRAM_NAME == __FILE__
  inputs = ARGV.each_slice(3).to_a
  runs = inputs.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::EntryRoutes.report(data,inputs.map(&:first),inputs.map(&:last))
end
