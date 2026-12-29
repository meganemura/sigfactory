# frozen_string_literal: true

require_relative "multiple_macros"

module Chain
  class MultipleDelegates < MultipleMacros
    def self.literal(node)
      node.unescaped if Prism::SymbolNode === node || Prism::StringNode === node
    end

    def self.analyze(call,name)
      args = (call.arguments&.arguments || []).dup
      return :dynamic unless Prism::KeywordHashNode === args.last
      opts = {}
      args.pop.elements.each do |pair|
        return :dynamic unless Prism::AssocNode === pair && (key = literal(pair.key)) && !opts.key?(key)
        opts[key] = pair.value
      end
      return :prefix if opts.key?("prefix")
      return :not_listed unless args.any? { |arg| literal(arg) == name }
      return :dynamic if call.receiver || call.block || args.any? { |arg| !literal(arg) }
      return :nullable if opts.key?("allow_nil") && !(Prism::FalseNode === opts["allow_nil"])
      target = opts["to"]
      return :constant if Prism::ConstantReadNode === target || Prism::ConstantPathNode === target
      text = literal(target)
      return :dynamic unless text
      return :field if text.match?(/\A@[a-z_]\w*\z/)
      text.match?(/\A[a-z_]\w*\z/) ? :reader : :other
    end

    def self.measure(pairs,projects,tables,dirs,gems)
      groups = Hash.new { |h,k| h[k] = Set.new }
      cache = {}
      report(pairs,projects,tables,dirs,gems) do |i,id,entries|
        states = entries.filter_map do |path,line,name|
          cache[[i,path,line,name]] ||= begin
            root = path.start_with?("/runbox/gems/") ? gems[i] : File.join(dirs[i],"app")
            file = File.join(root,path.split("/",4).last)
            raise "invalid path" unless File.realpath(file).start_with?(File.realpath(root)+"/")
            tree = Prism.parse_file(file).value
            next unless classify(tree,line) == :delegate
            calls = ResponseRoute.nodes(tree).grep(Prism::CallNode).select { |n| n.location.start_line == line && n.name == :delegate }
            calls.one? ? analyze(calls.first,name) : :multiple
          end
        end
        groups[states.uniq.sort] << [i,id] unless states.empty?
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |k,ids| p [k,CohortCurve.counts(ids,masks)] }
      p cache.values.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  quads = ARGV.each_slice(4).to_a
  tables = quads.map { |_,_,dir| JSON.parse(File.read(File.join(dir,"out/table.json"))).fetch("modules") }
  Chain::MultipleDelegates.measure(quads.map { _1.take(2) },quads.map { _1[1] },tables,quads.map { _1[2] },quads.map(&:last))
end
