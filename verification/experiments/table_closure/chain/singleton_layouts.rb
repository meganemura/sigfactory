# frozen_string_literal: true

require_relative "singleton_names"
require_relative "pinned_dispatch"

module Chain
  module SingletonLayouts
    def self.calls(node,param)
      parts = ResponseRoute.nodes(node.body)
      nested = parts.select { |n| Requirements::SCOPES.any? { |type| type === n } }
        .flat_map { |n| ResponseRoute.nodes(n) }.to_set
      parts.grep(Prism::CallNode).select do |call|
        recv = call.receiver
        !nested.include?(call) && Prism::LocalVariableReadNode === recv && recv.depth.zero? &&
          recv.name == param.name && !call.safe_navigation? && !%i[send public_send __send__].include?(call.name)
      end
    end

    def self.report(data,triples,tables)
      records = {}
      triples.each_with_index do |(root,project,dir),i|
        local = FieldLookup.new
        local.index_files(root,"app")
        reader = PinnedDispatch.new(root,project)
        prior = ModelParameters.new.survey(root,data[i],dir)
        SingletonNames.new.survey(root,tables[i]) do |id,klass,node,param|
          sites = calls(node,param)
          raise "Unaligned calls" unless sites.map(&:name).uniq == EntryRoles.messages(node,param)
          states = sites.map do |call|
            _,owner,info = FieldLookup.first(tables[i],["::#{klass}",false,call.name.to_s])
            body = local.local_body(owner,info) || reader.body(owner,info)
            next :unknown unless body
            reader.accepts?(body.parameters,call) ? :match : :unsupported
          end
          records[[i,id]] = [prior[id] == :visible,states.include?(:unknown) ? :unknown : states.include?(:unsupported) ? :unsupported : :match]
        end
      end
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        next unless %i[no_visible_call parameter_shape].include?(kind)
        key = records[[i,id]]
        counts[key] += 1 if key
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  triples = ARGV.each_slice(3).to_a
  runs = triples.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = triples.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::SingletonLayouts.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),triples,tables)
end
