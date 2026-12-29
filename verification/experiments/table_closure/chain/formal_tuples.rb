# frozen_string_literal: true

require_relative "residual_formals"

module Chain
  class FormalTuples
    def self.match(node,call)
      if node.name == :initialize && call.name == :new
        return :unrelated unless Prism::ConstantReadNode === call.receiver || Prism::ConstantPathNode === call.receiver
      elsif call.name != node.name
        return :unrelated
      end
      Binding.match(node.parameters,call)
    end

    def self.report(data,pairs,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      methods = Hash.new(0)
      absent = Hash.new(0)
      anchored = Set.new
      ResidualFormals.report(data,pairs,projects) do |multi,scans|
        calls = pairs.map { |root,_| ResponseRoute.nodes(Prism.parse(Input.read(root)).value).grep(Prism::CallNode) }
        multi.each do |(i,key),entries|
          scan = scans[i].last
          node = scan.defs.fetch(key).first
          rows = calls[i].filter_map do |call|
            if call.name == :new && node.name == :initialize
              next unless call.receiver&.slice&.split("::")&.last == key.first.split("::").last
            end
            args = match(node,call)
            next if args == :unrelated
            args
          end
          valid = rows.grep(Hash)
          kind = if rows.empty? then :none
                 elsif valid.empty? then :shape
                 elsif valid.size < rows.size then :partial
                 else :all end
          methods[kind] += 1
          absent[[key.last == "initialize",key[1],key.last == "perform"]] += entries.size if kind == :none
          entries.each do |id,_|
            groups[kind] << [i,id]
            next if valid.empty?
            name = node.parameters.compact_child_nodes.find { |p| p.respond_to?(:name) && scan.parameter_id(key,p.name) == id }.name
            anchored << [i,id] if valid.all? { |row| Binding::LITERALS.key?(row.fetch(name).last.type) }
          end
          yield i,key,entries,rows,node,calls[i] if block_given?
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,methods[key],CohortCurve.counts(ids,masks)] }
      p CohortCurve.counts(anchored,masks)
      p absent
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::FormalTuples.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs,pairs.map(&:last))
end
