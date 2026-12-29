# frozen_string_literal: true

require_relative "scope_composition"

module Chain
  class Through
    def initialize(tree, modules)
      @lookup = Relation.new(modules)
      @modules = modules
      @models = modules.filter_map do |name, info|
        name if info["class"] && name.match?(/\A[A-Z][a-zA-Z]*\z/) && info["objects"]&.include?("ActiveRecord::Base")
      end
      @links = Hash.new { |h, k| h[k] = [] }
      tree.statements.body.grep(Prism::ClassNode).each do |klass|
        owner = klass.constant_path.slice
        next unless @models.include?(owner) && klass.body.is_a?(Prism::StatementsNode)
        klass.body.body.grep(Prism::CallNode).each do |call|
          next if call.receiver || !%i[has_many belongs_to has_one].include?(call.name)
          key = call.arguments&.arguments&.first
          @links[[owner, key.unescaped]] << call if key.is_a?(Prism::SymbolNode)
        end
      end
    end

    def self.plural(s)
      return s.delete_suffix("y") + "ies" if s.match?(/[^aeiou]y\z/)
      s + (s.end_with?("s", "x", "ch", "sh") ? "es" : "s")
    end

    def link(owner, key, kind, allowed)
      calls = @links.fetch([owner, key], [])
      return unless calls.one?
      call = calls.first
      return unless call.name == kind && !call.block
      opts = QueryPath.options(call)
      return unless opts && (opts.keys - allowed).empty? && call.arguments.arguments.size == (opts.empty? ? 1 : 2)
      return unless @lookup.lookup(@modules.dig(owner, "objects"), key) == "#{owner}::GeneratedAssociationMethods"
      opts
    end

    def plural_name(stem) = Through.plural(stem)

    def target(key, opts, many)
      explicit = opts["class_name"]
      return if explicit && !explicit.is_a?(Prism::StringNode)
      candidates = @models.select do |name|
        stem = name.gsub(/([a-z])([A-Z])/, '\1_\2').downcase
        explicit ? name == explicit.unescaped : key == (many ? plural_name(stem) : stem)
      end
      candidates.first if candidates.one?
    end

    def outer(owner, reader)
      link(owner, reader, :has_many, %w[through source dependent inverse_of])
    end

    def intermediate(owner, via)
      link(owner, via, :has_many, %w[class_name dependent inverse_of foreign_key])
    end

    def resolve(owner, reader)
      opts = outer(owner, reader)
      return :outer unless opts && opts["through"].is_a?(Prism::SymbolNode)
      via = opts["through"].unescaped
      direct = intermediate(owner, via)
      middle = target(via, direct, true) if direct
      return :middle unless middle
      source = opts["source"]
      return :source if source && !source.is_a?(Prism::SymbolNode)
      keys = @links.keys.filter_map do |klass, key|
        key if klass == middle && (source ? key == source.unescaped : Through.plural(key) == reader || key == reader)
      end
      return :source unless keys.one?
      endpoint(middle, keys.first, opts)
    end

    def endpoint(middle, key, _opts)
      final = link(middle, key, :belongs_to, %w[class_name inverse_of foreign_key optional touch counter_cache dependent])
      return :endpoint unless final
      target(key, final, false) || :model
    end

    def summary
      @links.filter_map do |(owner, key), calls|
        next unless calls.any? { |c| c.name == :has_many && QueryPath.options(c)&.key?("through") }
        result = resolve(owner, key)
        yield owner, key, result if block_given?
        result.is_a?(String) ? :matched : result
      end.tally
    end
  end
end

if $PROGRAM_NAME == __FILE__
  ARGV.each_slice(2) do |root, project|
    tree = Prism.parse(Input.read(root)).value
    modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
    p Chain::Through.new(tree, modules).summary
  end
end
