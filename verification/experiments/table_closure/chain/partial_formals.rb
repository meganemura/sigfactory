# frozen_string_literal: true

require_relative "binding_origins"
require_relative "binding"

module Chain
  class PartialFormals < BindingOrigins
    def self.actual(params,param,call)
      args = call.arguments&.arguments || []
      if (index = params.requireds.index(param))
        return if args.take(index+1).any? { |a| Prism::SplatNode === a || Prism::ForwardingArgumentsNode === a || Prism::KeywordHashNode === a }
        return args[index]
      end
      return unless params.keywords.include?(param) && Prism::KeywordHashNode === args.last
      pairs = args.last.elements
      return unless pairs.all? { |p| Prism::AssocNode === p && Prism::SymbolNode === p.key }
      matches = pairs.select { |p| p.key.unescaped.to_sym == param.name }
      matches.first.value if matches.one?
    end

    def classify
      direct = Hash.new { |h,k| h[k] = [] }
      named = Hash.new { |h,k| h[k] = [] }
      defs.each do |key,nodes|
        nodes.each do |node|
          ResponseRoute.nodes(node).grep(Prism::CallNode).each do |call|
            named[call.name.to_s] << call
            direct[origin(call,key)] << call
          end
        end
      end
      result = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        name = !key[1] && key.last == "initialize" ? "new" : key.last
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name && BindingOrigins.kind(param) == :required
          result[parameter_id(key,param.name)] = [direct[key],named[name]].map do |calls|
            next :absent if calls.empty?
            valid = calls.select { |call| PartialFormals.actual(params,param,call) }
            next :none if valid.empty?
            next :some unless valid.size == calls.size
            calls.all? { |call| Hash === Binding.match(params,call) } ? :full : :partial
          end
        end
      end
      result
    end
    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          scan = new
          forms = scan.index(pairs[i].first)
          classes = scan.classify
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          model = Minimum.new(row.first)
          roots = StopAncestry.roots(row.first,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch([:stop]).each do |id|
            origins = roots.fetch(id)
            next unless origins.map(&:last).uniq == [:parameter_shape]
            kinds = origins.map { |root,_| forms.fetch(root,:unknown) }.uniq
            next unless kinds == [:required]
            group = origins.map { |root,_| classes.fetch(root) }.uniq
            counts[group.one? ? group.first : :mixed] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::PartialFormals.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
