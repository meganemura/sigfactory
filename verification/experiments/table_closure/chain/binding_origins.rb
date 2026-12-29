# frozen_string_literal: true

require_relative "stop_ancestry"
require_relative "allocation_pool"

module Chain
  class BindingOrigins < Source
    def self.kind(param)
      case param
      when Prism::RestParameterNode then :rest
      when Prism::KeywordRestParameterNode then :keyword_rest
      when Prism::BlockParameterNode then :block
      else
        return :required unless param.respond_to?(:value)
        type = param.value.type
        return :nil_default if type == :nil_node
        AllocationPool::LITERALS.key?(type) ? :literal_default : :expression_default
      end
    end

    attr_reader :defaults

    def index(root)
      @defaults = {}
      scan(Prism.parse(Input.read(root)).value)
      forms = {}
      defs.each do |key,nodes|
        next unless nodes.one? && (params = nodes.first.parameters)
        params.compact_child_nodes.each do |param|
          next unless param.respond_to?(:name) && param.name
          id = parameter_id(key,param.name)
          forms[id] = BindingOrigins.kind(param)
          @defaults[id] = AllocationPool::LITERALS.fetch(param.value.type) if forms[id] == :literal_default
        end
      end
      forms
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      details = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          scan = new
          forms = scan.index(pairs[i].first)
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          model = Minimum.new(row.first)
          roots = StopAncestry.roots(row.first,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch([:stop]).each do |id|
            origins = roots.fetch(id)
            next unless origins.map(&:last).uniq == [:parameter_shape]
            kinds = origins.map { |root,_| forms.fetch(root,:unknown) }.uniq
            counts[kinds.one? ? kinds.first : :mixed] += 1
            next unless kinds == [:literal_default]
            classes = origins.map { |root,_| scan.defaults.fetch(root) }.uniq.sort
            details[[classes,origins.any? { |root,_| root == id }]] += 1
          end
        end
      end
      p counts,details
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::BindingOrigins.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
