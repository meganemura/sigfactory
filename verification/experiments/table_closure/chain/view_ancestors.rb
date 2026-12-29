# frozen_string_literal: true

require_relative "ancestor_entries"
require_relative "view_limits"
require_relative "field_lookup"

module Chain
  module ViewAncestors
    def self.report(data,tables)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          model = Minimum.new(row.first)
          roots = StopAncestry.roots(row.first,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch([:stop]).each do |id|
            origins = roots.fetch(id)
            next unless origins.map(&:last).uniq == [:no_visible_call]
            kinds = origins.map { |root,_| tables[i].fetch(root,:unmatched) }.uniq
            counts[kinds.one? ? kinds.first : :mixed] += 1
          end
        end
      end
      p counts
    end
    # Aggregates include downstream targets.
    def self.screen(root,modules)
      sites = Dir.glob(File.join(root,"app/views/**/*.erb")).flat_map do |path|
        next [] if File.symlink?(path) || path.include?("/vendor/")
        ViewLimits.calls(File.read(path))
      end.group_by { |call| call.name.to_s }
      scan = Source.new
      scan.scan(Prism.parse(Input.read(root)).value)
      helpers = modules.keys.grep(/(?:Helpers?|ActionView::Base)\z/)
      results = {}
      scan.defs.each do |key,defs|
        params = defs.first.parameters
        next unless params
        calls = sites.fetch(key.last,[])
        next if calls.empty?
        matches = calls.select { |c| defs.one? && Binding.match(params,c).is_a?(Hash) }
        status = if matches.empty?
                   :shape
                 elsif matches.none? { |c| !c.receiver || Prism::SelfNode === c.receiver }
                   :explicit_only
                 elsif helpers.any? { |owner| FieldLookup.first(modules,[owner,false,key.last])[1] == key }
                   :helper
                 else
                   :no_witness
                 end
        params.requireds.each do |param|
          next unless param.respond_to?(:name)
          kind = status
          if status == :helper
            actuals = matches.filter_map do |call|
              next if call.receiver && !(Prism::SelfNode === call.receiver)
              Binding.match(params,call).fetch(param.name).last.type
            end
            other = helpers.any? { |owner| owner != key.first.delete_prefix("::") && FieldLookup.first(modules,[owner,false,key.last])[1] == key }
            kind = [other ? :inherited : :direct_only,actuals.uniq.one? ? actuals.first : :mixed]
          end
          results[scan.parameter_id(key,param.name)] = kind
        end
      end
      results
    end
  end
end
if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |root,_,dir| Chain::ViewAncestors.screen(root,JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules")) }
  Chain::ViewAncestors.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),tables)
end
