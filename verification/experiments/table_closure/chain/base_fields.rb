# frozen_string_literal: true

require_relative "base_premises"

module Chain
  class BaseFields < Source
    def self.read_order(node,name)
      parts = ResponseRoute.nodes(node)
      reads = parts.select { |n| Prism::InstanceVariableReadNode === n && n.name == name }
      return :none if reads.empty?
      return :uncertain unless Prism::StatementsNode === node.body
      write = node.body.body.find { |n| Prism::InstanceVariableWriteNode === n && n.name == name }
      return :early unless write
      reads.all? { |n| n.location.start_offset >= write.location.end_offset } ? :after : :early
    end

    def classify(id)
      owner,field = id.delete_prefix("v:").split("@",2)
      name = ("@" + field).to_sym
      init = defs.fetch([owner,false,"initialize"],[])
      direct = init.one? && Prism::StatementsNode === init.first.body &&
        init.first.body.body.any? { |n| Prism::InstanceVariableWriteNode === n && n.name == name }
      states = defs.flat_map do |key,nodes|
        next [] unless key.first == owner && !key[1]
        nodes.map { |n| BaseFields.read_order(n,name) }
      end
      [!!direct,%i[early uncertain after none].find { |status| states.include?(status) } || :none]
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      data.each_with_index do |row,i|
        graph,ids,_,_,missing = row
        model = Minimum.new(graph)
        scan = new
        scan.scan(Prism.parse(Input.read(pairs[i].first)).value)
        proof = ScoreProvenance.new(row,Set.new)
        (model.close([]) & (ids - missing)).each do |id|
          queue = [id]
          seen = Set[id]
          queue.each { |k| model.inputs.fetch(k).each { |dep| queue << dep if seen.add?(dep) } }
          next unless queue.any? { |k| graph.rows[k].any? { |e| e.requires.include?(:after_initialization) } }
          fields = queue.grep(/^v:/)
          states = fields.map { |field| scan.classify(field) }.uniq
          counts[[id[0],states,proof.trace(id).last.include?("nil")]] += 1
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::BaseFields.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
