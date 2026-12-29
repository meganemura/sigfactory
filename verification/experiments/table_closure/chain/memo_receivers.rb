# frozen_string_literal: true

require_relative "receiver_macros"

module Chain
  class MemoReceivers < ReceiverMacros
    def self.classify_body(body,tree)
      return :outside unless kind(body) == :memo_other
      tail = body.body.last
      rhs = tail.value
      writes = ResponseRoute.nodes(tree).count do |n|
        n.type.to_s.match?(/\Ainstance_variable_.*(write|target)_node\z/) && n.name == tail.name
      end
      shape = Prism::CallNode === rhs ? rhs.name : rhs.type
      if Prism::BeginNode === rhs && rhs.statements
        last = rhs.statements.body.last
        if Prism::CallNode === last && last.name == :new && last.receiver&.slice == "Parameters"
          setter = ResponseRoute.nodes(tree).grep(Prism::DefNode).any? do |node|
            node.name == :params= && node.body&.slice == "#{tail.name} = value.is_a?(Hash) ? Parameters.new(value) : value"
          end
          shape = :params_with_passthrough if setter
        end
      end
      [shape,writes]
    end

    def self.measure(data,runs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      collect = lambda do |i,id,group,fees|
        next unless %i[direct chain].include?(group)
        shapes = fees.map do |token|
          owner,index, = JSON.parse(token.delete_prefix("review:"))
          key = runs[i][5].fetch(owner).fetch(index).first
          next :outside unless data[i][2].include?(key)
          cache[[i,key]] ||= inspect_token(tables[i],dirs[i],key,gems[i])
        end
        next unless shapes.all? { |shape| Array === shape }
        yield i,id,fees,shapes if block_given?
        groups[shapes.uniq] << [i,id]
      end
      UpstreamContracts.report(data,runs,projects,on_routes: collect)
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  runs = quads.map { |root,project,_| Chain::MemoSources.gather(root,project,extend_contracts: true) }
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::MemoReceivers.measure(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),runs,quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
