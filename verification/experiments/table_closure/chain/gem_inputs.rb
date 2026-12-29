# frozen_string_literal: true

require_relative "field_lookup"

module Chain
  class GemInputs < FieldLookup
    def signature(info)
      path, line, name = info
      return [:path] unless path.start_with?("/runbox/gems/")
      file = File.join(@root, path.delete_prefix("/runbox/gems/"))
      return [:path] unless File.file?(file) && File.realpath(file).start_with?("#{@root}/")
      text, bodies = @sources[file] ||= begin
        text = File.binread(file)
        parsed = Prism.parse(text)
        [text, parsed.success? ? ResponseRoute.nodes(parsed.value).grep(Prism::DefNode) : []]
      end
      choices = bodies.select { _1.location.start_line == line && _1.name.to_s == name }
      return [:no_exact_def] unless choices.one?
      [choices.first, text]
    end

    def self.pack(params, call, arg)
      args = call.arguments&.arguments || []
      return :opaque if call.safe_navigation? || call.block || call.attribute_write? ||
                        args.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }
      keys = args.last if args.last.is_a?(Prism::KeywordHashNode)
      if keys
        pairs = keys.elements
        return :opaque unless pairs.all? { _1.is_a?(Prism::AssocNode) && _1.key.is_a?(Prism::SymbolNode) }
        return :opaque unless pairs.map { _1.key.unescaped }.uniq.size == pairs.size
      end
      keyword = keys && keys.elements.any? { _1.value.equal?(arg) }
      return :forward if params.keyword_rest.is_a?(Prism::ForwardingParameterNode) && params.requireds.empty?
      return :opaque if params.keyword_rest || !params.keywords.empty? || !params.posts.empty?
      if params.rest && params.requireds.empty? && params.optionals.empty?
        return keyword ? :rest_hash : :rest
      end
      if !params.rest && params.requireds.empty? && params.optionals.one? && args.one? && keyword
        return :hash_value
      end
      :opaque
    end

    def record(node, arg, kind)
      prior = @hits.size
      super
      return unless @hits.size > prior && @hits.last.first == :gem
      _, owner, info = @hits.last
      body, text = signature(info)
      if body.is_a?(Symbol)
        @counts[body] += 1
        return
      end
      if !body.parameters || owner.last != info[2]
        @counts[:alias_or_empty] += 1
        return
      end
      result = Binding.match(body.parameters, node)
      if result.is_a?(Symbol)
        @counts[result] += 1
        role = GemInputs.pack(body.parameters, node, arg)
        @packing[role] += 1
        @packs << [owner, info, text, role] unless role == :opaque
        return
      end
      slot = result.find { |_, (k, v)| k == :actual && v.equal?(arg) }
      unless slot
        @counts[:unmatched] += 1
        return
      end
      @counts[:bound] += 1
      @units << [owner, info, text, slot.first]
    end

    def run(modules, gems)
      @root = File.realpath(gems)
      @counts = Hash.new(0)
      @sources = {}
      @units = []
      @packing = Hash.new(0)
      @packs = []
      measure_lookup(modules)
      yield @units, @packs if block_given?
      @counts.merge(units: @units.uniq.size, packing: @packing, packs: @packs.uniq.size)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  scan = Chain::GemInputs.new.initialize_mode([:branch, :short_circuit])
  scan.scan(Prism.parse(Input.read(ARGV.first)).value)
  modules = JSON.parse(File.read(File.join(ARGV[1], ".sigfactory/cache/lookup-5.json"))).fetch("modules")
  p scan.run(modules, ARGV.fetch(2))
end
