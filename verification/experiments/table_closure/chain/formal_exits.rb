# frozen_string_literal: true

require_relative "local_roots"

module Chain
  class FormalExits < LocalRoots
    ROOT_KIND = :formal

    def self.route(node,value)
      return unless local_kind(node,value) == :formal
      return :direct unless value.is_a?(Prism::CallNode)
      return :chain if value.receiver.is_a?(Prism::CallNode)
      return :block if value.block
      return :arguments if value.arguments
      :reader
    end

    def self.groups(root,project,ids)
      candidates = super.select { |_,kind| kind == self::ROOT_KIND }
      scan = new
      scan.scan(Prism.parse(Input.read(root)).value)
      scan.defs.filter_map do |key,nodes|
        id = scan.method_id(key)
        next unless candidates.key?(id)
        node = nodes.first
        values = leaves(node.body)
        ResponseRoute.nodes(node).grep(Prism::ReturnNode).each do |ret|
          args = ret.arguments&.arguments || []
          values.concat(leaves(args.first)) if args.one?
        end
        kinds = values.filter_map { route(node,_1) }.uniq
        [id,kinds.one? ? kinds.first : :mixed]
      end.to_h
    end

    def self.trials(data,groups)
      base,followers = PaidLimits.measure(data,nil)
      p groups.each_with_index.flat_map { |group,i|
        group.map { |id,kind| [kind,base.include?([i,id]) ? :base : followers.include?([i,id]) ? :follower : :outside] }
      }.tally
      super
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::FormalExits.groups(*pair,data[i][1]) }
  Chain::PaidLimits.report(data, Chain::FormalExits.trials(data,groups), pairs.map(&:last))
end
