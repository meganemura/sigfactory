# frozen_string_literal: true

require_relative "singleton_sends"

module Chain
  class SchemaHints
    attr_reader :columns,:casts

    def initialize
      @columns = Hash.new { |h,k| h[k] = Set.new }
      @casts = Hash.new { |h,k| h[k] = Set.new }
    end

    def self.literal(node)
      node.unescaped if Prism::StringNode === node || Prism::SymbolNode === node
    end

    def read(tree,db:)
      ResponseRoute.nodes(tree).grep(Prism::CallNode).each do |call|
        args = call.arguments&.arguments || []
        name = SchemaHints.literal(args.first)
        next unless name
        if db && call.receiver&.slice == "t" && !%i[index foreign_key check_constraint].include?(call.name)
          columns[name] << call.name.to_s
        elsif !db && call.name == :attribute && !call.receiver && (type = SchemaHints.literal(args[1]))
          casts[name] << type
        end
      end
    end

    def index(root)
      schema = Prism.parse_file(File.join(root,"db/schema.rb"))
      raise "Schema parse failed" unless schema.success?
      read(schema.value,db:true)
      read(Prism.parse(Input.read(root)).value,db:false)
      self
    end

    def self.label(id)
      case id[0]
      when "p" then id[/\(([^()]*)\)\z/,1]
      when "v" then id.split("@",2).last
      when "m" then id.split(/[.#]/,2).last
      end
    end

    def self.report(data,runs,scans,pairs)
      indexes = pairs.map { |root,_| new.index(root) }
      counts = Hash.new(0)
      SingletonInputs.each(data) do |i,id,kind|
        index = indexes[i]
        label = self.label(id)
        names = SingletonSends::KINDS.include?(kind) ? scans[i].selectors(data[i].first.rows.fetch(id),runs[i][5].fetch(id,[])) : []
        names ||= []
        hit = ->(key) { !index.columns.fetch(key,[]).empty? || !index.casts.fetch(key,[]).empty? }
        direct = hit.call(label)
        terminal = names.any? && names.all?(&hit)
        keys = (direct ? [label] : []) + (terminal ? names : [])
        types = keys.flat_map { |key| (index.columns[key] | index.casts[key]).to_a }.uniq
        counts[[direct,terminal,types.size,keys.any? { |key| !index.casts[key].empty? }]] += 1
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::SingletonSends.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::SchemaHints.report(data,runs,scans,pairs)
end
