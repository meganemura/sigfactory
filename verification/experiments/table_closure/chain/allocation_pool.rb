# frozen_string_literal: true

require_relative "field_lookup"
require_relative "memo_sources"

module Chain
  class AllocationPool
    LITERALS = { integer_node: "Integer", float_node: "Float", string_node: "String",
                 interpolated_string_node: "String", symbol_node: "Symbol", array_node: "Array",
                 hash_node: "Hash", nil_node: "NilClass", true_node: "TrueClass",
                 false_node: "FalseClass", regular_expression_node: "Regexp", range_node: "Range" }.freeze
    DYNAMIC = %i[eval class_eval module_eval instance_eval define_method define_singleton_method
                 const_set method_missing send public_send __send__].freeze
    attr_reader :classes, :unknown, :files

    def initialize
      @classes = Set.new
      @unknown = Set[:external_input,:implicit_allocation]
      @files = 0
    end

    def visit(tree)
      ResponseRoute.nodes(tree).each do |node|
        classes << LITERALS[node.type] if LITERALS.key?(node.type)
        if node.is_a?(Prism::DefNode) && node.name == :method_missing
          unknown << :method_missing
        elsif node.is_a?(Prism::CallNode)
          unknown << node.name if DYNAMIC.include?(node.name)
          next unless %i[new allocate].include?(node.name)
          name = node.receiver&.slice&.delete_prefix("::")
          if name && name.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)*\z/)
            classes << name
          else
            unknown << :dynamic_class
          end
        end
      end
    end

    def read_gems(project,modules)
      root = File.realpath(File.expand_path("../gems",project))
      dirs = Set.new
      modules.each_value do |row|
        %w[own methods].each do |side|
          row[side].to_h.each_value do |info|
            next unless info.is_a?(Array) && info.first.is_a?(String)
            path = info.first
            next unless path.start_with?("/runbox/gems/")
            unless path.include?("/lib/")
              unknown << :unreadable
              next
            end
            dir = File.join(root,path.delete_prefix("/runbox/gems/").split("/lib/",2).first,"lib")
            dirs << dir
          end
        end
      end
      unknown << :unindexed_gems
      dirs.each do |dir|
        paths = Dir.glob(File.join(dir,"**/*.rb"))
        unknown << :unreadable if paths.empty?
        paths.each do |path|
          unless File.realpath(path).start_with?(root + "/")
            unknown << :unreadable
            next
          end
          tree = Prism.parse_file(path)
          unknown << :unreadable unless tree.success?
          next unless tree.success?
          visit(tree.value)
          @files += 1
        rescue SystemCallError,ArgumentError,EncodingError
          unknown << :unreadable
        end
      end
    end

    def candidates(modules,name)
      destinations = Set.new
      classes.each do |klass|
        _,owner,info = FieldLookup.first(modules,["::#{klass}",false,name])
        destinations << owner if owner && info[2] == name && info[1].is_a?(Integer)
      end
      destinations
    end

    def self.groups(root,project,row,run)
      modules = JSON.parse(File.read(File.join(project,".sigfactory/cache/lookup-5.json"))).fetch("modules")
      pool = new
      pool.visit(Prism.parse(Input.read(root)).value)
      app_size = pool.classes.size
      pool.read_gems(project,modules)
      p app: app_size, combined: pool.classes.size, files: pool.files, unknown: pool.unknown.to_a.sort
      graph,ids,_,checks = row
      names = {}
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if checks.include?(e.source) }
        next if gates.empty?
        requests = run[5].fetch(id,[])
        keys = requests.each_with_index.flat_map { |r,i| PathPrice.keys(id,i,r,false) }
        next :unmapped unless gates.sort == keys.sort
        widths = requests.flat_map(&:last).map { |name| names[name] ||= pool.candidates(modules,name).size }
        if widths.include?(0)
          :incomplete
        elsif widths.all?(1)
          :one_visible
        else
          :multiple
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |pair,i| Chain::AllocationPool.groups(*pair,data[i],runs[i]) }
  p groups.flatten.tally
end
